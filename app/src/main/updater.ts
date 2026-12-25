import { app, net, Notification, shell } from 'electron'
import { spawn, spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { createWriteStream, existsSync } from 'node:fs'
import { chmod, mkdir, rename, rm } from 'node:fs/promises'
import { basename, dirname, join } from 'node:path'
import { vault } from './vault'
import { APP_REPO } from '@shared/meta'
import type { InstallKind, UpdateInfo } from '@shared/types'

const REPO_API = 'https://api.github.com/repos/' + APP_REPO.replace('https://github.com/', '') + '/releases/latest'
const FIRST_CHECK_MS = 8_000
const CHECK_EVERY_MS = 6 * 60 * 60 * 1000

type Emit = (channel: string, payload: unknown) => void
type OnOpen = () => void

let emit: Emit = () => {}
let onOpen: OnOpen = () => {}
let latest: UpdateInfo | null = null
let busy = false
/** Downloaded Windows installer to run when the app restarts. */
let pendingInstaller: string | null = null
let timer: NodeJS.Timeout | null = null
let firstTimer: NodeJS.Timeout | null = null

/** Version the app compares against. In dev it can be faked to test the flow. */
function currentVersion(): string {
  if (!app.isPackaged && process.env.KEYPORT_FAKE_VERSION) return process.env.KEYPORT_FAKE_VERSION
  return app.getVersion()
}

function parse(v: string): number[] {
  return v.replace(/^v/, '').split('-')[0].split('.').map((n) => Number(n) || 0)
}

export function isNewer(candidate: string, current: string): boolean {
  const a = parse(candidate)
  const b = parse(current)
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) > (b[i] ?? 0)
  }
  return false
}

/** How this copy of KeyPort was installed, so the update uses the same format. */
export function installKind(): InstallKind {
  if (!app.isPackaged) return 'dev'
  if (process.platform === 'win32') return process.env.PORTABLE_EXECUTABLE_FILE ? 'portable' : 'nsis'
  const appImage = process.env.APPIMAGE
  if (appImage && existsSync(appImage)) return 'appimage'
  if (process.execPath.startsWith('/opt/')) {
    if (existsSync('/var/lib/dpkg/info/keyport.list')) return 'deb'
    if (spawnSync('rpm', ['-q', 'keyport'], { stdio: 'ignore' }).status === 0) return 'rpm'
  }
  return 'tar'
}

const ASSET_PATTERN: Record<InstallKind, RegExp | null> = {
  appimage: /x86_64\.AppImage$/,
  deb: /_amd64\.deb$/,
  rpm: /\.x86_64\.rpm$/,
  tar: /\.tar\.gz$/,
  nsis: /^KeyPort-Setup-.*\.exe$/,
  portable: /-portable\.exe$/,
  dev: null
}

interface GhRelease {
  tag_name: string
  name: string | null
  body: string | null
  html_url: string
  published_at: string
  draft: boolean
  prerelease: boolean
  assets: { name: string; browser_download_url: string; size: number; digest?: string | null }[]
}

export async function check(manual = false): Promise<UpdateInfo | null> {
  const res = await net.fetch(REPO_API, {
    headers: { Accept: 'application/vnd.github+json', 'User-Agent': `KeyPort/${app.getVersion()}` }
  })
  if (res.status === 403 || res.status === 429) throw new Error('GitHub is rate limiting update checks. Try again later.')
  if (!res.ok) throw new Error(`Could not reach GitHub (HTTP ${res.status}).`)
  const rel = (await res.json()) as GhRelease
  if (rel.draft || rel.prerelease) return (latest = null)

  const version = rel.tag_name.replace(/^v/, '')
  if (!isNewer(version, currentVersion())) return (latest = null)

  const kind = installKind()
  const pattern = ASSET_PATTERN[kind]
  const asset = pattern ? rel.assets.find((a) => pattern.test(a.name)) : undefined
  latest = {
    version,
    current: currentVersion(),
    name: rel.name || `KeyPort ${version}`,
    notes: (rel.body ?? '').slice(0, 20_000),
    url: rel.html_url,
    publishedAt: rel.published_at,
    kind,
    asset: asset
      ? {
          name: asset.name,
          url: asset.browser_download_url,
          size: asset.size,
          sha256: asset.digest?.startsWith('sha256:') ? asset.digest.slice(7) : null
        }
      : null
  }

  const updates = vault.getSettings().updates
  if (!manual && updates.skipped === version) return latest
  emit('update:available', latest)
  if (!manual && updates.notified !== version) {
    vault.setSettings({ updates: { ...updates, notified: version } })
    notify(latest)
  }
  return latest
}

function notify(info: UpdateInfo): void {
  if (!Notification.isSupported()) return
  const n = new Notification({
    title: `KeyPort ${info.version} is available`,
    body: `You have ${info.current}. Click to see what's new and update.`,
    icon: join(__dirname, '../../resources/icon.png')
  })
  n.on('click', () => onOpen())
  n.show()
}

async function download(info: UpdateInfo, dest: string): Promise<void> {
  const asset = info.asset!
  const res = await net.fetch(asset.url, { headers: { 'User-Agent': `KeyPort/${app.getVersion()}` } })
  if (!res.ok || !res.body) throw new Error(`Download failed (HTTP ${res.status}).`)
  const total = Number(res.headers.get('content-length')) || asset.size
  const hash = createHash('sha256')
  const out = createWriteStream(dest, { mode: 0o644 })
  const reader = res.body.getReader()
  let received = 0
  let lastSent = 0
  try {
    for (;;) {
      const { done, value } = await reader.read()
      if (done) break
      hash.update(value)
      received += value.length
      if (!out.write(value)) await new Promise((r) => out.once('drain', r))
      const now = Date.now()
      if (now - lastSent > 120) {
        lastSent = now
        emit('update:progress', { phase: 'downloading', received, total })
      }
    }
  } finally {
    await new Promise<void>((resolve, reject) => out.end((err?: Error | null) => (err ? reject(err) : resolve())))
  }
  emit('update:progress', { phase: 'downloading', received, total })
  if (asset.sha256 && hash.digest('hex') !== asset.sha256) {
    await rm(dest, { force: true })
    throw new Error('The download did not match its published SHA256 checksum, so it was discarded.')
  }
}

