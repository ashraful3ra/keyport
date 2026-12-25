import { app, BrowserWindow, dialog, ipcMain, nativeTheme, shell } from 'electron'
import { existsSync, readFileSync, statSync } from 'node:fs'
import { basename, join, posix } from 'node:path'
import { homedir } from 'node:os'
import { vault } from './vault'
import { answerHostKey, generateKey, inspectKey, setEmitter } from './ssh'
import * as sessions from './sessions'
import * as forwards from './forwards'
import { readSshConfig } from './sshconfig'
import * as updater from './updater'
import * as sync from './sync'
import type { ConnectOptions, Host, Settings, SshKey, VaultItem } from '@shared/types'

let win: BrowserWindow | null = null

app.setName('KeyPort')

function createWindow(): void {
  nativeTheme.themeSource = 'dark'
  win = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 900,
    minHeight: 560,
    frame: false,
    backgroundColor: '#0b0f17',
    show: false,
    title: 'KeyPort',
    icon: join(__dirname, '../../resources/icon.png'),
    webPreferences: {
      preload: join(__dirname, '../preload/index.js'),
      sandbox: true,
      contextIsolation: true,
      nodeIntegration: false,
      spellcheck: false
    }
  })

  win.once('ready-to-show', () => win?.show())
  // A reload drops every terminal in the page, so close their SSH sessions too.
  win.webContents.on('did-start-loading', () => sessions.closeAll())
  win.on('maximize', () => win?.webContents.send('win:maximized', true))
  win.on('unmaximize', () => win?.webContents.send('win:maximized', false))

  // Links open in the system browser, never inside the app.
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https?:\/\//.test(url)) shell.openExternal(url)
    return { action: 'deny' }
  })
  win.webContents.on('will-navigate', (e, url) => {
    if (!url.startsWith('http://localhost') && !url.startsWith('file://')) e.preventDefault()
  })

  if (process.env.ELECTRON_RENDERER_URL) win.loadURL(process.env.ELECTRON_RENDERER_URL)
  else win.loadFile(join(__dirname, '../renderer/index.html'))
}

setEmitter((channel, payload) => {
  if (win && !win.isDestroyed()) win.webContents.send(channel, payload)
})

function handle(channel: string, fn: (...args: any[]) => unknown): void {
  ipcMain.handle(channel, async (_e, ...args) => {
    try {
      return { ok: true, value: await fn(...args) }
    } catch (err) {
      return { ok: false, error: (err as Error).message ?? String(err) }
    }
  })
}

