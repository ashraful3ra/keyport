<script setup lang="ts">
import { computed, onBeforeUnmount, ref } from 'vue'
import { ArrowLeftRight, Cloud, CloudAlert, CloudCheck, RefreshCw, History, Info, KeyRound, Lock, LockOpen, Server, Settings, ShieldCheck, SquareCode } from 'lucide-vue-next'
import { useUi, type Section } from '@/stores/ui'
import { useVault } from '@/stores/vault'
import { useHistory } from '@/stores/history'
import { useSync } from '@/stores/sync'
import { timeAgo } from '@/lib/util'
import { APP_AUTHOR, APP_CREDIT } from '@shared/meta'

const ui = useUi()
const vault = useVault()
const history = useHistory()
const sync = useSync()
// Re-render the "synced 3m ago" label every 30 seconds.
const tick = ref(Date.now())
const timer = setInterval(() => (tick.value = Date.now()), 30_000)
onBeforeUnmount(() => clearInterval(timer))
const syncedAgo = computed(() => (tick.value, sync.status.lastSyncedAt ? timeAgo(sync.status.lastSyncedAt) : 'just now'))

const main = computed(() => [
  { id: 'hosts' as Section, label: 'Hosts', icon: Server, count: vault.hosts.length },
  { id: 'keychain' as Section, label: 'Keychain', icon: KeyRound, count: vault.keys.length },
  { id: 'forwards' as Section, label: 'Port Forwarding', icon: ArrowLeftRight, count: vault.forwards.length },
  { id: 'snippets' as Section, label: 'Snippets', icon: SquareCode, count: vault.snippets.length },
  { id: 'history' as Section, label: 'History', icon: History, count: history.entries.length },
  { id: 'knownhosts' as Section, label: 'Known Hosts', icon: ShieldCheck, count: vault.knownHosts.length }
])
const bottom = [
  { id: 'settings' as Section, label: 'Settings', icon: Settings },
  { id: 'about' as Section, label: 'About', icon: Info }
]

function go(id: Section): void {
  ui.section = id
  ui.groupFilter = null
}
</script>

<template>
  <aside class="flex w-60 shrink-0 flex-col border-r border-ink-700/80 bg-ink-900">
    <div class="px-3 pt-4 pb-2">
      <p class="section-title px-2.5 pb-2">Vault</p>
      <nav class="space-y-0.5">
        <button
          v-for="item in main"
          :key="item.id"
          class="group flex w-full items-center gap-3 rounded-lg px-2.5 py-2 text-[13px] font-medium transition-colors"
          :class="ui.section === item.id ? 'bg-brand-500/12 text-brand-300' : 'text-ink-200 hover:bg-ink-800 hover:text-ink-100'"
          @click="go(item.id)"
        >
          <component :is="item.icon" class="size-[18px]" :class="ui.section === item.id ? 'text-brand-400' : 'text-ink-400 group-hover:text-ink-200'" />
          <span class="flex-1 text-left">{{ item.label }}</span>
          <span v-if="item.count" class="text-[11px] tabular-nums" :class="ui.section === item.id ? 'text-brand-400/80' : 'text-ink-500'">{{ item.count }}</span>
        </button>
      </nav>
    </div>

    <div class="mt-auto space-y-3 p-3">
      <button
        class="w-full rounded-xl border p-3.5 text-left transition-colors"
        :class="sync.status.signedIn ? 'border-ink-700 bg-ink-850 hover:border-ink-600' : 'border-dashed border-ink-600 bg-ink-850 hover:border-brand-500/50'"
        @click="go('settings')"
      >
        <div class="flex items-center gap-2">
          <CloudAlert v-if="sync.status.state === 'error'" class="size-4 text-amber-400" />
          <RefreshCw v-else-if="sync.status.state === 'syncing'" class="size-4 animate-spin text-brand-400" />
          <CloudCheck v-else-if="sync.status.signedIn" class="size-4 text-emerald-400" />
          <Cloud v-else class="size-4 text-brand-400" />
          <span class="text-[12px] font-semibold text-ink-100">Cloud Sync</span>
          <span v-if="!sync.status.signedIn" class="ml-auto rounded-full bg-brand-500/15 px-2 py-px text-[10px] font-semibold text-brand-300">SET UP</span>
        </div>
        <p class="mt-1.5 truncate text-[11px] leading-relaxed" :class="sync.status.state === 'error' ? 'text-amber-300/90' : 'text-ink-400'" :title="sync.status.error ?? ''">
          <template v-if="!sync.status.signedIn">End-to-end encrypted sync across your devices.</template>
          <template v-else-if="sync.status.state === 'syncing'">Syncing…</template>
          <template v-else-if="sync.status.state === 'error'">{{ sync.status.error }}</template>
          <template v-else>Synced {{ syncedAgo }}</template>
        </p>
      </button>

      <nav class="space-y-0.5">
        <button
          v-for="item in bottom"
          :key="item.id"
          class="flex w-full items-center gap-3 rounded-lg px-2.5 py-2 text-[13px] font-medium transition-colors"
          :class="ui.section === item.id ? 'bg-brand-500/12 text-brand-300' : 'text-ink-300 hover:bg-ink-800 hover:text-ink-100'"
          @click="go(item.id)"
        >
          <component :is="item.icon" class="size-[18px]" :class="ui.section === item.id ? 'text-brand-400' : 'text-ink-400'" />
          {{ item.label }}
        </button>
      </nav>

      <div class="flex items-center justify-between gap-2 border-t border-ink-700/80 px-2.5 pt-3 text-[11px] whitespace-nowrap text-ink-500">
        <span class="flex items-center gap-1.5" :title="vault.encrypted ? 'Vault encrypted with the system keyring' : 'No system keyring found: vault is stored as a private file'">
          <Lock v-if="vault.encrypted" class="size-3 text-emerald-400/80" />
          <LockOpen v-else class="size-3 text-amber-400/80" />
          {{ vault.encrypted ? 'Encrypted' : 'Not encrypted' }}
        </span>
        <button class="truncate hover:text-ink-200" :title="APP_CREDIT" @click="go('about')">by {{ APP_AUTHOR }}</button>
      </div>
    </div>
  </aside>
</template>
