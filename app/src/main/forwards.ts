import { createServer, connect as netConnect, type Server, type Socket } from 'node:net'
import type { Client } from 'ssh2'
import { connectClient, send, targetFromHost } from './ssh'
import { vault } from './vault'
import type { ForwardState, Host, PortForward } from '@shared/types'

interface Running {
  client: Client
  server?: Server
  sockets: Set<Socket>
}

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
  if (running.has(forwardId)) return
  const rule = vault.get<PortForward>(forwardId)
  if (!rule) throw new Error('Port forwarding rule not found.')
  const host = vault.get<Host>(rule.hostId)
  if (!host) throw new Error('The host of this rule was deleted.')

  setState({ forwardId, status: 'starting' })
  let client: Client
  try {
    client = await connectClient(targetFromHost(host))
  } catch (err) {
    setState({ forwardId, status: 'error', message: (err as Error).message })
    return
  }
  const r: Running = { client, sockets: new Set() }
  running.set(forwardId, r)
  client.on('close', () => {
    if (running.get(forwardId) === r) {
      cleanup(forwardId)
      setState({ forwardId, status: 'error', message: 'SSH connection dropped.' })
    }
  })

  try {
    if (rule.kind === 'local') await startLocal(rule, r)
    else if (rule.kind === 'remote') await startRemote(rule, r)
    else await startDynamic(rule, r)
    setState({ forwardId, status: 'running' })
  } catch (err) {
    cleanup(forwardId)
    setState({ forwardId, status: 'error', message: (err as Error).message })
  }
}

export function stopForward(forwardId: string): void {
  cleanup(forwardId)
  setState({ forwardId, status: 'stopped' })
}

export function stopAll(): void {
  for (const id of [...running.keys()]) cleanup(id)
}

function cleanup(forwardId: string): void {
  const r = running.get(forwardId)
  if (!r) return
  running.delete(forwardId)
  for (const s of r.sockets) s.destroy()
  r.server?.close()
  r.client.end()
}

function listen(server: Server, port: number, address: string): Promise<void> {
  return new Promise((resolve, reject) => {
    server.once('error', (e: NodeJS.ErrnoException) =>
      reject(new Error(e.code === 'EADDRINUSE' ? `Port ${port} is already in use.` : e.code === 'EACCES' ? `Port ${port} needs root (use a port above 1024).` : e.message))
    )
    server.listen(port, address, () => resolve())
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
    track(r, sock)
    r.client.forwardOut(sock.remoteAddress ?? '127.0.0.1', sock.remotePort ?? 0, rule.destAddress!, rule.destPort!, (err, ch) => {
      if (err) return sock.destroy()
      sock.pipe(ch).pipe(sock)
      ch.on('close', () => sock.destroy())
    })
  })
  r.server = server
  await listen(server, rule.bindPort, rule.bindAddress || '127.0.0.1')
}

/** -R: server port → local destination */
function startRemote(rule: PortForward, r: Running): Promise<void> {
  return new Promise((resolve, reject) => {
    r.client.forwardIn(rule.bindAddress || '127.0.0.1', rule.bindPort, (err) => {
      if (err) return reject(new Error(`Server refused remote forwarding: ${err.message}`))
      r.client.on('tcp connection', (_info, accept) => {
        const ch = accept()
        const sock = netConnect(rule.destPort!, rule.destAddress || '127.0.0.1')
        track(r, sock)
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
    track(r, sock)
    sock.once('data', (greeting: Buffer) => {
      if (greeting[0] !== 0x05) return sock.destroy()
      sock.write(Buffer.from([0x05, 0x00]))
      sock.once('data', (req: Buffer) => {
        if (req[0] !== 0x05 || req[1] !== 0x01) {
          sock.end(Buffer.from([0x05, 0x07, 0x00, 0x01, 0, 0, 0, 0, 0, 0]))
          return
        }
        let host: string
        let offset: number
        const atyp = req[3]
        if (atyp === 0x01) {
          host = [...req.subarray(4, 8)].join('.')
          offset = 8
        } else if (atyp === 0x03) {
          const len = req[4]
          host = req.subarray(5, 5 + len).toString()
          offset = 5 + len
        } else if (atyp === 0x04) {
          const parts: string[] = []
          for (let i = 0; i < 16; i += 2) parts.push(req.readUInt16BE(4 + i).toString(16))
          host = parts.join(':')
          offset = 20
        } else {
          sock.end(Buffer.from([0x05, 0x08, 0x00, 0x01, 0, 0, 0, 0, 0, 0]))
          return
        }
        const port = req.readUInt16BE(offset)
        r.client.forwardOut('127.0.0.1', 0, host, port, (err, ch) => {
          if (err) {
            sock.end(Buffer.from([0x05, 0x05, 0x00, 0x01, 0, 0, 0, 0, 0, 0]))
            return
          }
          sock.write(Buffer.from([0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0]))
          sock.pipe(ch).pipe(sock)
          ch.on('close', () => sock.destroy())
        })
      })
    })
  })
  r.server = server
  await listen(server, rule.bindPort, rule.bindAddress || '127.0.0.1')
}
