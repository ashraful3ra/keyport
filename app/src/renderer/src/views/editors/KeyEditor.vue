<script setup lang="ts">
import { computed, ref } from 'vue'
import { Copy, FileUp, Sparkles, Trash2, Eye, EyeOff } from 'lucide-vue-next'
import Drawer from '@/components/Drawer.vue'
import Segmented from '@/components/Segmented.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { api } from '@/lib/api'
import type { Host, SshKey } from '@shared/types'

const props = defineProps<{ id?: string }>()
const emit = defineEmits<{ close: []; saved: [id: string] }>()
const vault = useVault()
const ui = useUi()
const existing = props.id ? vault.get<SshKey>(props.id) : undefined

type Mode = 'generate' | 'import'
const mode = ref<Mode>('generate')
const label = ref(existing?.label ?? '')
const privateKey = ref(existing?.privateKey ?? '')
const publicKey = ref(existing?.publicKey ?? '')
const keyType = ref(existing?.keyType ?? '')
const passphrase = ref(existing?.passphrase ?? '')
const genType = ref<'ed25519' | 'rsa' | 'ecdsa'>('ed25519')
const showPass = ref(false)
const busy = ref(false)
const error = ref('')

const usedBy = computed(() => (existing ? vault.hosts.filter((h: Host) => h.keyId === existing.id) : []))
const isNew = !existing
const showForm = computed(() => !isNew || mode.value === 'import' || !!privateKey.value)

async function generate(): Promise<void> {
  busy.value = true
  error.value = ''
  try {
    const name = label.value.trim() || `keyport-${genType.value}`
    const res = await api.keys.generate(genType.value, name, passphrase.value || undefined)
    privateKey.value = res.privateKey
    publicKey.value = res.publicKey
    keyType.value = res.keyType
    if (!label.value) label.value = name
  } catch (e) {
    error.value = (e as Error).message
  } finally {
    busy.value = false
  }
}

async function importFile(): Promise<void> {
  try {
    const f = await api.keys.importFile()
    if (!f) return
    privateKey.value = f.content
    if (!label.value) label.value = f.name
    await inspect()
  } catch (e) {
    error.value = (e as Error).message
  }
}

async function inspect(): Promise<boolean> {
  error.value = ''
  if (!privateKey.value.trim()) {
    error.value = 'Paste a private key or import a file.'
    return false
  }
  try {
    const info = await api.keys.inspect(privateKey.value.trim() + '\n', passphrase.value || undefined)
    publicKey.value = info.publicKey
    keyType.value = info.keyType
    return true
  } catch (e) {
    error.value = (e as Error).message
    return false
  }
}

async function save(): Promise<void> {
  if (!(await inspect())) return
  const saved = await vault.save<SshKey>({
    ...(existing ?? {}),
    type: 'key',
    label: label.value.trim() || keyType.value + ' key',
    privateKey: privateKey.value.trim() + '\n',
    publicKey: publicKey.value,
    keyType: keyType.value,
    passphrase: passphrase.value
  })
  ui.toast('success', existing ? 'Key updated' : 'Key saved')
  emit('saved', saved.id)
  emit('close')
}

async function copyPublic(): Promise<void> {
  await navigator.clipboard.writeText(publicKey.value)
  ui.toast('success', 'Public key copied', 'Add it to ~/.ssh/authorized_keys on your server.')
}

async function remove(): Promise<void> {
  if (!existing) return
  const msg = usedBy.value.length ? `${usedBy.value.length} host(s) use this key and will need another one.` : 'This cannot be undone.'
  if (await ui.confirm(`Delete key ${existing.label}?`, msg)) {
    await vault.remove(existing.id)
    emit('close')
  }
}
</script>

<template>
  <Drawer :title="existing ? 'Edit key' : 'New SSH key'" :subtitle="existing ? existing.keyType : 'Generate a new key pair or import yours'" @close="emit('close')">
    <Segmented v-if="isNew" v-model="mode" :options="[{ value: 'generate', label: 'Generate' }, { value: 'import', label: 'Import / Paste' }]" />

    <div>
      <label class="label">Label</label>
      <input v-model="label" class="input" placeholder="My laptop key" />
    </div>

    <template v-if="isNew && mode === 'generate' && !privateKey">
      <div>
        <label class="label">Type</label>
        <Segmented v-model="genType" :options="[{ value: 'ed25519', label: 'Ed25519' }, { value: 'ecdsa', label: 'ECDSA' }, { value: 'rsa', label: 'RSA 4096' }]" />
        <p class="mt-1.5 text-xs text-ink-400">Ed25519 is fast and secure, and works with every modern server.</p>
      </div>
      <div>
        <label class="label">Passphrase (optional)</label>
        <input v-model="passphrase" class="input" type="password" placeholder="Encrypts the private key" autocomplete="new-password" />
      </div>
      <button class="btn-primary w-full" :disabled="busy" @click="generate"><Sparkles class="size-4" /> {{ busy ? 'Generating…' : 'Generate key pair' }}</button>
    </template>

    <template v-if="showForm">
      <div>
        <div class="mb-1.5 flex items-center justify-between">
          <label class="label mb-0">Private key</label>
          <button v-if="mode === 'import' || !isNew" class="text-xs font-medium text-brand-400 hover:text-brand-300" @click="importFile"><FileUp class="mr-1 inline size-3.5" />Import file</button>
        </div>
        <textarea v-model="privateKey" class="input" rows="7" placeholder="-----BEGIN OPENSSH PRIVATE KEY-----" spellcheck="false" @blur="privateKey && inspect()" />
      </div>
      <div v-if="mode === 'import' || !isNew || passphrase">
        <label class="label">Passphrase</label>
        <div class="relative">
          <input v-model="passphrase" class="input pr-10" :type="showPass ? 'text' : 'password'" placeholder="Only if the key is encrypted" autocomplete="off" />
          <button class="absolute top-1/2 right-2 -translate-y-1/2 text-ink-400 hover:text-ink-100" @click="showPass = !showPass">
            <EyeOff v-if="showPass" class="size-4" /><Eye v-else class="size-4" />
          </button>
        </div>
      </div>
      <div v-if="publicKey">
        <div class="mb-1.5 flex items-center justify-between">
          <label class="label mb-0">Public key <span class="ml-1 chip normal-case">{{ keyType }}</span></label>
          <button class="text-xs font-medium text-brand-400 hover:text-brand-300" @click="copyPublic"><Copy class="mr-1 inline size-3.5" />Copy</button>
        </div>
        <div class="rounded-lg border border-ink-600 bg-ink-900 p-3 font-mono text-[11px] leading-relaxed break-all text-ink-200 select-text">{{ publicKey }}</div>
      </div>
    </template>

    <p v-if="error" class="rounded-lg border border-rose-500/30 bg-rose-500/10 px-3 py-2 text-xs text-rose-300">{{ error }}</p>

    <div v-if="usedBy.length" class="text-xs text-ink-400">Used by {{ usedBy.map((h) => h.label || h.address).join(', ') }}</div>

    <template #footer>
      <button v-if="existing" class="icon-btn text-rose-400 hover:bg-rose-500/15" @click="remove"><Trash2 class="size-4" /></button>
      <div class="flex-1" />
      <button class="btn-ghost" @click="emit('close')">Cancel</button>
      <button class="btn-primary" :disabled="!privateKey" @click="save">Save key</button>
    </template>
  </Drawer>
</template>
