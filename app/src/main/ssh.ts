import { Client, type ConnectConfig, utils } from 'ssh2'
import { createHash, randomUUID } from 'node:crypto'
import { existsSync } from 'node:fs'
import { vault } from './vault'
import type { Host, HostKeyPrompt, KnownHost, SshKey } from '@shared/types'

export type Emit = (channel: string, payload: unknown) => void

let emit: Emit = () => {}
export function setEmitter(fn: Emit): void {
  emit = fn
}
export function send(channel: string, payload: unknown): void {
  emit(channel, payload)
}

// ---------- host key verification ----------

const pendingPrompts = new Map<string, (accept: boolean) => void>()

export function answerHostKey(promptId: string, accept: boolean): void {
  const answer = pendingPrompts.get(promptId)
  pendingPrompts.delete(promptId)
  answer?.(accept)
}

/** OpenSSH style fingerprint: SHA256:<base64 without padding> */
function fingerprint(key: Buffer): string {
  return 'SHA256:' + createHash('sha256').update(key).digest('base64').replace(/=+$/, '')
}

function keyTypeOf(key: Buffer): string {
  try {
    const len = key.readUInt32BE(0)
    return key.subarray(4, 4 + len).toString('ascii')
  } catch {
    return 'unknown'
  }
}

function verifyHostKey(host: string, port: number, key: Buffer, cb: (ok: boolean) => void): (() => void) | undefined {
  const fp = fingerprint(key)
  const keyType = keyTypeOf(key)
  const known = vault
    .all()
    .find((i): i is KnownHost => i.type === 'knownhost' && i.host === host && i.port === port)

  if (known && known.fingerprint === fp) {
    cb(true)
    return
  }

  const prompt: HostKeyPrompt = {
    promptId: randomUUID(),
    host,
    port,
    keyType,
    fingerprint: fp,
    previousFingerprint: known?.fingerprint
  }
  pendingPrompts.set(prompt.promptId, (accept) => {
    if (accept) {
      vault.upsert({
        ...(known ?? {}),
        type: 'knownhost',
        host,
        port,
        keyType,
        fingerprint: fp
      } as KnownHost)
      send('vault:changed', null)
    }
    cb(accept)
  })
  send('ssh:hostkey', prompt)
  return () => {
    if (pendingPrompts.delete(prompt.promptId)) send('ssh:hostkey-dismissed', prompt.promptId)
  }
}

// ---------- connecting ----------

export interface Target {
  label: string
  address: string
  port: number
  username: string
  auth: Host['auth']
  password?: string
  key?: SshKey
  keepAlive?: number
}

export function targetFromHost(host: Host, oneTimePassword?: string): Target {
  return {
    label: host.label || host.address,
    address: host.address,
    port: host.port || 22,
    username: host.username,
    auth: host.auth,
    password: oneTimePassword ?? host.password,
    key: vault.get<SshKey>(host.keyId),
    keepAlive: host.keepAlive
  }
}

