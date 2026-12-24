<script setup lang="ts">
import { computed, ref } from 'vue'
import { Search, ShieldCheck, Trash2 } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import EmptyState from '@/components/EmptyState.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { formatDate } from '@/lib/util'
import type { KnownHost } from '@shared/types'

const vault = useVault()
const ui = useUi()
const q = ref('')
const list = computed(() =>
  vault.knownHosts.filter((k) => !q.value || `${k.host}:${k.port}`.includes(q.value.trim())).sort((a, b) => a.host.localeCompare(b.host))
)

async function remove(k: KnownHost): Promise<void> {
  if (await ui.confirm(`Forget ${k.host}:${k.port}?`, 'You will be asked to verify its key again on the next connection.', 'Forget')) {
    await vault.remove(k.id)
  }
}
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="Known Hosts" text="Servers whose host keys you trusted. KeyPort warns you if a key changes.">
      <div v-if="vault.knownHosts.length" class="relative">
        <Search class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-ink-400" />
        <input v-model="q" class="input w-64 pl-9" placeholder="Filter" />
      </div>
    </PageHeader>
    <div class="flex flex-1 flex-col overflow-y-auto px-8 py-6">
      <EmptyState v-if="!vault.knownHosts.length" :icon="ShieldCheck" title="No trusted hosts yet" text="The first time you connect to a server, KeyPort shows its fingerprint and saves it here once you trust it." />
      <div v-else class="overflow-hidden rounded-xl border border-ink-700">
        <table class="w-full text-left text-[13px]">
          <thead class="bg-ink-800 text-[11px] tracking-wider text-ink-400 uppercase">
            <tr>
              <th class="px-4 py-2.5 font-semibold">Host</th>
              <th class="px-4 py-2.5 font-semibold">Key type</th>
              <th class="px-4 py-2.5 font-semibold">Fingerprint</th>
              <th class="px-4 py-2.5 font-semibold">Trusted</th>
              <th class="w-12" />
            </tr>
          </thead>
          <tbody class="divide-y divide-ink-700/70">
            <tr v-for="k in list" :key="k.id" class="group bg-ink-850 transition-colors hover:bg-ink-800">
              <td class="px-4 py-3 font-medium text-ink-100">{{ k.host }}<span class="text-ink-400">:{{ k.port }}</span></td>
              <td class="px-4 py-3"><span class="chip font-mono">{{ k.keyType }}</span></td>
              <td class="max-w-0 px-4 py-3"><p class="truncate font-mono text-[11.5px] text-ink-300 select-text" :title="k.fingerprint">{{ k.fingerprint }}</p></td>
              <td class="px-4 py-3 text-xs whitespace-nowrap text-ink-400">{{ formatDate(k.updatedAt) }}</td>
              <td class="px-2"><button class="icon-btn size-7 opacity-0 group-hover:opacity-100 hover:text-rose-300" title="Forget" @click="remove(k)"><Trash2 class="size-3.5" /></button></td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>