function registerIpc(): void {
  // vault
  handle('vault:list', () => vault.all())
  handle('vault:upsert', (item: VaultItem) => {
    const saved = vault.upsert(item)
    win?.webContents.send('vault:changed', null)
    return saved
  })
  handle('vault:remove', (id: string) => {
    const item = vault.get<VaultItem>(id)
    if (item?.type === 'host') forwards.stopForHost(id)
    else if (item?.type === 'forward') forwards.stopForward(id)
    vault.remove(id)
    win?.webContents.send('vault:changed', null)
  })
  handle('vault:info', () => ({ encrypted: vault.encrypted, path: app.getPath('userData') }))
  handle('history:list', () => vault.listHistory())
  handle('history:add', (command: string, hostId: string, hostLabel: string) => {
    if (!vault.getSettings().saveHistory) return null
    return vault.addHistory(command, hostId, hostLabel)
  })
  handle('history:remove', (ids: string[]) => vault.removeHistory(ids))
  handle('history:clear', () => vault.clearHistory())
  handle('settings:get', () => vault.getSettings())
  handle('settings:set', (patch: Partial<Settings>) => {
    // Sync state belongs to the main process.
    const { sync: _ignored, ...safe } = patch
    const before = vault.getSettings().updates.check
    const historyBefore = vault.getSettings().syncHistory
    const saved = vault.setSettings(safe)
    if (saved.syncHistory && !historyBefore) {
      // Pull history entries skipped while it was off, and push local ones.
      vault.setSettings({ sync: { ...saved.sync, cursor: 0 } })
      void sync.syncNow().catch(() => {})
    }
    if (saved.updates.check !== before) updater.schedule()
    return saved
  })

  // cloud sync
  handle('sync:status', () => sync.status())
  handle('sync:register', (server: string, email: string, password: string) => sync.register(server, email, password))
  handle('sync:login', (server: string, email: string, password: string) => sync.login(server, email, password))
  handle('sync:logout', () => sync.logout())
  handle('sync:now', async () => {
    await sync.syncNow()
    return sync.status()
  })
  handle('sync:account', () => sync.account())
  handle('sync:revoke-device', (id: number) => sync.revokeDevice(id))
  handle('sync:delete-account', (password: string) => sync.deleteAccount(password))

  // updates
  handle('update:state', () => updater.state())
  handle('update:check', () => updater.check(true))
  handle('update:install', () => updater.install())
  handle('update:restart', () => {
    sessions.closeAll()
    forwards.stopAll()
    updater.restart()
  })

  // terminal sessions
  handle('ssh:connect', (opts: ConnectOptions) => {
    void sessions.openSsh(opts)
  })
  handle('local:open', (id: string, cols: number, rows: number) => sessions.openLocal(id, cols, rows))
  ipcMain.on('session:write', (_e, id: string, data: string) => sessions.write(id, data))
  ipcMain.on('session:resize', (_e, id: string, cols: number, rows: number) => sessions.resize(id, cols, rows))
  handle('session:close', (id: string) => sessions.close(id))
  handle('ssh:hostkey-answer', (promptId: string, accept: boolean) => answerHostKey(promptId, accept))

  // sftp
  handle('sftp:open', (opts: ConnectOptions) => sessions.openSftp(opts))
  handle('sftp:list', (id: string, dir: string) => sessions.sftpList(id, dir))
  handle('sftp:isdir', (id: string, path: string) => sessions.sftpStatDir(id, path))
  handle('sftp:mkdir', (id: string, path: string) => sessions.sftpMkdir(id, path))
  handle('sftp:rename', (id: string, from: string, to: string) => sessions.sftpRename(id, from, to))
  handle('sftp:delete', (id: string, path: string, isDir: boolean) => sessions.sftpDelete(id, path, isDir))
  handle('sftp:download', async (id: string, remotePath: string, name: string, size: number) => {
    const res = await dialog.showSaveDialog(win!, { defaultPath: join(app.getPath('downloads'), name) })
    if (res.canceled || !res.filePath) return null
    return sessions.sftpTransfer(id, 'download', res.filePath, remotePath, name, size)
  })
  handle('sftp:upload', async (id: string, remoteDir: string, paths?: string[]) => {
    let files = paths
    if (!files?.length) {
      const res = await dialog.showOpenDialog(win!, { properties: ['openFile', 'multiSelections'] })
      if (res.canceled) return []
      files = res.filePaths
    }
    return files
      .filter((p) => existsSync(p) && statSync(p).isFile())
      .map((p) => sessions.sftpTransfer(id, 'upload', p, posix.join(remoteDir, basename(p)), basename(p), statSync(p).size))
  })

  // keys
  handle('key:generate', (type: 'ed25519' | 'rsa' | 'ecdsa', comment: string, passphrase?: string) =>
    generateKey(type, comment, passphrase)
  )
  handle('key:inspect', (privateKey: string, passphrase?: string) => inspectKey(privateKey, passphrase))
  handle('key:import-file', async () => {
    const res = await dialog.showOpenDialog(win!, {
      title: 'Import private key',
      defaultPath: join(homedir(), '.ssh'),
      properties: ['openFile', 'showHiddenFiles']
    })
    if (res.canceled || !res.filePaths[0]) return null
    const p = res.filePaths[0]
    if (statSync(p).size > 64 * 1024) throw new Error('That file is too big to be an SSH key.')
    return { name: basename(p), content: readFileSync(p, 'utf8') }
  })

  // ~/.ssh/config import
  handle('import:ssh-config', () => {
    const existing = vault.all()
    const hosts = existing.filter((i): i is Host => i.type === 'host')
    const keys = existing.filter((i): i is SshKey => i.type === 'key')
    let added = 0
    for (const h of readSshConfig()) {
      if (hosts.some((x) => x.address === h.hostname && x.port === h.port && x.username === h.user)) continue
      let keyId: string | null = null
      if (h.identityFile && existsSync(h.identityFile)) {
        const content = readFileSync(h.identityFile, 'utf8')
        const same = keys.find((k) => k.privateKey.trim() === content.trim())
        if (same) keyId = same.id
        else {
          try {
            const info = inspectKey(content)
            const key = vault.upsert({ type: 'key', label: basename(h.identityFile), privateKey: content, ...info }) as SshKey
            keys.push(key)
            keyId = key.id
          } catch {
            /* encrypted key: user can add the passphrase later */
          }
        }
      }
      vault.upsert({
        type: 'host',
        label: h.alias,
        address: h.hostname,
        port: h.port,
        username: h.user || process.env.USER || 'root',
        auth: keyId ? 'key' : 'agent',
        keyId,
        tags: ['ssh-config'],
        groupId: null
      } as Host)
      added++
    }
    return added
  })

  // port forwarding
  handle('forward:start', (id: string) => forwards.startForward(id))
  handle('forward:stop', (id: string) => forwards.stopForward(id))
  handle('forward:states', () => forwards.listStates())

  // window controls
  ipcMain.on('win:minimize', () => win?.minimize())
  ipcMain.on('win:toggle-maximize', () => (win?.isMaximized() ? win.unmaximize() : win?.maximize()))
  ipcMain.on('win:close', () => win?.close())
  handle('win:is-maximized', () => win?.isMaximized() ?? false)
  handle('app:version', () => app.getVersion())
  handle('app:open-external', (url: string) => {
    if (/^https?:\/\//.test(url)) return shell.openExternal(url)
  })
}

const single = app.requestSingleInstanceLock()
if (!single) {
  app.quit()
} else {
  app.on('second-instance', () => {
    if (win) {
      if (win.isMinimized()) win.restore()
      win.focus()
    }
  })

  app.whenReady().then(async () => {
    while (true) {
      try {
        await vault.load()
        break
      } catch (err) {
        console.error('[vault] could not load', err)
        const { response } = await dialog.showMessageBox({
          type: 'error',
          title: 'KeyPort',
          message: 'Could not open the saved vault.',
          detail: 'Unlock your system keyring and retry. If the problem persists, keep a copy of your vault files for recovery.',
          buttons: ['Retry', 'Quit'],
          defaultId: 0,
          cancelId: 1
        })
        if (response !== 0) {
          app.exit()
          return
        }
      }
    }
    registerIpc()
    createWindow()
    sync.init((channel, payload) => {
      if (win && !win.isDestroyed()) win.webContents.send(channel, payload)
    })
    updater.init(
      (channel, payload) => {
        if (win && !win.isDestroyed()) win.webContents.send(channel, payload)
      },
      () => {
        if (!win) return
        if (win.isMinimized()) win.restore()
        win.show()
        win.focus()
        win.webContents.send('update:open', null)
      }
    )
  })

  app.on('window-all-closed', () => app.quit())
  let finishingQuit = false
  app.on('before-quit', (e) => {
    sessions.closeAll()
    forwards.stopAll()
    if (!finishingQuit && !vault.hasPendingWrites) return
    e.preventDefault()
    if (finishingQuit) return
    finishingQuit = true
    void (async () => {
      while (vault.hasPendingWrites) {
        try {
          await vault.flush()
        } catch (err) {
          console.error('[vault] save failed', err)
          const { response } = await dialog.showMessageBox({
            type: 'error',
            title: 'KeyPort',
            message: 'Could not save the vault.',
            buttons: ['Retry', 'Quit without saving'],
            defaultId: 0,
            cancelId: 1
          })
          if (response !== 0) {
            app.exit()
            return
          }
        }
      }
      finishingQuit = false
      app.quit()
    })()
  })
}