/** Opens an authenticated SSH connection. Rejects with a readable message. */
export function connectClient(t: Target, signal?: AbortSignal): Promise<Client> {
  return new Promise((resolve, reject) => {
    signal?.throwIfAborted()
    const client = new Client()
    let dismissPrompt: (() => void) | undefined
    const config: ConnectConfig = {
      host: t.address,
      port: t.port,
      username: t.username,
      readyTimeout: 20000,
      keepaliveInterval: (t.keepAlive ?? 30) * 1000,
      keepaliveCountMax: 3,
      tryKeyboard: true,
      hostVerifier: (key: Buffer, cb: (ok: boolean) => void) => {
        if (signal?.aborted) return cb(false)
        dismissPrompt?.()
        dismissPrompt = verifyHostKey(t.address, t.port, key, cb)
      }
    } as ConnectConfig

    if (t.auth === 'password') {
      config.password = t.password ?? ''
    } else if (t.auth === 'key') {
      if (!t.key) return reject(new Error('No SSH key selected for this host.'))
      config.privateKey = t.key.privateKey
      if (t.key.passphrase) config.passphrase = t.key.passphrase
      if (t.password) config.password = t.password
    } else if (t.auth === 'agent') {
      if (process.platform === 'win32') {
        // Windows OpenSSH agent service, or Pageant through SSH_AUTH_SOCK=pageant.
        config.agent = process.env.SSH_AUTH_SOCK || '\\\\.\\pipe\\openssh-ssh-agent'
      } else {
        const sock = process.env.SSH_AUTH_SOCK
        if (!sock || !existsSync(sock)) {
          return reject(new Error('SSH agent not found. Is ssh-agent running (SSH_AUTH_SOCK)?'))
        }
        config.agent = sock
      }
    }

    client.on('keyboard-interactive', (_name, _instr, _lang, prompts, finish) => {
      finish(prompts.map(() => t.password ?? ''))
    })

    let settled = false
    function finish(): boolean {
      if (settled) return false
      settled = true
      signal?.removeEventListener('abort', abort)
      dismissPrompt?.()
      return true
    }
    function abort(): void {
      if (!finish()) return
      reject(new Error('SSH connection cancelled.'))
      client.destroy()
    }

    client.once('ready', () => {
      // Send keystrokes right away. With Nagle's algorithm on (Node's default)
      // each small packet waits for the previous one to be acknowledged, so
      // typing and backspace lag. OpenSSH turns it off for interactive sessions.
      client.setNoDelay(true)
      if (finish()) resolve(client)
    })
    client.on('error', (err: Error & { level?: string }) => {
      if (finish()) reject(new Error(humanError(err)))
    })
    client.once('close', () => {
      dismissPrompt?.()
      if (finish()) reject(new Error('Connection closed by the server.'))
    })
    signal?.addEventListener('abort', abort, { once: true })

    try {
      client.connect(config)
    } catch (err) {
      if (finish()) reject(new Error(humanError(err as Error)))
    }
  })
}

function humanError(err: Error & { level?: string; code?: string }): string {
  const msg = err.message || String(err)
  if (err.level === 'client-authentication' || /authentication methods failed/i.test(msg)) {
    return 'Authentication failed. Check the username, password or key.'
  }
  if (/host key verification failed|hostVerifier/i.test(msg)) return 'Host key was rejected.'
  if (err.code === 'ECONNREFUSED') return 'Connection refused. Is SSH running on that port?'
  if (err.code === 'ENOTFOUND' || err.code === 'EAI_AGAIN') return 'Host not found. Check the address.'
  if (err.code === 'ETIMEDOUT' || /timed out/i.test(msg)) return 'Connection timed out.'
  if (err.code === 'EHOSTUNREACH' || err.code === 'ENETUNREACH') return 'Host is unreachable.'
  if (/encrypted private OpenSSH key|passphrase/i.test(msg)) return 'The key needs a passphrase (or it is wrong).'
  return msg
}

// ---------- keys ----------

export function generateKey(type: 'ed25519' | 'rsa' | 'ecdsa', comment: string, passphrase?: string) {
  const opts: Record<string, unknown> = { comment }
  if (type === 'rsa') opts.bits = 4096
  if (type === 'ecdsa') opts.bits = 256
  if (passphrase) {
    opts.passphrase = passphrase
    opts.cipher = 'aes256-ctr'
  }
  const pair = utils.generateKeyPairSync(type as 'ed25519', opts as never)
  return { privateKey: pair.private, publicKey: pair.public.trim(), keyType: keyTypeName(type) }
}

function keyTypeName(type: string): string {
  return type === 'ed25519' ? 'ED25519' : type === 'rsa' ? 'RSA 4096' : 'ECDSA 256'
}

/** Validates a private key and derives its public key. */
export function inspectKey(privateKey: string, passphrase?: string) {
  const parsed = utils.parseKey(privateKey, passphrase || undefined)
  if (parsed instanceof Error) {
    if (/encrypted|passphrase/i.test(parsed.message)) {
      throw new Error(passphrase ? 'Wrong passphrase for this key.' : 'This key is encrypted: enter its passphrase.')
    }
    throw new Error('Not a valid private key: ' + parsed.message)
  }
  const key = Array.isArray(parsed) ? parsed[0] : parsed
  if (!key.isPrivateKey()) throw new Error('This is a public key. Paste the private key.')
  const pub = `${key.type} ${key.getPublicSSH().toString('base64')}${key.comment ? ' ' + key.comment : ''}`
  const type = key.type.replace(/^ssh-/, '').replace(/^ecdsa-sha2-nistp/, 'ECDSA ').toUpperCase()
  return { publicKey: pub, keyType: type }
}
