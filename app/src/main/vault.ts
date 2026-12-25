import { app, safeStorage } from 'electron'
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync, chmodSync } from 'node:fs'
import { join } from 'node:path'
import { randomUUID } from 'node:crypto'
import { DEFAULT_SETTINGS, type HistoryEntry, type Settings, type VaultItem } from '@shared/types'

const HISTORY_LIMIT = 2000

/** Cloud sync credentials. Kept out of Settings so they never reach the renderer. */
export interface SyncSecrets {
  serverUrl: string
  email: string
  token: string
  /** base64 of the 32 byte vault key that encrypts every synced item. */
  vaultKey: string
}

export type SyncKind = 'item' | 'history'
export type SyncRecord = VaultItem | HistoryEntry

interface VaultFile {
  version: 1
  items: Record<string, VaultItem>
  settings: Settings
  history: HistoryEntry[]
  syncSecrets?: SyncSecrets | null
}

/**
 * Local vault. Holds every host, key, snippet etc. on disk.
 * The file is encrypted with Electron safeStorage (GNOME Keyring / KWallet via
 * libsecret). Without a keyring it falls back to a 0600 plain JSON file.
 */
class Vault {
  private data: VaultFile = { version: 1, items: {}, settings: structuredClone(DEFAULT_SETTINGS), history: [] }
  private dir = ''
  private saveTimer: NodeJS.Timeout | null = null
  private dirty = false
  private writing: Promise<void> = Promise.resolve()
  private writesInProgress = 0
  private migratePlain = false
  encrypted = false
  /** Called after a local change, so sync can push it. Not called for changes that came from sync. */
  onLocalChange: () => void = () => {}

  private changed(): void {
    this.scheduleSave()
    this.onLocalChange()
  }

  private get encPath(): string {
    return join(this.dir, 'vault.dat')
  }
  private get plainPath(): string {
    return join(this.dir, 'vault.json')
  }

