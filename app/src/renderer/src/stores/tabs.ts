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
}

export const useTabs = defineStore('tabs', () => {
  const tabs = ref<Tab[]>([])
  const activeId = ref<string>('vault')
  const active = computed(() => tabs.value.find((t) => t.id === activeId.value) ?? null)
  let listening = false
  const commandsOnConnect = new Map<string, string>()

  function listen(): void {
    if (listening) return
    listening = true
    api.on('session:status', (e: SessionStatusEvent) => {
      const tab = tabs.value.find((t) => t.sessionId === e.sessionId)
      if (!tab) return
      tab.status = e.status
      tab.message = e.message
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

  function reconnect(id: string): void {
    const tab = tabs.value.find((t) => t.id === id)
    if (!tab) return
    commandsOnConnect.delete(tab.sessionId)
    void api.session.close(tab.sessionId)
    tab.sessionId = uid()
    tab.status = 'connecting'
    tab.message = undefined
  }

  async function close(id: string, force = false): Promise<void> {
    const tab = tabs.value.find((t) => t.id === id)
    if (!tab) return
    if (!force && tab.status === 'connected' && tab.kind !== 'sftp' && useSettings().settings.confirmCloseTab) {
      const ok = await useUi().confirm('Close this session?', `The connection to ${tab.title} will be closed.`, 'Close')
      if (!ok) return
    }
    commandsOnConnect.delete(tab.sessionId)
    void api.session.close(tab.sessionId)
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

  return { tabs, activeId, active, openHost, quickConnect, openLocal, reconnect, close, cycle }
})
