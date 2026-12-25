import { DEFAULT_SYNC_SERVER } from './meta'

// Data model shared by the main process and the renderer.
// Every vault item carries sync metadata (revision, dirty, deletedAt) so the
// end-to-end encrypted cloud sync can be added later without a migration.
// See docs/SYNC.md.

export interface SyncMeta {
  id: string
  createdAt: number
  updatedAt: number
  /** Soft delete marker. Deleted items stay in the vault so the delete can sync. */
  deletedAt?: number | null
  /** Last revision confirmed by the sync server. 0 = never synced. */
  revision?: number
  /** True when the item changed locally since the last successful sync. */
  dirty?: boolean
}

export type AuthMethod = 'password' | 'key' | 'agent'

export interface Group extends SyncMeta {
  type: 'group'
  name: string
  color?: string
}

export interface Host extends SyncMeta {
  type: 'host'
  label: string
  address: string
  port: number
  username: string
  auth: AuthMethod
  password?: string
  keyId?: string | null
  groupId?: string | null
  tags: string[]
  color?: string
  startupSnippetId?: string | null
  /** Seconds, 0 = off */
  keepAlive?: number
  lastConnectedAt?: number | null
  /** Operating system seen on the last connect, like 'ubuntu' or 'almalinux'. */
  os?: string
}

export interface SshKey extends SyncMeta {
  type: 'key'
  label: string
  keyType: string
  privateKey: string
  publicKey: string
  passphrase?: string
}

export interface Snippet extends SyncMeta {
  type: 'snippet'
  label: string
  script: string
}

export type ForwardKind = 'local' | 'remote' | 'dynamic'

export interface PortForward extends SyncMeta {
  type: 'forward'
  label: string
  kind: ForwardKind
  hostId: string
  bindAddress: string
  bindPort: number
  destAddress?: string
  destPort?: number
}

export interface KnownHost extends SyncMeta {
  type: 'knownhost'
  host: string
  port: number
  keyType: string
  fingerprint: string
}

/** A command typed in a terminal. Kept outside VaultItem so typing never reloads the vault. */
export interface HistoryEntry extends SyncMeta {
  command: string
  /** Empty for the local terminal or quick connect. */
  hostId: string
  hostLabel: string
  count: number
}

export type VaultItem = Group | Host | SshKey | Snippet | PortForward | KnownHost
export type ItemType = VaultItem['type']

export type CursorStyle = 'block' | 'bar' | 'underline'

export interface Settings {
  terminalTheme: string
  fontFamily: string
  fontSize: number
  lineHeight: number
  cursorStyle: CursorStyle
  cursorBlink: boolean
  scrollback: number
  copyOnSelect: boolean
  confirmCloseTab: boolean
  /** Try again on its own when a connection fails or drops. */
  autoReconnect: boolean
  /** Colors errors, warnings, IPs, URLs, dates... in plain server output. */
  highlightOutput: boolean
  /** Save commands typed in terminals. */
  saveHistory: boolean
  updates: {
    /** Look for a new release on GitHub at startup and every 6 hours. */
    check: boolean
    /** A version the user chose to skip. */
    skipped: string | null
    /** Last version a desktop notification was shown for. */
    notified: string | null
  }
  /** Also sync command history (off by default). */
  syncHistory: boolean
  /** Written by the main process only. The renderer can't change it. */
  sync: {
    enabled: boolean
    serverUrl: string
    email: string
    lastSyncedAt: number | null
    cursor: number
  }
}

export const DEFAULT_SETTINGS: Settings = {
  terminalTheme: 'keyport',
  fontFamily: "'JetBrains Mono Variable', 'Fira Code', 'DejaVu Sans Mono', 'Liberation Mono', monospace",
  fontSize: 14,
  lineHeight: 1.2,
  cursorStyle: 'block',
  cursorBlink: true,
  scrollback: 10000,
  copyOnSelect: false,
  confirmCloseTab: true,
  autoReconnect: true,
  highlightOutput: true,
  saveHistory: true,
  updates: { check: true, skipped: null, notified: null },
  syncHistory: false,
  sync: { enabled: false, serverUrl: DEFAULT_SYNC_SERVER, email: '', lastSyncedAt: null, cursor: 0 }
}

export type SessionKind = 'ssh' | 'local' | 'sftp'
export type SessionStatus = 'connecting' | 'connected' | 'closed' | 'error'

export interface SessionStatusEvent {
  sessionId: string
  status: SessionStatus
  message?: string
}

export interface HostKeyPrompt {
  promptId: string
  host: string
  port: number
  keyType: string
  fingerprint: string
  /** Set when a different key was saved before: possible MITM. */
  previousFingerprint?: string
}

export interface SftpEntry {
  name: string
  path: string
  isDir: boolean
  isLink: boolean
  size: number
  mtime: number
  mode: number
}

export interface TransferProgress {
  transferId: string
  sessionId: string
  name: string
  direction: 'upload' | 'download'
  transferred: number
  total: number
  done: boolean
  error?: string
}

export interface ForwardState {
  forwardId: string
  status: 'starting' | 'running' | 'stopped' | 'error'
  message?: string
}

export interface ConnectOptions {
  sessionId: string
  hostId: string
  cols: number
  rows: number
  /** One-time password typed in the prompt, not saved. */
  password?: string
  /** For quick connect without a saved host. */
  adhoc?: { address: string; port: number; username: string }
}

export type InstallKind = 'appimage' | 'deb' | 'rpm' | 'tar' | 'nsis' | 'portable' | 'dev'

export interface UpdateInfo {
  version: string
  current: string
  name: string
  notes: string
  url: string
  publishedAt: string
  kind: InstallKind
  asset: { name: string; url: string; size: number; sha256: string | null } | null
}

export type UpdateProgress = { phase: 'downloading'; received: number; total: number } | { phase: 'installing' }

export type SyncState = 'off' | 'idle' | 'syncing' | 'error'

export interface SyncStatus {
  state: SyncState
  signedIn: boolean
  email: string
  serverUrl: string
  lastSyncedAt: number | null
  error: string | null
}

export interface SyncAccountInfo {
  email: string
  usage: { items: number; bytes: number; max_items: number; max_bytes: number }
  devices: { id: number; name: string; platform: string; last_seen_at: string | null; current: boolean }[]
}
