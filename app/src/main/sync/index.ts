// End-to-end encrypted cloud sync. Design in docs/SYNC.md.
//
// The server only sees ciphertext. Every vault item (and, if enabled, every
// history entry) is sealed with a random vault key; the vault key is sealed with
// a master key derived from the master password, which never leaves this device.
//
// Sync loop: pull everything after our cursor and merge it, then push records
// marked dirty. A push based on an old revision comes back as a conflict; the
// copy with the newer updatedAt wins (last write wins) and the loop retries.

import { app, net } from 'electron'
import { hostname } from 'node:os'
import { vault, type SyncKind, type SyncRecord, type SyncSecrets } from '../vault'
import { deriveKeys, newKdf, newVaultKey, openText, sealText, type Kdf } from './crypto'
import { DEFAULT_SYNC_SERVER } from '@shared/meta'
import type { SyncAccountInfo, SyncStatus } from '@shared/types'

const AUTO_EVERY_MS = 5 * 60 * 1000
const AFTER_CHANGE_MS = 4000
const PUSH_BATCH = 200

interface WireItem {
  id: string
  revision: number
  blob: string
  deleted: boolean
}

interface Payload {
  v: 1
  kind: SyncKind
  data: SyncRecord
}

class SyncError extends Error {
  constructor(
    message: string,
    readonly code: string = 'error',
    readonly status = 0
  ) {
    super(message)
  }
}

type Emit = (channel: string, payload: unknown) => void

let emit: Emit = () => {}
let running: Promise<void> | null = null
let again = false
let changeTimer: NodeJS.Timeout | null = null
let interval: NodeJS.Timeout | null = null
let state: SyncStatus['state'] = 'off'
let lastError: string | null = null

export function status(): SyncStatus {
  const secrets = vault.syncSecrets
  const s = vault.getSettings().sync
  return {
    state: secrets ? state : 'off',
    signedIn: !!secrets,
    email: secrets?.email ?? '',
    serverUrl: secrets?.serverUrl ?? s.serverUrl ?? DEFAULT_SYNC_SERVER,
    lastSyncedAt: s.lastSyncedAt,
    error: secrets ? lastError : null
  }
}

function publish(): void {
  emit('sync:status', status())
}

function setState(next: SyncStatus['state'], error: string | null = null): void {
  state = next
  lastError = error
  publish()
}

/** https only, except a local server for testing. */
export function normalizeServer(input: string): string {
  let url: URL
  try {
    url = new URL(input.trim())
  } catch {
    throw new SyncError('Enter a valid server address, like https://coderxbd.com')
  }
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)
  if (url.protocol !== 'https:' && !(local && url.protocol === 'http:')) {
    throw new SyncError('The sync server must use https://')
  }
  return url.origin + url.pathname.replace(/\/+$/, '')
}

