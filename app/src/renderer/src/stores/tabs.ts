import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { api } from '@/lib/api'
import { colorFor, uid } from '@/lib/util'
import { useVault } from './vault'
import { useUi } from './ui'
import { useSettings } from './settings'
import type { Host, SessionKind, SessionStatus, SessionStatusEvent } from '@shared/types'

export interface Tab {
  id: string
  kind: SessionKind
  /** Changes on reconnect so the terminal starts a fresh session. */
  sessionId: string
  title: string
  subtitle: string
  color: string
  hostId: string
  status: SessionStatus
  message?: string
  password?: string
  adhoc?: { address: string; port: number; username: string }
  /** Set while an automatic reconnect is waiting. */
  retry?: { attempt: number; max: number; at: number; delay: number }
  /** Extra terminals shown beside this one (split view). */
  panes?: Tab[]
  splitDir?: 'row' | 'col'
  /** The pane that has focus, and the one filling the tab (maximized), if any. */
  focusId?: string
  zoomId?: string
}

/** Seconds to wait before each automatic reconnect. */
const RETRY_DELAYS = [2, 3, 5, 8, 13, 20]
export const MAX_PANES = 4
const RETRYABLE = /refused|timed out|timeout|unreachable|closed by the server|ECONNRESET|EPIPE|socket hang up|network/i