function runElevated(cmd: string, args: string[]): Promise<void> {
  return new Promise((resolve, reject) => {
    const p = spawn('pkexec', [cmd, ...args], { stdio: ['ignore', 'ignore', 'pipe'] })
    let err = ''
    p.stderr.on('data', (d) => (err += d))
    p.on('error', () => reject(new Error('pkexec is not available, so the package could not be installed automatically.')))
    p.on('close', (code) => {
      if (code === 0) resolve()
      else if (code === 126 || code === 127) reject(new Error('Installation was cancelled.'))
      else reject(new Error(err.trim().split('\n').pop() || `Installer exited with code ${code}.`))
    })
  })
}

function which(cmd: string): boolean {
  return spawnSync('sh', ['-c', `command -v ${cmd}`], { stdio: 'ignore' }).status === 0
}

/**
 * Downloads the release in the same format this copy was installed with and puts it in place.
 * Returns true when the app should restart into the new version.
 */
export async function install(): Promise<boolean> {
  const info = latest
  if (!info) throw new Error('No update is available.')
  if (!info.asset || info.kind === 'tar' || info.kind === 'portable' || info.kind === 'dev') {
    await shell.openExternal(info.url)
    return false
  }
  if (busy) throw new Error('An update is already in progress.')
  busy = true
  try {
    if (info.kind === 'appimage') {
      const target = process.env.APPIMAGE!
      const tmp = join(dirname(target), `.${basename(target)}.update`)
      try {
        await download(info, tmp)
      } catch (err) {
        await rm(tmp, { force: true })
        if ((err as NodeJS.ErrnoException).code === 'EACCES') {
          throw new Error(`KeyPort cannot write to ${dirname(target)}. Download the new AppImage from the release page.`)
        }
        throw err
      }
      emit('update:progress', { phase: 'installing' })
      await chmod(tmp, 0o755)
      await rename(tmp, target)
      return true
    }

    const dir = join(app.getPath('temp'), 'keyport-update')
    await mkdir(dir, { recursive: true })
    const file = join(dir, info.asset.name)
    await download(info, file)

    if (info.kind === 'nsis') {
      // The installer runs on restart, after this instance has quit.
      pendingInstaller = file
      return true
    }

    emit('update:progress', { phase: 'installing' })
    try {
      if (info.kind === 'deb') {
        if (which('apt-get')) await runElevated('apt-get', ['install', '-y', '--allow-downgrades', file])
        else await runElevated('dpkg', ['-i', file])
      } else if (which('dnf')) await runElevated('dnf', ['install', '-y', file])
      else if (which('zypper')) await runElevated('zypper', ['--non-interactive', 'install', '--allow-unsigned-rpm', file])
      else await runElevated('rpm', ['-U', '--replacepkgs', file])
    } catch (err) {
      // Leave the verified package where the user can install it by hand.
      if ((err as Error).message !== 'Installation was cancelled.') shell.showItemInFolder(file)
      throw err
    }
    await rm(dir, { recursive: true, force: true })
    return true
  } finally {
    busy = false
  }
}

export function restart(): void {
  if (pendingInstaller) {
    // Silent per-user install, then the installer starts the new version.
    spawn(pendingInstaller, ['/S', '--updated', '--force-run'], { detached: true, stdio: 'ignore' }).unref()
    app.quit()
    return
  }
  const appImage = process.env.APPIMAGE
  if (appImage && existsSync(appImage)) {
    // app.relaunch() runs its helper from inside the old AppImage mount, which goes away on quit.
    // A detached shell drops the descriptors it inherited (so the old mount can unmount),
    // waits for this process to exit, then starts the new file.
    const env = { ...process.env }
    for (const k of ['APPIMAGE', 'APPDIR', 'ARGV0', 'OWD', 'CHROME_DESKTOP']) delete env[k]
    const args = process.argv.slice(1).filter((a) => a !== '--no-sandbox')
    const script = [
      'for f in /proc/$$/fd/*; do f=${f##*/}; [ "$f" -gt 2 ] 2>/dev/null && eval "exec $f>&-" 2>/dev/null; done',
      'pid=$1; shift',
      'i=0; while kill -0 "$pid" 2>/dev/null && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done',
      'exec "$@"'
    ].join('\n')
    spawn('bash', ['-c', script, 'keyport-restart', String(process.pid), appImage, ...args], {
      detached: true,
      stdio: 'ignore',
      env,
      cwd: dirname(appImage)
    }).unref()
  } else app.relaunch()
  app.quit()
}

export function state(): UpdateInfo | null {
  return latest
}

export function schedule(): void {
  if (timer) clearInterval(timer)
  if (firstTimer) clearTimeout(firstTimer)
  timer = firstTimer = null
  if (!vault.getSettings().updates.check) return
  // A dev build only checks when it pretends to be an older version.
  if (!app.isPackaged && !process.env.KEYPORT_FAKE_VERSION) return
  const run = () => void check().catch((err) => console.warn('[update]', (err as Error).message))
  firstTimer = setTimeout(run, FIRST_CHECK_MS)
  timer = setInterval(run, CHECK_EVERY_MS)
}

export function init(e: Emit, open: OnOpen): void {
  emit = e
  onOpen = open
  schedule()
}
