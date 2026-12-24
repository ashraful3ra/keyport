<script setup lang="ts">
import { computed } from 'vue'
import { Pencil, Play, Plus, SquareCode, Trash2, EllipsisVertical } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import EmptyState from '@/components/EmptyState.vue'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { useTabs } from '@/stores/tabs'
import { api } from '@/lib/api'
import type { Snippet } from '@shared/types'

const vault = useVault()
const ui = useUi()
const tabs = useTabs()
const terminals = computed(() => tabs.tabs.filter((t) => t.kind !== 'sftp' && t.status === 'connected'))

function runIn(s: Snippet, tabId: string): void {
  const tab = tabs.tabs.find((t) => t.id === tabId)
  if (!tab) return
  api.session.write(tab.sessionId, s.script.replace(/\r?\n/g, '\r') + '\r')
  tabs.activeId = tab.id
}

function runMenu(s: Snippet): (MenuItem | 'divider')[] {
  if (!terminals.value.length) return [{ label: 'Open a terminal first', disabled: true, action: () => {} }]
  return terminals.value.map((t) => ({ label: `Run in ${t.title}`, icon: Play, action: () => runIn(s, t.id) }))
}

function menu(s: Snippet): (MenuItem | 'divider')[] {
  return [
    ...runMenu(s),
    'divider',
    { label: 'Edit', icon: Pencil, action: () => ui.open({ kind: 'snippet', id: s.id }) },
    {
      label: 'Delete',
      icon: Trash2,
      danger: true,
      action: async () => {
        if (await ui.confirm(`Delete snippet ${s.label}?`, 'This cannot be undone.')) await vault.remove(s.id)
      }
    }
  ]
}
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="Snippets" text="Save commands once, run them in any session">
      <button class="btn-primary" @click="ui.open({ kind: 'snippet' })"><Plus class="size-4" /> New Snippet</button>
    </PageHeader>
    <div class="flex flex-1 flex-col overflow-y-auto px-8 py-6">
      <EmptyState v-if="!vault.snippets.length" :icon="SquareCode" title="No snippets yet" text="Snippets are reusable commands, like a deploy script or a log tail. Run them from any open terminal.">
        <button class="btn-primary" @click="ui.open({ kind: 'snippet' })"><Plus class="size-4" /> New Snippet</button>
      </EmptyState>
      <div v-else class="grid grid-cols-[repeat(auto-fill,minmax(300px,1fr))] gap-3">
        <Menu v-for="s in vault.snippets" :key="s.id" :items="menu(s)">
          <template #default="{ show }">
            <div class="group flex cursor-pointer flex-col rounded-xl border border-ink-700 bg-ink-800 transition hover:-translate-y-px hover:border-ink-500 hover:shadow-lg hover:shadow-black/20" @click="ui.open({ kind: 'snippet', id: s.id })" @contextmenu="show">
              <div class="flex items-center gap-3 px-4 pt-3.5 pb-2.5">
                <SquareCode class="size-4 text-violet-300" />
                <p class="flex-1 truncate font-semibold text-ink-100">{{ s.label }}</p>
                <Menu :items="runMenu(s)">
                  <template #default="{ show: showRun }">
                    <button class="flex h-7 items-center gap-1 rounded-md bg-brand-500/15 px-2 text-[11px] font-semibold text-brand-300 opacity-0 transition group-hover:opacity-100 hover:bg-brand-500/25" @click.stop="showRun">
                      <Play class="size-3" fill="currentColor" /> Run
                    </button>
                  </template>
                </Menu>
                <button class="icon-btn size-7 opacity-0 group-hover:opacity-100" @click.stop="show"><EllipsisVertical class="size-4" /></button>
              </div>
              <pre class="mx-3 mb-3 max-h-24 overflow-hidden rounded-lg bg-ink-900 px-3 py-2.5 font-mono text-[11.5px] leading-relaxed text-ink-200">{{ s.script }}</pre>
            </div>
          </template>
        </Menu>
      </div>
    </div>
  </div>
</template>
