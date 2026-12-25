import type { Client, ClientChannel, SFTPWrapper } from 'ssh2'
import * as pty from 'node-pty'
import { existsSync } from 'node:fs'
import { homedir } from 'node:os'
import { posix } from 'node:path'
import { StringDecoder } from 'node:string_decoder'
import { randomUUID } from 'node:crypto'
import { connectClient, send, targetFromHost, type Target } from './ssh'
import { vault } from './vault'
import type { ConnectOptions, Host, SessionStatus, SftpEntry, Snippet } from '@shared/types'

interface Session {
  id: string
  kind: 'ssh' | 'local' | 'sftp'
  client?: Client
  stream?: ClientChannel
  sftp?: SFTPWrapper
  pty?: pty.IPty
  closed: boolean
}

const sessions = new Map<string, Session>()

function status(sessionId: string, s: SessionStatus, message?: string): void {
  send('session:status', { sessionId, status: s, message })
}

function resolveTarget(opts: ConnectOptions): { target: Target; host?: Host } {
  if (opts.adhoc) {
    return {
      target: {
        label: opts.adhoc.address,
        address: opts.adhoc.address,
        port: opts.adhoc.port,
        username: opts.adhoc.username,
        auth: opts.password !== undefined ? 'password' : 'agent',
        password: opts.password
      }
    }
  }
  const host = vault.get<Host>(opts.hostId)
  if (!host) throw new Error('Host not found.')
  return { target: targetFromHost(host, opts.password), host }
}

function markConnected(host?: Host): void {
  const current = vault.get<Host>(host?.id)
  if (current?.type !== 'host') return
  vault.upsert({ type: 'host', id: current.id, lastConnectedAt: Date.now() })
  send('vault:changed', null)
}

/**
 * Reads /etc/os-release (or uname) once the shell is up, so the host shows its
 * distribution's logo. It runs on a separate channel and never touches the shell.
 */
function detectOs(client: Client, host?: Host): void {
  if (!host) return
  const cmd = 'cat /etc/os-release 2>/dev/null || uname -s'
  client.exec(cmd, (err, ch) => {
    if (err) return
    let out = ''
    const timer = setTimeout(() => ch.close(), 8000)
    ch.on('data', (d: Buffer) => {
      if (out.length < 8192) out += d.toString('utf8')
    })
    ch.on('close', () => {
      clearTimeout(timer)
      const os = parseOs(out)
      const current = vault.get<Host>(host.id)
      if (!os || current?.type !== 'host' || current.os === os) return
      vault.upsert({ type: 'host', id: current.id, os })
      send('vault:changed', null)
    })
  })
}

export function parseOs(text: string): string | undefined {
  const field = (k: string) => text.match(new RegExp(`^${k}=["']?([^"'\\n]*)`, 'm'))?.[1]?.trim().toLowerCase()
  const id = field('ID')
  if (id) {
    const like = field('ID_LIKE') ?? ''
    return /^[a-z0-9._-]{1,40}$/.test(id) ? (like ? `${id}:${like.split(/\s+/)[0]}` : id) : undefined
  }
  const u = text.trim().split('\n')[0]?.toLowerCase()
  if (u === 'darwin') return 'macos'
  if (u === 'freebsd' || u === 'openbsd' || u === 'linux') return u
  return undefined
}

// ---------- SSH terminal ----------

export async function openSsh(opts: ConnectOptions): Promise<void> {
  const s: Session = { id: opts.sessionId, kind: 'ssh', closed: false }
  sessions.set(s.id, s)
  status(s.id, 'connecting')
  try {
    const { target, host } = resolveTarget(opts)
    const client = await connectClient(target)
    if (s.closed) {
      client.end()
      return
    }
    s.client = client

    client.shell({ term: 'xterm-256color', cols: opts.cols, rows: opts.rows }, (err, stream) => {
      if (s.closed) {
        stream?.close()
        return
      }
      if (err) {
        status(s.id, 'error', err.message)
        return client.end()
      }
      s.stream = stream
      const out = new StringDecoder('utf8')
      const errOut = new StringDecoder('utf8')
      stream.on('data', (d: Buffer) => send('session:data', { sessionId: s.id, data: out.write(d) }))
      stream.stderr.on('data', (d: Buffer) => send('session:data', { sessionId: s.id, data: errOut.write(d) }))
      stream.on('close', () => {
        client.end()
      })
      status(s.id, 'connected')
      markConnected(host)
      detectOs(client, host)

      const snippet = vault.get<Snippet>(host?.startupSnippetId)
      if (snippet) stream.write(snippet.script.replace(/\r?\n/g, '\r') + '\r')
    })

    client.on('close', () => {
      if (!s.closed) status(s.id, 'closed', 'Connection closed.')
      s.closed = true
    })
    client.on('error', (e) => status(s.id, 'error', e.message))
  } catch (err) {
    status(s.id, 'error', (err as Error).message)
    sessions.delete(s.id)
  }
}

// ---------- local terminal ----------

export function openLocal(sessionId: string, cols: number, rows: number): void {
  const win = process.platform === 'win32'
  const shell = win ? 'powershell.exe' : process.env.SHELL || (existsSync('/bin/bash') ? '/bin/bash' : '/bin/sh')
  const p = pty.spawn(shell, win ? ['-NoLogo'] : ['-l'], {
    name: 'xterm-256color',
    cols,
    rows,
    cwd: homedir(),
    env: { ...process.env, TERM: 'xterm-256color', COLORTERM: 'truecolor' } as Record<string, string>
  })
  const s: Session = { id: sessionId, kind: 'local', pty: p, closed: false }
  sessions.set(sessionId, s)
  p.onData((data) => send('session:data', { sessionId, data }))
  p.onExit(({ exitCode }) => {
    s.closed = true
    status(sessionId, 'closed', `Shell exited (code ${exitCode}).`)
    sessions.delete(sessionId)
  })
  status(sessionId, 'connected')
}

