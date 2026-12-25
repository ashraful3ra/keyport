import type {
  ConnectOptions,
  HistoryEntry,
  ForwardState,
  Settings,
  SftpEntry,
  UpdateInfo,
  SyncStatus,
  SyncAccountInfo,
  VaultItem
} from '@shared/types'

/**
 * Vue state is made of Proxies, which Electron IPC can't clone ("An object could
 * not be cloned"). Every argument is turned into plain data before it is sent.
 */
function plain<T>(v: T): T {
  // undefined becomes null so a cleared field (like a host color) still overrides the saved value.
  return v !== null && typeof v === 'object' ? (JSON.parse(JSON.stringify(v, (_k, x) => (x === undefined ? null : x))) as T) : v
}

const k = () => {
  const bridge = window.keyport
  return { ...bridge, invoke: <T>(channel: string, ...args: unknown[]) => bridge.invoke<T>(channel, ...args.map(plain)) }
}

export const api = {
  vault: {
    list: () => k().invoke<VaultItem[]>('vault:list'),
    upsert: <T extends VaultItem>(item: Partial<T> & { type: T['type'] }) => k().invoke<T>('vault:upsert', item),
    remove: (id: string) => k().invoke<void>('vault:remove', id),
    info: () => k().invoke<{ encrypted: boolean; path: string }>('vault:info')
  },
  history: {
    list: () => k().invoke<HistoryEntry[]>('history:list'),
    add: (command: string, hostId: string, hostLabel: string) => k().invoke<HistoryEntry | null>('history:add', command, hostId, hostLabel),
    remove: (ids: string[]) => k().invoke<void>('history:remove', ids),
    clear: () => k().invoke<void>('history:clear')
  },
  settings: {
    get: () => k().invoke<Settings>('settings:get'),
    set: (patch: Partial<Settings>) => k().invoke<Settings>('settings:set', patch)
  },
  ssh: {
    connect: (opts: ConnectOptions) => k().invoke<void>('ssh:connect', opts),
    answerHostKey: (promptId: string, accept: boolean) => k().invoke<void>('ssh:hostkey-answer', promptId, accept)
  },
  local: {
    open: (id: string, cols: number, rows: number) => k().invoke<void>('local:open', id, cols, rows)
  },
  session: {
    write: (id: string, data: string) => k().write(id, data),
    resize: (id: string, cols: number, rows: number) => k().resize(id, cols, rows),
    close: (id: string) => k().invoke<void>('session:close', id)
  },
  sftp: {
    open: (opts: ConnectOptions) => k().invoke<string>('sftp:open', opts),
    list: (id: string, dir: string) => k().invoke<SftpEntry[]>('sftp:list', id, dir),
    isDir: (id: string, path: string) => k().invoke<boolean>('sftp:isdir', id, path),
    mkdir: (id: string, path: string) => k().invoke<void>('sftp:mkdir', id, path),
    rename: (id: string, from: string, to: string) => k().invoke<void>('sftp:rename', id, from, to),
    remove: (id: string, path: string, isDir: boolean) => k().invoke<void>('sftp:delete', id, path, isDir),
    download: (id: string, path: string, name: string, size: number) =>
      k().invoke<string | null>('sftp:download', id, path, name, size),
    upload: (id: string, dir: string, paths?: string[]) => k().invoke<string[]>('sftp:upload', id, dir, paths)
  },
  keys: {
    generate: (type: 'ed25519' | 'rsa' | 'ecdsa', comment: string, passphrase?: string) =>
      k().invoke<{ privateKey: string; publicKey: string; keyType: string }>('key:generate', type, comment, passphrase),
    inspect: (privateKey: string, passphrase?: string) =>
      k().invoke<{ publicKey: string; keyType: string }>('key:inspect', privateKey, passphrase),
    importFile: () => k().invoke<{ name: string; content: string } | null>('key:import-file')
  },
  forwards: {
    start: (id: string) => k().invoke<void>('forward:start', id),
    stop: (id: string) => k().invoke<void>('forward:stop', id),
    states: () => k().invoke<ForwardState[]>('forward:states')
  },
  sync: {
    status: () => k().invoke<SyncStatus>('sync:status'),
    register: (server: string, email: string, password: string) => k().invoke<SyncStatus>('sync:register', server, email, password),
    login: (server: string, email: string, password: string) => k().invoke<SyncStatus>('sync:login', server, email, password),
    logout: () => k().invoke<SyncStatus>('sync:logout'),
    now: () => k().invoke<SyncStatus>('sync:now'),
    account: () => k().invoke<SyncAccountInfo | null>('sync:account'),
    revokeDevice: (id: number) => k().invoke<void>('sync:revoke-device', id),
    deleteAccount: (password: string) => k().invoke<SyncStatus>('sync:delete-account', password)
  },
  update: {
    state: () => k().invoke<UpdateInfo | null>('update:state'),
    check: () => k().invoke<UpdateInfo | null>('update:check'),
    install: () => k().invoke<boolean>('update:install'),
    restart: () => k().invoke<void>('update:restart')
  },
  importSshConfig: () => k().invoke<number>('import:ssh-config'),
  appVersion: () => k().invoke<string>('app:version'),
  openExternal: (url: string) => k().invoke<void>('app:open-external', url),
  isMaximized: () => k().invoke<boolean>('win:is-maximized'),
  on: (channel: string, cb: (payload: any) => void) => k().on(channel, cb),
  win: () => k().win,
  pathForFile: (f: File) => k().pathForFile(f)
}
