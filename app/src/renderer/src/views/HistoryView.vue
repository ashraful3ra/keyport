<script setup lang="ts">
import { computed, ref } from 'vue'
import { Copy, History, Play, Search, SquareCode, Trash2, EllipsisVertical, Server, TerminalSquare } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import EmptyState from '@/components/EmptyState.vue'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { useHistory } from '@/stores/history'
import { useTabs } from '@/stores/tabs'
import { useUi } from '@/stores/ui'
import { useVault } from '@/stores/vault'
import { useSettings } from '@/stores/settings'
import { api } from '@/lib/api'
import { timeAgo } from '@/lib/util'
import type { HistoryEntry, Snippet } from '@shared/types'

const history = useHistory()
const tabs = useTabs()
const ui = useUi()
const vault = useVault()
const settings = useSettings()
const q = ref('')
const hostFilter = ref<string>('all')

const hostOptions = computed(() => {
  const map = new Map<string, string>()
  for (const e of history.entries) map.set(e.hostId, e.hostId ? e.hostLabel : 'Local terminal')
  return [...map.entries()].map(([id, label]) => ({ id, label }))
})

const list = computed(() => {
  const needle = q.value.trim().toLowerCase()
  return history.entries.filter(
    (e) => (hostFilter.value === 'all' || e.hostId === hostFilter.value) && (!needle || e.command.toLowerCase().includes(needle))
  )
})

const terminals = computed(() => tabs.tabs.filter((t) => t.kind !== 'sftp' && t.status === 'connected'))

function runIn(e: HistoryEntry, tabId: string, enter: boolean): void {
  const tab = tabs.tabs.find((t) => t.id === tabId)
  if (!tab) return
  api.session.write(tab.sessionId, e.command + (enter ? '\r' : ''))
  tabs.activeId = tab.id
}

function runItems(e: HistoryEntry): (MenuItem | 'divider')[] {
  const items: (MenuItem | 'divider')[] = terminals.value.map((t) => ({ label: `Run in ${t.title}`, icon: Play, action: () => runIn(e, t.id, true) }))
  if (e.hostId && vault.get(e.hostId)) {
    items.push({ label: `Open ${e.hostLabel} and run`, icon: Server, action: () => openAndRun(e) })
  }
  if (!items.length) items.push({ label: 'Open a terminal first', disabled: true, action: () => {} })
  return items
}

async function openAndRun(e: HistoryEntry): Promise<void> {
  await tabs.openHost(e.hostId)
  const tab = tabs.active
  if (!tab) return
  // send once the session is connected
  const stop = setInterval(() => {
    if (tab.status === 'connected') {
      clearInterval(stop)
      setTimeout(() => api.session.write(tab.sessionId, e.command + '\r'), 400)
    } else if (tab.status === 'error' || !tabs.tabs.includes(tab)) clearInterval(stop)
  }, 200)
}

async function copy(e: HistoryEntry): Promise<void> {
  await navigator.clipboard.writeText(e.command)
  ui.toast('success', 'Command copied')
}

async function toSnippet(e: HistoryEntry): Promise<void> {
  const v = await ui.ask({ title: 'Save as snippet', confirmText: 'Save', fields: [{ key: 'label', label: 'Snippet name', value: e.command.split(/\s+/).slice(0, 3).join(' ') }] })
  if (!v?.label?.trim()) return
  await vault.save<Snippet>({ type: 'snippet', label: v.label.trim(), script: e.command })
  ui.toast('success', 'Snippet saved', v.label.trim())
}

function menu(e: HistoryEntry): (MenuItem | 'divider')[] {
  return [
    ...runItems(e),
    'divider',
    { label: 'Copy', icon: Copy, action: () => copy(e) },
    { label: 'Save as snippet', icon: SquareCode, action: () => toSnippet(e) },
    'divider',
    { label: 'Delete', icon: Trash2, danger: true, action: () => history.remove([e.id]) }
  ]
}