// ---------- shared session controls ----------

export function write(sessionId: string, data: string): void {
  const s = sessions.get(sessionId)
  if (!s || s.closed) return
  if (s.stream) s.stream.write(data)
  else if (s.pty) s.pty.write(data)
}

export function resize(sessionId: string, cols: number, rows: number): void {
  const s = sessions.get(sessionId)
  if (!s || s.closed || cols < 2 || rows < 2) return
  if (s.stream) s.stream.setWindow(rows, cols, 0, 0)
  else if (s.pty) s.pty.resize(cols, rows)
}

export function close(sessionId: string): void {
  const s = sessions.get(sessionId)
  if (!s) return
  s.closed = true
  try {
    s.stream?.close()
    s.sftp?.end()
    s.client?.end()
    s.pty?.kill()
  } catch {
    /* already gone */
  }
  sessions.delete(sessionId)
}

export function closeAll(): void {
  for (const id of [...sessions.keys()]) close(id)
}

// ---------- SFTP ----------

export async function openSftp(opts: ConnectOptions): Promise<string> {
  const s: Session = { id: opts.sessionId, kind: 'sftp', closed: false }
  sessions.set(s.id, s)
  status(s.id, 'connecting')
  try {
    const { target, host } = resolveTarget(opts)
    const client = await connectClient(target)
    s.client = client
    if (s.closed) throw new Error('SFTP session was closed.')
    client.on('close', () => {
      if (!s.closed) status(s.id, 'closed', 'Connection closed.')
      s.closed = true
    })
    s.sftp = await new Promise<SFTPWrapper>((res, rej) => client.sftp((e, w) => (e ? rej(e) : res(w))))
    if (s.closed) throw new Error('SFTP session was closed.')
    const home = await new Promise<string>((res) => s.sftp!.realpath('.', (e, p) => res(e ? '/' : p)))
    if (s.closed) throw new Error('SFTP session was closed.')
    status(s.id, 'connected')
    markConnected(host)
    return home
  } catch (err) {
    s.client?.end()
    if (!s.closed) status(s.id, 'error', (err as Error).message)
    s.closed = true
    sessions.delete(s.id)
    throw err
  }
}

function sftpOf(sessionId: string): SFTPWrapper {
  const s = sessions.get(sessionId)
  if (!s?.sftp || s.closed) throw new Error('SFTP session is not connected.')
  return s.sftp
}

function call<T>(fn: (cb: (err: Error | null | undefined, res?: T) => void) => void): Promise<T> {
  return new Promise((resolve, reject) => fn((err, res) => (err ? reject(err) : resolve(res as T))))
}

export async function sftpList(sessionId: string, dir: string): Promise<SftpEntry[]> {
  const sftp = sftpOf(sessionId)
  const list = await call<{ filename: string; attrs: { mode: number; size: number; mtime: number } }[]>((cb) =>
    sftp.readdir(dir, cb as never)
  )
  return list
    .map((f) => {
      const type = f.attrs.mode & 0o170000
      return {
        name: f.filename,
        path: posix.join(dir, f.filename),
        isDir: type === 0o040000,
        isLink: type === 0o120000,
        size: f.attrs.size,
        mtime: f.attrs.mtime * 1000,
        mode: f.attrs.mode
      }
    })
    .sort((a, b) => Number(b.isDir) - Number(a.isDir) || a.name.localeCompare(b.name))
}

export async function sftpStatDir(sessionId: string, path: string): Promise<boolean> {
  const sftp = sftpOf(sessionId)
  const st = await call<{ isDirectory(): boolean }>((cb) => sftp.stat(path, cb as never))
  return st.isDirectory()
}

export function sftpMkdir(sessionId: string, path: string): Promise<void> {
  const sftp = sftpOf(sessionId)
  return call((cb) => sftp.mkdir(path, cb as never))
}

export function sftpRename(sessionId: string, from: string, to: string): Promise<void> {
  const sftp = sftpOf(sessionId)
  return call((cb) => sftp.rename(from, to, cb as never))
}

export async function sftpDelete(sessionId: string, path: string, isDir: boolean): Promise<void> {
  const sftp = sftpOf(sessionId)
  if (!isDir) return call((cb) => sftp.unlink(path, cb as never))
  for (const e of await sftpList(sessionId, path)) {
    if (e.name === '.' || e.name === '..') continue
    await sftpDelete(sessionId, e.path, e.isDir && !e.isLink)
  }
  return call((cb) => sftp.rmdir(path, cb as never))
}

export function sftpTransfer(
  sessionId: string,
  direction: 'upload' | 'download',
  localPath: string,
  remotePath: string,
  name: string,
  total: number
): string {
  const sftp = sftpOf(sessionId)
  const transferId = randomUUID()
  let last = 0
  const step = (transferred: number, _chunk: number, size: number) => {
    const now = Date.now()
    if (now - last < 120 && transferred < size) return
    last = now
    send('sftp:progress', { transferId, sessionId, name, direction, transferred, total: size, done: false })
  }
  const done = (err?: Error | null) =>
    send('sftp:progress', {
      transferId,
      sessionId,
      name,
      direction,
      transferred: err ? 0 : total,
      total,
      done: true,
      error: err?.message
    })
  send('sftp:progress', { transferId, sessionId, name, direction, transferred: 0, total, done: false })
  if (direction === 'download') sftp.fastGet(remotePath, localPath, { step }, done)
  else sftp.fastPut(localPath, remotePath, { step }, done)
  return transferId
}
