import { createServer, connect as netConnect, type Server, type Socket } from 'node:net'
import type { Client } from 'ssh2'
import { connectClient, send, targetFromHost } from './ssh'
import { vault } from './vault'
import type { ForwardState, Host, PortForward } from '@shared/types'

interface Running {
  client: Client
  signal: AbortSignal
  sockets: Set<Socket>
}

const attempts = new Map<string, { controller: AbortController; hostId: string }>()
const running = new Map<string, Running>()
const states = new Map<string, ForwardState>()

function setState(state: ForwardState): void {
  states.set(state.forwardId, state)
  send('forward:state', state)
}

export function listStates(): ForwardState[] {
  return [...states.values()]
}

export async function startForward(forwardId: string): Promise<void> {
  if (attempts.has(forwardId)) return
  const rule = vault.get<PortForward>(forwardId)
  if (rule?.type !== 'forward') throw new Error('Port forwarding rule not found.')
  const host = vault.get<Host>(rule.hostId)
  if (host?.type !== 'host') throw new Error('The host of this rule was deleted.')
  if (!validPort(rule.bindPort) || (rule.kind !== 'dynamic' && !validPort(rule.destPort))) {
    throw new Error('Tunnel ports must be whole numbers between 1 and 65535.')
  }

  const controller = new AbortController()
  const { signal } = controller
  const attempt = { controller, hostId: rule.hostId }
  attempts.set(forwardId, attempt)
  setState({ forwardId, status: 'starting' })

  const fail = (message: string): void => {
    if (attempts.get(forwardId) !== attempt) return
    cleanup(forwardId)
    setState({ forwardId, status: 'error', message })
  }

  try {
    const client = await connectClient(targetFromHost(host), signal)
    if (signal.aborted) {
      client.end()
      return
    }
    const r: Running = { client, signal, sockets: new Set() }
    running.set(forwardId, r)
    client.on('close', () => fail('SSH connection dropped.'))
    client.on('error', (err) => fail(err.message))

    if (rule.kind === 'local') await startLocal(rule, r)
    else if (rule.kind === 'remote') await startRemote(rule, r)
    else await startDynamic(rule, r)
    if (!signal.aborted) setState({ forwardId, status: 'running' })
  } catch (err) {
    fail((err as Error).message)
  }
}

function validPort(port: number | undefined): boolean {
  return port !== undefined && Number.isInteger(port) && port >= 1 && port <= 65535
}

export function stopForward(forwardId: string): void {
  cleanup(forwardId)
  setState({ forwardId, status: 'stopped' })
}

export function stopForHost(hostId: string): void {
  for (const [id, attempt] of attempts) {
    if (attempt.hostId === hostId) stopForward(id)
  }
}

export function stopAll(): void {
  for (const id of attempts.keys()) cleanup(id)
}

function cleanup(forwardId: string): void {
  const attempt = attempts.get(forwardId)
  attempts.delete(forwardId)
  const r = running.get(forwardId)
  running.delete(forwardId)
  attempt?.controller.abort()
  if (!r) return
  for (const sock of r.sockets) sock.destroy()
  r.client.end()
}

function listen(server: Server, port: number, host: string, signal: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    const abort = () => reject(new Error('Tunnel cancelled.'))
    signal.addEventListener('abort', abort, { once: true })
    server.on('error', (e: NodeJS.ErrnoException) => {
      signal.removeEventListener('abort', abort)
      reject(new Error(e.code === 'EADDRINUSE' ? `Port ${port} is already in use.` : e.code === 'EACCES' ? `Port ${port} needs root (use a port above 1024).` : e.message))
    })
    server.listen({ port, host, signal }, () => {
      signal.removeEventListener('abort', abort)
      resolve()
    })
  })
}

function track(r: Running, sock: Socket): void {
  r.sockets.add(sock)
  sock.on('close', () => r.sockets.delete(sock))
  sock.on('error', () => sock.destroy())
}

/** -L: local port → remote destination */
async function startLocal(rule: PortForward, r: Running): Promise<void> {
  const server = createServer((sock) => {
    if (r.signal.aborted) return sock.destroy()
    track(r, sock)
    try {
      r.client.forwardOut(sock.remoteAddress ?? '127.0.0.1', sock.remotePort ?? 0, rule.destAddress!, rule.destPort!, (err, ch) => {
        if (err) return sock.destroy()
        if (sock.destroyed) return ch.destroy()
        ch.on('error', () => sock.destroy())
        sock.pipe(ch).pipe(sock)
        ch.on('close', () => sock.destroy())
      })
    } catch {
      sock.destroy()
    }
  })
  await listen(server, rule.bindPort, rule.bindAddress || '127.0.0.1', r.signal)
}