async function clearAll(): Promise<void> {
  const filtered = hostFilter.value !== 'all' || q.value.trim()
  const what = filtered ? `${list.value.length} matching command${list.value.length === 1 ? '' : 's'}` : 'all command history'
  if (await ui.confirm(`Delete ${what}?`, 'This cannot be undone.', 'Delete')) {
    if (filtered) await history.remove(list.value.map((e) => e.id))
    else await history.clear()
  }
}
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="History" text="Commands you ran in your terminals, newest first">
      <template v-if="history.entries.length">
        <div class="relative">
          <Search class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-ink-400" />
          <input v-model="q" class="input w-64 pl-9" placeholder="Search commands" spellcheck="false" />
        </div>
        <select v-model="hostFilter" class="input w-44">
          <option value="all">All hosts</option>
          <option v-for="h in hostOptions" :key="h.id" :value="h.id">{{ h.label }}</option>
        </select>
        <button class="btn-ghost text-rose-300 hover:bg-rose-500/10 hover:text-rose-200" @click="clearAll"><Trash2 class="size-4" /> Clear</button>
      </template>
    </PageHeader>

    <div class="flex flex-1 flex-col overflow-y-auto px-8 py-6">
      <EmptyState
        v-if="!history.entries.length"
        :icon="History"
        title="No commands yet"
        :text="settings.settings.saveHistory ? 'Commands you run in any terminal show up here, so you can find and run them again. Passwords are never saved.' : 'Command history is turned off. Turn it on in Settings.'"
      >
        <button v-if="!settings.settings.saveHistory" class="btn-secondary" @click="ui.section = 'settings'">Open Settings</button>
      </EmptyState>

      <div v-else-if="!list.length" class="py-16 text-center text-[13px] text-ink-400">No commands match.</div>

      <div v-else class="overflow-hidden rounded-xl border border-ink-700">
        <Menu v-for="e in list" :key="e.id" :items="menu(e)">
          <template #default="{ show }">
            <div class="group flex items-center gap-4 border-b border-ink-700/70 bg-ink-850 px-4 py-2.5 transition-colors last:border-b-0 hover:bg-ink-800" @contextmenu="show" @dblclick="copy(e)">
              <span class="font-mono text-[11px] text-brand-500/70 select-none">$</span>
              <code class="min-w-0 flex-1 truncate font-mono text-[12.5px] text-ink-100 select-text" :title="e.command">{{ e.command }}</code>
              <span class="flex w-40 shrink-0 items-center gap-1.5 truncate text-[11.5px] text-ink-400">
                <TerminalSquare v-if="!e.hostId" class="size-3.5 shrink-0" /><Server v-else class="size-3.5 shrink-0" />
                <span class="truncate">{{ e.hostId ? e.hostLabel : 'Local' }}</span>
              </span>
              <span class="w-10 shrink-0 text-right text-[11px] text-ink-500 tabular-nums" :title="`Run ${e.count} time${e.count === 1 ? '' : 's'}`">{{ e.count > 1 ? `×${e.count}` : '' }}</span>
              <span class="w-20 shrink-0 text-right text-[11px] text-ink-500">{{ timeAgo(e.updatedAt) }}</span>
              <div class="flex gap-0.5 opacity-0 transition group-hover:opacity-100">
                <Menu :items="runItems(e)">
                  <template #default="{ show: showRun }">
                    <button class="flex h-7 items-center gap-1 rounded-md bg-brand-500/15 px-2 text-[11px] font-semibold text-brand-300 hover:bg-brand-500/25" @click.stop="showRun"><Play class="size-3" fill="currentColor" /> Run</button>
                  </template>
                </Menu>
                <button class="icon-btn size-7" title="Copy" @click.stop="copy(e)"><Copy class="size-3.5" /></button>
                <button class="icon-btn size-7" @click.stop="show"><EllipsisVertical class="size-4" /></button>
              </div>
            </div>
          </template>
        </Menu>
      </div>
    </div>
  </div>
</template>