  async load(): Promise<void> {
    this.dir = app.getPath('userData')
    mkdirSync(this.dir, { recursive: true, mode: 0o700 })
    this.encrypted = await this.canEncrypt()
    this.migratePlain = false

    let raw: string
    let reEncrypt: boolean
    if (existsSync(this.encPath)) {
      if (!this.encrypted) throw new Error('Unlock your system keyring to open the saved vault.')
      const result = await safeStorage.decryptStringAsync(readFileSync(this.encPath))
      if (!result.result) {
        throw new Error('The system keyring could not unlock the saved vault.')
      }
      raw = result.result
      reEncrypt = result.shouldReEncrypt
    } else if (existsSync(this.plainPath)) {
      raw = readFileSync(this.plainPath, 'utf8')
      reEncrypt = this.encrypted
      this.migratePlain = reEncrypt
    } else {
      return
    }

    const parsed = JSON.parse(raw) as Partial<VaultFile> | null
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed) || parsed.version !== 1) {
      throw new Error('The saved vault has an unsupported format.')
    }
    this.data = {
      version: 1,
      items: parsed.items ?? {},
      history: parsed.history ?? [],
      syncSecrets: parsed.syncSecrets ?? null,
      settings: {
        ...structuredClone(DEFAULT_SETTINGS),
        ...parsed.settings,
        updates: { ...DEFAULT_SETTINGS.updates, ...parsed.settings?.updates },
        sync: { ...DEFAULT_SETTINGS.sync, ...parsed.settings?.sync }
      }
    }
    if (reEncrypt) {
      this.dirty = true
      await this.flush()
    }
  }

  /** basic_text means Chromium only obfuscates, so treat it as not encrypted. */
  private async canEncrypt(): Promise<boolean> {
    if (!(await safeStorage.isAsyncEncryptionAvailable())) return false
    if (process.platform === 'linux') {
      const backend = safeStorage.getSelectedStorageBackend()
      return backend !== 'basic_text' && backend !== 'unknown'
    }
    return true
  }

  private scheduleSave(): void {
    this.dirty = true
    if (this.saveTimer) clearTimeout(this.saveTimer)
    this.saveTimer = setTimeout(() => {
      void this.flush().catch((err) => console.error('[vault] save failed', err))
    }, 150)
  }

  get hasPendingWrites(): boolean {
    return this.dirty || this.writesInProgress > 0
  }

  /** Writes the vault atomically. Calls are serialized so writes never interleave. */
  flush(): Promise<void> {
    if (this.saveTimer) {
      clearTimeout(this.saveTimer)
      this.saveTimer = null
    }
    this.writesInProgress++
    this.writing = this.writing.catch(() => {}).then(async () => {
      if (!this.dirty) return
      this.dirty = false
      const json = JSON.stringify(this.data)
      const target = this.encrypted ? this.encPath : this.plainPath
      const tmp = `${target}.tmp`
      const body = this.encrypted ? await safeStorage.encryptStringAsync(json) : json
      writeFileSync(tmp, body, { mode: 0o600 })
      renameSync(tmp, target)
      chmodSync(target, 0o600)
      // Retire only the plaintext file this session migrated.
      if (this.migratePlain) {
        rmSync(this.plainPath, { force: true })
        this.migratePlain = false
      }
    }).catch((err) => {
      this.dirty = true
      throw err
    }).finally(() => {
      this.writesInProgress--
    })
    return this.writing
  }

  /** Live items only (soft deleted items are hidden). */
  all(): VaultItem[] {
    return Object.values(this.data.items).filter((i) => !i.deletedAt)
  }

  get<T extends VaultItem>(id: string | null | undefined): T | undefined {
    if (!id) return undefined
    const item = this.data.items[id]
    return item && !item.deletedAt ? (item as T) : undefined
  }

  upsert(input: Partial<VaultItem> & { type: VaultItem['type'] }): VaultItem {
    const now = Date.now()
    const existing = input.id ? this.data.items[input.id] : undefined
    const item = {
      ...existing,
      ...input,
      id: existing?.id ?? input.id ?? randomUUID(),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      deletedAt: null,
      revision: existing?.revision ?? 0,
      dirty: true
    } as VaultItem
    this.data.items[item.id] = item
    this.changed()
    return item
  }

  remove(id: string): void {
    const item = this.data.items[id]
    if (!item) return
    const now = Date.now()
    this.data.items[id] = { ...item, deletedAt: now, updatedAt: now, dirty: true }

    // Unlink references so nothing points at a deleted item.
    for (const other of Object.values(this.data.items)) {
      if (other.deletedAt) continue
      let changed = false
      const o = other as unknown as Record<string, unknown>
      for (const field of ['groupId', 'keyId', 'startupSnippetId']) {
        if (o[field] === id) {
          o[field] = null
          changed = true
        }
      }
      if (other.type === 'forward' && other.hostId === id) {
        other.deletedAt = now
        changed = true
      }
      if (changed) {
        other.updatedAt = now
        other.dirty = true
      }
    }
    this.changed()
  }

  getSettings(): Settings {
    return this.data.settings
  }

  setSettings(patch: Partial<Settings>): Settings {
    this.data.settings = { ...this.data.settings, ...patch }
    this.scheduleSave()
    return this.data.settings
  }

  // ---------- command history ----------

  listHistory(): HistoryEntry[] {
    return this.data.history.filter((h) => !h.deletedAt).sort((a, b) => b.updatedAt - a.updatedAt)
  }

  addHistory(command: string, hostId: string, hostLabel: string): HistoryEntry | null {
    const cmd = command.trim()
    if (!cmd || cmd.length > 1000) return null
    const now = Date.now()
    const existing = this.data.history.find((h) => h.command === cmd && h.hostId === hostId)
    if (existing) {
      Object.assign(existing, { count: existing.deletedAt ? 1 : existing.count + 1, hostLabel, updatedAt: now, deletedAt: null, dirty: true })
      this.changed()
      return existing
    }
    const entry: HistoryEntry = { id: randomUUID(), command: cmd, hostId, hostLabel, count: 1, createdAt: now, updatedAt: now, revision: 0, dirty: true }
    this.data.history.push(entry)
    const live = this.data.history.filter((h) => !h.deletedAt)
    if (live.length > HISTORY_LIMIT) {
      const oldest = live.sort((a, b) => a.updatedAt - b.updatedAt).slice(0, live.length - HISTORY_LIMIT)
      for (const h of oldest) Object.assign(h, { deletedAt: now, updatedAt: now, dirty: true })
    }
    this.changed()
    return entry
  }

  removeHistory(ids: string[]): void {
    const now = Date.now()
    for (const h of this.data.history) {
      if (ids.includes(h.id)) Object.assign(h, { deletedAt: now, updatedAt: now, dirty: true })
    }
    this.changed()
  }

  clearHistory(): void {
    this.removeHistory(this.data.history.map((h) => h.id))
  }

  // ---------- cloud sync ----------

  get syncSecrets(): SyncSecrets | null {
    return this.data.syncSecrets ?? null
  }

  setSyncSecrets(secrets: SyncSecrets | null): void {
    this.data.syncSecrets = secrets
    this.scheduleSave()
  }

  /** Every record, tombstones included, that should go to the server. */
  dirtyRecords(includeHistory: boolean): { kind: SyncKind; record: SyncRecord }[] {
    const out: { kind: SyncKind; record: SyncRecord }[] = []
    for (const record of Object.values(this.data.items)) if (record.dirty) out.push({ kind: 'item', record })
    if (includeHistory) for (const record of this.data.history) if (record.dirty) out.push({ kind: 'history', record })
    return out
  }

  find(kind: SyncKind, id: string): SyncRecord | undefined {
    return kind === 'item' ? this.data.items[id] : this.data.history.find((h) => h.id === id)
  }

  /** Stores a record that came from the server, as synced. */
  applyRemote(kind: SyncKind, record: SyncRecord, revision: number): void {
    const clean = { ...record, revision, dirty: false }
    if (kind === 'item') this.data.items[clean.id] = clean as VaultItem
    else {
      const i = this.data.history.findIndex((h) => h.id === clean.id)
      if (i >= 0) this.data.history[i] = clean as HistoryEntry
      else this.data.history.push(clean as HistoryEntry)
    }
    this.scheduleSave()
  }

  /** The server accepted a push. The record stays dirty if it changed again meanwhile. */
  markPushed(kind: SyncKind, id: string, revision: number, pushedUpdatedAt: number): void {
    const record = this.find(kind, id)
    if (!record) return
    record.revision = revision
    if (record.updatedAt === pushedUpdatedAt) record.dirty = false
    this.scheduleSave()
  }

  setBaseRevision(kind: SyncKind, id: string, revision: number): void {
    const record = this.find(kind, id)
    if (record) record.revision = revision
    this.scheduleSave()
  }

  /** Treat every record as never synced, e.g. after signing in to a different account. */
  resetSyncState(): void {
    for (const r of [...Object.values(this.data.items), ...this.data.history]) {
      r.revision = 0
      r.dirty = true
    }
    this.scheduleSave()
  }
}

export const vault = new Vault()
