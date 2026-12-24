<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { ArrowLeftRight, ArrowRight, Globe, LoaderCircle, Pencil, Plus, Trash2 } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import EmptyState from '@/components/EmptyState.vue'
import Toggle from '@/components/Toggle.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { api } from '@/lib/api'
import type { ForwardState, Host, PortForward } from '@shared/types'

const vault = useVault()
const ui = useUi()
const states = ref<Record<string, ForwardState>>({})

let off: (() => void) | undefined
onBeforeUnmount(() => off?.())
onMounted(async () => {
  for (const s of await api.forwards.states()) states.value[s.forwardId] = s
  off = api.on('forward:state', (s: ForwardState) => {
    states.value[s.forwardId] = s
    if (s.status === 'error') ui.toast('error', 'Tunnel failed', s.message)
  })
})

const st = (f: PortForward) => states.value[f.id]?.status ?? 'stopped'
const hostName = (f: PortForward) => {
  const h = vault.get<Host>(f.hostId)
  return h ? h.label || h.address : 'deleted host'
}

async function toggle(f: PortForward, on: boolean): Promise<void> {
  try {
    if (on) await api.forwards.start(f.id)
    else await api.forwards.stop(f.id)
  } catch (e) {
    ui.toast('error', 'Tunnel failed', (e as Error).message)
  }
}

async function remove(f: PortForward): Promise<void> {
  if (await ui.confirm(`Delete rule ${f.label}?`, 'The tunnel stops if it is running.')) {
    await api.forwards.stop(f.id)
    await vault.remove(f.id)
  }
}

const kindStyle = {
  local: { label: 'Local', cls: 'bg-sky-400/12 text-sky-300' },
  remote: { label: 'Remote', cls: 'bg-violet-400/12 text-violet-300' },
  dynamic: { label: 'SOCKS5', cls: 'bg-amber-400/12 text-amber-300' }
}
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="Port Forwarding" text="Secure tunnels through your SSH hosts">
      <button class="btn-primary" :disabled="!vault.hosts.length" :title="vault.hosts.length ? '' : 'Add a host first'" @click="ui.open({ kind: 'forward' })"><Plus class="size-4" /> New Rule</button>
    </PageHeader>
    <div class="flex flex-1 flex-col overflow-y-auto px-8 py-6">
      <EmptyState v-if="!vault.forwards.length" :icon="ArrowLeftRight" title="No tunnels yet" :text="vault.hosts.length ? 'Reach databases and admin panels that only listen on the server, or browse through a SOCKS proxy.' : 'Add a host first, then create a tunnel through it.'">
        <button class="btn-primary" :disabled="!vault.hosts.length" @click="ui.open({ kind: 'forward' })"><Plus class="size-4" /> New Rule</button>
      </EmptyState>
      <div v-else class="space-y-2.5">
        <div v-for="f in vault.forwards" :key="f.id" class="group flex items-center gap-4 rounded-xl border bg-ink-800 px-4 py-3.5 transition hover:bg-ink-750"
          :class="st(f) === 'running' ? 'border-emerald-500/30' : 'border-ink-700 hover:border-ink-500'">
          <span class="w-16 shrink-0 rounded-md px-2 py-1 text-center text-[11px] font-semibold" :class="kindStyle[f.kind].cls">{{ kindStyle[f.kind].label }}</span>
          <div class="min-w-0 flex-1">
            <p class="truncate font-semibold text-ink-100">{{ f.label }}</p>
            <p class="mt-0.5 flex items-center gap-1.5 truncate font-mono text-[11.5px] text-ink-400">
              <span>{{ f.bindAddress }}:{{ f.bindPort }}</span>
              <template v-if="f.kind !== 'dynamic'"><ArrowRight class="size-3 shrink-0" /><span>{{ f.destAddress }}:{{ f.destPort }}</span></template>
              <template v-else><Globe class="size-3 shrink-0" /><span>any</span></template>
              <span class="font-sans text-ink-500">via {{ hostName(f) }}</span>
            </p>
          </div>
          <span class="flex w-24 items-center justify-end gap-1.5 text-[11px] font-medium"
            :class="{ 'text-emerald-400': st(f) === 'running', 'text-rose-400': st(f) === 'error', 'text-ink-400': st(f) === 'stopped' || st(f) === 'starting' }">
            <LoaderCircle v-if="st(f) === 'starting'" class="size-3.5 animate-spin" />
            <span v-else class="size-1.5 rounded-full bg-current" :class="{ 'animate-pulse': st(f) === 'running' }" />
            {{ st(f) === 'running' ? 'Running' : st(f) === 'starting' ? 'Starting' : st(f) === 'error' ? 'Failed' : 'Stopped' }}
          </span>
          <div class="flex gap-0.5 opacity-0 transition group-hover:opacity-100">
            <button class="icon-btn size-7" @click="ui.open({ kind: 'forward', id: f.id })"><Pencil class="size-3.5" /></button>
            <button class="icon-btn size-7 hover:text-rose-300" @click="remove(f)"><Trash2 class="size-3.5" /></button>
          </div>
          <Toggle :model-value="st(f) === 'running' || st(f) === 'starting'" :disabled="st(f) === 'starting'" @update:model-value="(v) => toggle(f, v)" />
        </div>
      </div>
    </div>
  </div>
</template>