async function request<T>(server: string, path: string, init: { method?: string; body?: unknown; token?: string } = {}): Promise<T> {
  let res: Response
  try {
    res = await net.fetch(`${server}/api/v1/sync${path}`, {
      method: init.method ?? 'GET',
      headers: {
        Accept: 'application/json',
        'User-Agent': `KeyPort/${app.getVersion()}`,
        ...(init.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(init.token ? { Authorization: `Bearer ${init.token}` } : {})
      },
      body: init.body !== undefined ? JSON.stringify(init.body) : undefined,
      signal: AbortSignal.timeout(30_000)
    })
  } catch {
    throw new SyncError(`Can't reach ${new URL(server).host}. Check your connection.`, 'network')
  }
  let data: any = null
  try {
    data = await res.json()
  } catch {
    /* not JSON */
  }
  if (!res.ok) {
    if (res.status === 429) throw new SyncError('Too many attempts. Wait a minute and try again.', 'rate_limited', 429)
    if (data === null) {
      if (res.status >= 500) throw new SyncError(`The sync server had an error (HTTP ${res.status}). Try again later.`, 'server_error', res.status)
      throw new SyncError('That address is not a KeyPort sync server.', 'not_sync_server', res.status)
    }
    const fieldError = data?.errors ? (Object.values(data.errors)[0] as string[])?.[0] : null
    throw new SyncError(data?.message && !fieldError ? data.message : (fieldError ?? data?.message ?? `The server answered ${res.status}.`), data?.code ?? 'error', res.status)
  }
  if (data === null) throw new SyncError('That address is not a KeyPort sync server.', 'not_sync_server')
  return data as T
}

function device(): { name: string; platform: string } {
  return { name: hostname().slice(0, 100) || 'KeyPort', platform: process.platform }
}

function key(secrets: SyncSecrets): Uint8Array {
  return new Uint8Array(Buffer.from(secrets.vaultKey, 'base64'))
}

/** The record without local-only fields. */
function strip(record: SyncRecord): SyncRecord {
  const { dirty: _d, revision: _r, ...rest } = record
  return rest as SyncRecord
}

function sameContent(a: SyncRecord, b: SyncRecord): boolean {
  const norm = (r: SyncRecord) => JSON.stringify(Object.entries(strip(r)).sort(([x], [y]) => x.localeCompare(y)))
  return norm(a) === norm(b)
}

function decrypt(secrets: SyncSecrets, item: WireItem): Payload | null {
  try {
    const payload = JSON.parse(openText(key(secrets), item.blob)) as Payload
    if (payload.v !== 1 || (payload.kind !== 'item' && payload.kind !== 'history') || payload.data?.id !== item.id) return null
    return payload
  } catch {
    console.warn('[sync] could not decrypt item', item.id)
    return null
  }
}

/** Merges one server record into the vault. Returns true when the vault changed. */
function merge(secrets: SyncSecrets, item: WireItem): boolean {
  const payload = decrypt(secrets, item)
  if (!payload) return false
  if (payload.kind === 'history' && !vault.getSettings().syncHistory) return false
  const local = vault.find(payload.kind, item.id)
  if (!local || !local.dirty || payload.data.updatedAt > local.updatedAt || sameContent(local, payload.data)) {
    vault.applyRemote(payload.kind, payload.data, item.revision)
    return true
  }
  // Ours is newer: keep it, and push it on top of the server copy.
  vault.setBaseRevision(payload.kind, item.id, item.revision)
  return false
}

async function runOnce(): Promise<void> {
  const secrets = vault.syncSecrets
  if (!secrets) return
  const settings = vault.getSettings()
  let cursor = settings.sync.cursor
  let changed = false

  // Pull
  for (;;) {
    const page = await request<{ items: WireItem[]; cursor: number; more: boolean; reset?: boolean }>(
      secrets.serverUrl,
      `/items?since=${cursor}`,
      { token: secrets.token }
    )
    if (page.reset) {
      // The server lost our history (account recreated). Start over and upload everything.
      cursor = 0
      vault.resetSyncState()
      continue
    }
    for (const item of page.items) changed = merge(secrets, item) || changed
    cursor = page.cursor
    if (!page.more) break
  }

  // Push, retrying after conflicts.
  for (let round = 0; round < 4; round++) {
    const dirty = vault.dirtyRecords(vault.getSettings().syncHistory)
    if (!dirty.length) break
    for (let i = 0; i < dirty.length; i += PUSH_BATCH) {
      const batch = dirty.slice(i, i + PUSH_BATCH)
      const res = await request<{ accepted: { id: string; revision: number }[]; conflicts: WireItem[]; cursor: number }>(
        secrets.serverUrl,
        '/items',
        {
          method: 'POST',
          token: secrets.token,
          body: {
            items: batch.map(({ kind, record }) => ({
              id: record.id,
              base_revision: record.revision ?? 0,
              blob: sealText(key(secrets), JSON.stringify({ v: 1, kind, data: strip(record) } satisfies Payload)),
              deleted: !!record.deletedAt
            }))
          }
        }
      )
      const byId = new Map(batch.map((b) => [b.record.id, b]))
      for (const a of res.accepted) {
        const b = byId.get(a.id)
        if (b) vault.markPushed(b.kind, a.id, a.revision, b.record.updatedAt)
      }
      for (const c of res.conflicts) changed = merge(secrets, c) || changed
    }
  }

  vault.setSettings({ sync: { ...vault.getSettings().sync, cursor, lastSyncedAt: Date.now() } })
  if (changed) emit('vault:changed', { source: 'sync' })
}

/** Runs a sync now, or once more right after the one in progress. */
export function syncNow(): Promise<void> {
  if (!vault.syncSecrets) return Promise.resolve()
  if (running) {
    again = true
    return running
  }
  setState('syncing')
  running = (async () => {
    try {
      do {
        again = false
        await runOnce()
      } while (again)
      setState('idle')
    } catch (err) {
      const e = err as SyncError
      if (e.status === 401) {
        await signOutLocally()
        lastError = 'You were signed out of sync. Sign in again.'
        publish()
      } else setState('error', e.message)
      throw err
    } finally {
      running = null
    }
  })()
  return running
}

function quietSync(): void {
  syncNow().catch((err) => console.warn('[sync]', (err as Error).message))
}

async function signIn(secrets: SyncSecrets): Promise<void> {
  // Everything local is new to this account.
  vault.resetSyncState()
  vault.setSyncSecrets(secrets)
  vault.setSettings({ sync: { ...vault.getSettings().sync, enabled: true, serverUrl: secrets.serverUrl, email: secrets.email, cursor: 0, lastSyncedAt: null } })
  schedule()
  await syncNow()
}

export async function register(server: string, email: string, password: string): Promise<SyncStatus> {
  const serverUrl = normalizeServer(server)
  const info = await request<{ service: string; registration: boolean }>(serverUrl, '')
  if (info.service !== 'keyport-sync') throw new SyncError('That address is not a KeyPort sync server.')
  if (!info.registration) throw new SyncError('This server is not accepting new accounts.')

  const mail = email.trim().toLowerCase()
  const kdf = newKdf()
  const { masterKey, authKey } = await deriveKeys(password, kdf)
  const vaultKey = newVaultKey()
  const res = await request<{ token: string }>(serverUrl, '/register', {
    method: 'POST',
    body: {
      email: mail,
      auth_key: authKey,
      kdf,
      protected_vault_key: sealText(masterKey, Buffer.from(vaultKey).toString('base64')),
      device: device()
    }
  })
  await signIn({ serverUrl, email: mail, token: res.token, vaultKey: Buffer.from(vaultKey).toString('base64') })
  return status()
}

export async function login(server: string, email: string, password: string): Promise<SyncStatus> {
  const serverUrl = normalizeServer(server)
  const mail = email.trim().toLowerCase()
  const { kdf } = await request<{ kdf: Kdf }>(serverUrl, '/prelogin', { method: 'POST', body: { email: mail } })
  const { masterKey, authKey } = await deriveKeys(password, kdf)
  const res = await request<{ token: string; protected_vault_key: string }>(serverUrl, '/login', {
    method: 'POST',
    body: { email: mail, auth_key: authKey, device: device() }
  })
  let vaultKey: string
  try {
    vaultKey = openText(masterKey, res.protected_vault_key)
  } catch {
    throw new SyncError('Could not unlock the synced vault with this master password.')
  }
  await signIn({ serverUrl, email: mail, token: res.token, vaultKey })
  return status()
}

async function signOutLocally(): Promise<void> {
  vault.setSyncSecrets(null)
  vault.setSettings({ sync: { ...vault.getSettings().sync, enabled: false, cursor: 0, lastSyncedAt: null } })
  vault.resetSyncState()
  schedule()
  state = 'off'
  lastError = null
  publish()
}

export async function logout(): Promise<SyncStatus> {
  const secrets = vault.syncSecrets
  if (secrets) {
    try {
      await request(secrets.serverUrl, '/logout', { method: 'POST', token: secrets.token })
    } catch {
      /* the local sign-out still happens */
    }
  }
  await signOutLocally()
  return status()
}

export async function account(): Promise<SyncAccountInfo | null> {
  const secrets = vault.syncSecrets
  if (!secrets) return null
  const res = await request<{ account: Omit<SyncAccountInfo, 'devices'>; devices: SyncAccountInfo['devices'] }>(secrets.serverUrl, '/account', { token: secrets.token })
  return { ...res.account, devices: res.devices }
}

export async function revokeDevice(id: number): Promise<void> {
  const secrets = vault.syncSecrets
  if (!secrets) return
  await request(secrets.serverUrl, `/devices/${id}`, { method: 'DELETE', token: secrets.token })
}

/** Deletes the account and everything on the server. Local data stays. */
export async function deleteAccount(password: string): Promise<SyncStatus> {
  const secrets = vault.syncSecrets
  if (!secrets) return status()
  const { kdf } = await request<{ kdf: Kdf }>(secrets.serverUrl, '/prelogin', { method: 'POST', body: { email: secrets.email } })
  const { authKey } = await deriveKeys(password, kdf)
  await request(secrets.serverUrl, '/account/delete', { method: 'POST', token: secrets.token, body: { auth_key: authKey } })
  await signOutLocally()
  return status()
}

function schedule(): void {
  if (interval) clearInterval(interval)
  interval = null
  if (!vault.syncSecrets) return
  interval = setInterval(quietSync, AUTO_EVERY_MS)
}

export function init(e: Emit): void {
  emit = e
  vault.onLocalChange = () => {
    if (!vault.syncSecrets) return
    if (changeTimer) clearTimeout(changeTimer)
    changeTimer = setTimeout(quietSync, AFTER_CHANGE_MS)
  }
  if (vault.syncSecrets) {
    state = 'idle'
    schedule()
    setTimeout(quietSync, 3000)
  }
}
