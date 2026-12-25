import { contextBridge, ipcRenderer, webUtils } from 'electron'

type Result<T> = { ok: true; value: T } | { ok: false; error: string }

async function invoke<T>(channel: string, ...args: unknown[]): Promise<T> {
  const res = (await ipcRenderer.invoke(channel, ...args)) as Result<T>
  if (!res.ok) throw new Error(res.error)
  return res.value
}

const EVENTS = new Set([
  'session:data',
  'session:status',
  'ssh:hostkey',
  'ssh:hostkey-dismissed',
  'sftp:progress',
  'forward:state',
  'vault:changed',
  'win:maximized',
  'update:available',
  'update:progress',
  'update:open',
  'sync:status'
])

const api = {
  invoke,
  on(channel: string, cb: (payload: any) => void): () => void {
    if (!EVENTS.has(channel)) throw new Error(`Unknown event ${channel}`)
    const listener = (_e: unknown, payload: unknown) => cb(payload)
    ipcRenderer.on(channel, listener)
    return () => ipcRenderer.removeListener(channel, listener)
  },
  write(sessionId: string, data: string): void {
    ipcRenderer.send('session:write', sessionId, data)
  },
  resize(sessionId: string, cols: number, rows: number): void {
    ipcRenderer.send('session:resize', sessionId, cols, rows)
  },
  win: {
    minimize: () => ipcRenderer.send('win:minimize'),
    toggleMaximize: () => ipcRenderer.send('win:toggle-maximize'),
    close: () => ipcRenderer.send('win:close')
  },
  /** Real path of a dropped File (Electron 32+ removed File.path). */
  pathForFile(file: File): string {
    return webUtils.getPathForFile(file)
  },
  platform: process.platform
}

export type KeyPortApi = typeof api

contextBridge.exposeInMainWorld('keyport', api)