/** -R: server port → local destination */
function startRemote(rule: PortForward, r: Running): Promise<void> {
  return new Promise((resolve, reject) => {
    const abort = () => reject(new Error('Tunnel cancelled.'))
    r.signal.addEventListener('abort', abort, { once: true })
    r.client.forwardIn(rule.bindAddress || '127.0.0.1', rule.bindPort, (err) => {
      r.signal.removeEventListener('abort', abort)
      if (r.signal.aborted) return
      if (err) return reject(new Error(`Server refused remote forwarding: ${err.message}`))
      r.client.on('tcp connection', (_info, accept, rejectConnection) => {
        if (r.signal.aborted) return rejectConnection()
        const ch = accept()
        const sock = netConnect(rule.destPort!, rule.destAddress || '127.0.0.1')
        track(r, sock)
        ch.on('error', () => sock.destroy())
        sock.pipe(ch).pipe(sock)
        ch.on('close', () => sock.destroy())
      })
      resolve()
    })
  })
}

/** -D: SOCKS5 proxy (no auth, CONNECT only) */
async function startDynamic(rule: PortForward, r: Running): Promise<void> {
  const server = createServer((sock) => {
    if (r.signal.aborted) return sock.destroy()
    track(r, sock)
    let buffer = Buffer.alloc(0)
    let greeted = false
    const reply = (status: number) => Buffer.from([5, status, 0, 1, 0, 0, 0, 0, 0, 0])
    const expire = () => sock.destroy()
    sock.setTimeout(15000)
    sock.once('timeout', expire)
    sock.on('data', onData)

    function onData(chunk: Buffer): void {
      buffer = Buffer.concat([buffer, chunk])
      if (!greeted) {
        if (buffer.length < 2) return
        if (buffer[0] !== 5) {
          sock.destroy()
          return
        }
        const greetingLength = 2 + buffer[1]
        if (buffer.length < greetingLength) return
        if (!buffer.subarray(2, greetingLength).includes(0)) {
          sock.end(Buffer.from([5, 255]))
          return
        }
        sock.write(Buffer.from([5, 0]))
        greeted = true
        buffer = buffer.subarray(greetingLength)
      }

      if (buffer.length < 4) return
      if (buffer[0] !== 5 || buffer[2] !== 0) {
        sock.end(reply(1))
        return
      }
      if (buffer[1] !== 1) {
        sock.end(reply(7))
        return
      }

      const addressType = buffer[3]
      let portOffset: number
      if (addressType === 1) portOffset = 8
      else if (addressType === 4) portOffset = 20
      else if (addressType === 3) {
        if (buffer.length < 5) return
        if (buffer[4] === 0) {
          sock.end(reply(8))
          return
        }
        portOffset = 5 + buffer[4]
      } else {
        sock.end(reply(8))
        return
      }
      if (buffer.length < portOffset + 2) return

      const port = buffer.readUInt16BE(portOffset)
      if (!validPort(port)) {
        sock.end(reply(1))
        return
      }

      let host: string
      if (addressType === 1) host = [...buffer.subarray(4, 8)].join('.')
      else if (addressType === 3) host = buffer.toString('utf8', 5, portOffset)
      else {
        const parts: string[] = []
        for (let offset = 4; offset < portOffset; offset += 2) {
          parts.push(buffer.readUInt16BE(offset).toString(16))
        }
        host = parts.join(':')
      }

      sock.pause()
      sock.off('data', onData)
      const remaining = buffer.subarray(portOffset + 2)
      buffer = Buffer.alloc(0)
      try {
        r.client.forwardOut('127.0.0.1', 0, host, port, (err, ch) => {
          if (err) {
            sock.end(reply(5))
            return
          }
          if (sock.destroyed) {
            ch.destroy()
            return
          }
          ch.on('error', () => sock.destroy())
          ch.on('close', () => sock.destroy())
          sock.setTimeout(0)
          sock.off('timeout', expire)
          sock.write(reply(0))
          if (remaining.length) ch.write(remaining)
          sock.pipe(ch).pipe(sock)
        })
      } catch {
        sock.end(reply(1))
      }
    }
  })
  await listen(server, rule.bindPort, rule.bindAddress || '127.0.0.1', r.signal)
}
