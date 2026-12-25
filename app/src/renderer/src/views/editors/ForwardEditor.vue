<script setup lang="ts">
import AppSelect from '@/components/AppSelect.vue'
import { computed, reactive, ref } from 'vue'
import { Trash2 } from 'lucide-vue-next'
import Drawer from '@/components/Drawer.vue'
import Segmented from '@/components/Segmented.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { api } from '@/lib/api'
import type { ForwardKind, PortForward } from '@shared/types'

const props = defineProps<{ id?: string }>()
const emit = defineEmits<{ close: [] }>()
const vault = useVault()
const ui = useUi()
const existing = props.id ? vault.get<PortForward>(props.id) : undefined
const form = reactive({
  label: existing?.label ?? '',
  kind: (existing?.kind ?? 'local') as ForwardKind,
  hostId: existing?.hostId ?? vault.hosts[0]?.id ?? '',
  bindAddress: existing?.bindAddress ?? '127.0.0.1',
  bindPort: existing?.bindPort ?? 8080,
  destAddress: existing?.destAddress ?? '127.0.0.1',
  destPort: existing?.destPort ?? 80
})
const error = ref('')

const help = computed(
  () =>
    ({
      local: 'Opens a port on this computer. Traffic goes through the SSH host to the destination. Example: reach a database that only listens inside the server.',
      remote: 'Opens a port on the SSH server. Traffic comes back through the tunnel to a destination reachable from this computer.',
      dynamic: 'Starts a SOCKS5 proxy on this computer. Point your browser at it to browse through the SSH host.'
    })[form.kind]
)

const bindLabel = computed(() => (form.kind === 'remote' ? 'Server bind address' : 'Local bind address'))
const destLabel = computed(() => (form.kind === 'remote' ? 'Local destination' : 'Destination (from the server)'))

async function save(): Promise<void> {
  error.value = ''
  if (!form.hostId) return void (error.value = 'Choose an SSH host')
  if (!form.bindPort || form.bindPort < 1 || form.bindPort > 65535) return void (error.value = 'Bind port must be 1-65535')
  if (form.kind !== 'dynamic' && (!form.destAddress || !form.destPort)) return void (error.value = 'Destination is required')
  const host = vault.get(form.hostId)
  const label = form.label.trim() || (form.kind === 'dynamic' ? `SOCKS :${form.bindPort}` : `${form.bindPort} → ${form.destAddress}:${form.destPort}`)
  const wasRunning = existing && (await api.forwards.states()).some((s) => s.forwardId === existing.id && s.status === 'running')
  const saved = await vault.save<PortForward>({
    ...(existing ?? {}),
    type: 'forward',
    label,
    kind: form.kind,
    hostId: form.hostId,
    bindAddress: form.bindAddress.trim() || '127.0.0.1',
    bindPort: Number(form.bindPort),
    destAddress: form.kind === 'dynamic' ? undefined : form.destAddress.trim(),
    destPort: form.kind === 'dynamic' ? undefined : Number(form.destPort)
  })
  if (wasRunning) {
    await api.forwards.stop(saved.id)
    await api.forwards.start(saved.id)
  }
  ui.toast('success', 'Rule saved', host ? `via ${(host as { label?: string }).label}` : undefined)
  emit('close')
}

async function remove(): Promise<void> {
  if (existing && (await ui.confirm(`Delete rule ${existing.label}?`, 'The tunnel stops if it is running.'))) {
    await api.forwards.stop(existing.id)
    await vault.remove(existing.id)
    emit('close')
  }
}
</script>

<template>
  <Drawer :title="existing ? 'Edit rule' : 'New port forwarding rule'" subtitle="Tunnel ports through SSH" @close="emit('close')">
    <div>
      <label class="label">Type</label>
      <Segmented v-model="form.kind" :options="[{ value: 'local', label: 'Local' }, { value: 'remote', label: 'Remote' }, { value: 'dynamic', label: 'Dynamic' }]" />
      <p class="mt-2 rounded-lg bg-ink-800 p-3 text-xs leading-relaxed text-ink-300">{{ help }}</p>
    </div>
    <div>
      <label class="label">Label</label>
      <input v-model="form.label" class="input" placeholder="Postgres on prod" />
    </div>
    <div>
      <label class="label">SSH host</label>
      <AppSelect v-model="form.hostId" placeholder="Choose a host…" :options="vault.hosts.map((h) => ({ value: h.id, label: h.label || h.address, hint: h.label ? h.address : undefined }))" />
    </div>
    <div class="grid grid-cols-[1fr_110px] gap-3">
      <div>
        <label class="label">{{ bindLabel }}</label>
        <input v-model="form.bindAddress" class="input" placeholder="127.0.0.1" />
      </div>
      <div>
        <label class="label">Port</label>
        <input v-model.number="form.bindPort" class="input" type="number" />
      </div>
    </div>
    <div v-if="form.kind !== 'dynamic'" class="grid grid-cols-[1fr_110px] gap-3">
      <div>
        <label class="label">{{ destLabel }}</label>
        <input v-model="form.destAddress" class="input" placeholder="127.0.0.1" />
      </div>
      <div>
        <label class="label">Port</label>
        <input v-model.number="form.destPort" class="input" type="number" />
      </div>
    </div>
    <p v-if="error" class="text-xs text-rose-400">{{ error }}</p>
    <template #footer>
      <button v-if="existing" class="icon-btn text-rose-400 hover:bg-rose-500/15" @click="remove"><Trash2 class="size-4" /></button>
      <div class="flex-1" />
      <button class="btn-ghost" @click="emit('close')">Cancel</button>
      <button class="btn-primary" @click="save">Save rule</button>
    </template>
  </Drawer>
</template>