export const useTabs = defineStore('tabs', () => {
  const tabs = ref<Tab[]>([])
  const activeId = ref<string>('vault')
  const active = computed(() => tabs.value.find((t) => t.id === activeId.value) ?? null)
  let listening = false
  const commandsOnConnect = new Map<string, string>()
  const retryTimers = new Map<string, ReturnType<typeof setTimeout>>()
  /** Tabs that have connected at least once since the user last asked to connect. */
  const everConnected = new Set<string>()

  /** Every terminal: the tabs and the panes split off them. */
  function allTerms(): Tab[] {
    return tabs.value.flatMap((t) => [t, ...(t.panes ?? [])])
  }
  function find(id: string): Tab | undefined {
    return allTerms().find((t) => t.id === id)
  }

  function cancelRetry(tab: Tab): void {
    const timer = retryTimers.get(tab.id)
    if (timer) clearTimeout(timer)
    retryTimers.delete(tab.id)
    tab.retry = undefined
  }

  function scheduleRetry(tab: Tab): void {
    if (tab.kind !== 'ssh' || !useSettings().settings.autoReconnect || retryTimers.has(tab.id)) return
    const attempt = (tab.retry?.attempt ?? 0) + 1
    if (attempt > RETRY_DELAYS.length) {
      tab.retry = undefined
      return
    }
    const delay = RETRY_DELAYS[attempt - 1] * 1000
    tab.retry = { attempt, max: RETRY_DELAYS.length, at: Date.now() + delay, delay }
    retryTimers.set(
      tab.id,
      setTimeout(() => {
        retryTimers.delete(tab.id)
        if (find(tab.id)) restart(tab)
      }, delay)
    )
  }

  function listen(): void {
    if (listening) return
    listening = true
    api.on('session:status', (e: SessionStatusEvent) => {
      const tab = allTerms().find((t) => t.sessionId === e.sessionId)
      if (!tab) return
      // A dropped connection reports an error and then "closed": keep the error
      // on screen while a reconnect is pending.
      if (e.status === 'closed' && (tab.status === 'error' || retryTimers.has(tab.id))) return
      tab.status = e.status
      tab.message = e.message
      if (e.status === 'connected') {
        everConnected.add(tab.id)
        cancelRetry(tab)
      }
      // Retry a connection that dropped, or one that failed for a reason that
      // may pass (refused, timed out, unreachable). A wrong password, key or
      // address waits for the user instead of hammering the server.
      if (e.status === 'error' && (everConnected.has(tab.id) || RETRYABLE.test(e.message ?? ''))) scheduleRetry(tab)
      if (e.status === 'connecting') return
      const command = commandsOnConnect.get(e.sessionId)
      commandsOnConnect.delete(e.sessionId)
      if (e.status === 'connected' && command !== undefined) {
        api.session.write(e.sessionId, command + '\r')
      }
    })
  }

  /** Asks for whatever is missing before connecting (username, password). */
  async function prepare(host: Host | undefined, adhoc?: Tab['adhoc']): Promise<{ password?: string; adhoc?: Tab['adhoc'] } | null> {
    const ui = useUi()
    if (adhoc) {
      const fields = []
      if (!adhoc.username) fields.push({ key: 'username', label: 'Username', placeholder: 'root' })
      fields.push({ key: 'password', label: 'Password', type: 'password' as const, placeholder: 'Leave empty to use ssh-agent' })
      const v = await ui.ask({
        title: `Connect to ${adhoc.address}`,
        message: `Port ${adhoc.port}`,
        confirmText: 'Connect',
        fields
      })
      if (!v) return null
      return {
        adhoc: { ...adhoc, username: adhoc.username || v.username || 'root' },
        password: v.password || undefined
      }
    }
    if (host && host.auth === 'password' && !host.password) {
      const v = await ui.ask({
        title: `Password for ${host.username}@${host.address}`,
        confirmText: 'Connect',
        fields: [{ key: 'password', label: 'Password', type: 'password' }]
      })
      if (!v) return null
      return { password: v.password }
    }
    return {}
  }

  async function openHost(hostId: string, kind: 'ssh' | 'sftp' = 'ssh', commandOnConnect?: string): Promise<void> {
    listen()
    const host = useVault().get<Host>(hostId)
    if (!host) return
    const extra = await prepare(host)
    if (!extra) return
    const tab: Tab = {
      id: uid(),
      kind,
      sessionId: uid(),
      title: host.label || host.address,
      subtitle: `${host.username}@${host.address}`,
      color: colorFor(host.id, host.color),
      hostId: host.id,
      status: 'connecting',
      password: extra.password
    }
    if (kind === 'ssh' && commandOnConnect !== undefined) {
      commandsOnConnect.set(tab.sessionId, commandOnConnect)
    }
    tabs.value.push(tab)
    activeId.value = tab.id
  }

  async function quickConnect(target: { address: string; port: number; username: string }): Promise<void> {
    listen()
    const extra = await prepare(undefined, target)
    if (!extra?.adhoc) return
    const a = extra.adhoc
    const tab: Tab = {
      id: uid(),
      kind: 'ssh',
      sessionId: uid(),
      title: a.address,
      subtitle: `${a.username}@${a.address}`,
      color: colorFor(a.address),
      hostId: '',
      status: 'connecting',
      password: extra.password,
      adhoc: a
    }
    tabs.value.push(tab)
    activeId.value = tab.id
  }

  function openLocal(): void {
    listen()
    const tab: Tab = {
      id: uid(),
      kind: 'local',
      sessionId: uid(),
      title: 'Local',
      subtitle: 'Local terminal',
      color: '#8a95ab',
      hostId: '',
      status: 'connecting'
    }
    tabs.value.push(tab)
    activeId.value = tab.id
  }

  function restart(tab: Tab): void {
    commandsOnConnect.delete(tab.sessionId)
    void api.session.close(tab.sessionId)
    tab.sessionId = uid()
    tab.status = 'connecting'
    tab.message = undefined
  }

  /** Reconnect asked for by the user: starts over, with a fresh set of retries. */
  function reconnect(id: string): void {
    const tab = find(id)
    if (!tab) return
    cancelRetry(tab)
    restart(tab)
  }

  /** Stops automatic reconnects for this terminal. */
  function stopRetry(id: string): void {
    const tab = find(id)
    if (tab) cancelRetry(tab)
  }

  /** Opens another terminal to the same place beside this one. */
  function split(id: string, dir: 'row' | 'col'): void {
    const tab = tabs.value.find((t) => t.id === id || t.panes?.some((p) => p.id === id))
    if (!tab || tab.kind === 'sftp') return
    const panes = tab.panes ?? []
    if (panes.length + 1 >= MAX_PANES) {
      useUi().toast('info', `Up to ${MAX_PANES} panes in one tab`)
      return
    }
    if (!panes.length) tab.splitDir = dir
    const paneId = uid()
    tab.focusId = paneId
    tab.zoomId = undefined
    tab.panes = [
      ...panes,
      {
        id: paneId,
        kind: tab.kind,
        sessionId: uid(),
        title: tab.title,
        subtitle: tab.subtitle,
        color: tab.color,
        hostId: tab.hostId,
        status: 'connecting',
        password: tab.password,
        adhoc: tab.adhoc
      }
    ]
  }

  function closePane(tabId: string, paneId: string): void {
    const tab = tabs.value.find((t) => t.id === tabId)
    const pane = tab?.panes?.find((p) => p.id === paneId)
    if (!tab || !pane) return
    cancelRetry(pane)
    everConnected.delete(pane.id)
    void api.session.close(pane.sessionId)
    tab.panes = tab.panes!.filter((p) => p.id !== paneId)
    if (tab.zoomId === paneId || !tab.panes.length) tab.zoomId = undefined
    if (tab.focusId === paneId) tab.focusId = tab.id
  }

  /** Lets one pane fill the tab, or puts the split back. */
  function toggleZoom(tabId: string, paneId: string): void {
    const tab = tabs.value.find((t) => t.id === tabId)
    if (!tab?.panes?.length) return
    tab.zoomId = tab.zoomId === paneId ? undefined : paneId
    tab.focusId = paneId
  }

  async function close(id: string, force = false): Promise<void> {
    const tab = tabs.value.find((t) => t.id === id)
    if (!tab) return
    if (!force && tab.status === 'connected' && tab.kind !== 'sftp' && useSettings().settings.confirmCloseTab) {
      const ok = await useUi().confirm('Close this session?', `The connection to ${tab.title} will be closed.`, 'Close')
      if (!ok) return
    }
    for (const t of [tab, ...(tab.panes ?? [])]) {
      cancelRetry(t)
      everConnected.delete(t.id)
      commandsOnConnect.delete(t.sessionId)
      void api.session.close(t.sessionId)
    }
    const idx = tabs.value.indexOf(tab)
    tabs.value.splice(idx, 1)
    if (activeId.value === id) {
      activeId.value = tabs.value[Math.min(idx, tabs.value.length - 1)]?.id ?? 'vault'
    }
  }

  function cycle(dir: 1 | -1): void {
    const ids = ['vault', ...tabs.value.map((t) => t.id)]
    const i = ids.indexOf(activeId.value)
    activeId.value = ids[(i + dir + ids.length) % ids.length]
  }

  return { tabs, activeId, active, openHost, quickConnect, openLocal, reconnect, stopRetry, split, closePane, toggleZoom, close, cycle }
})
