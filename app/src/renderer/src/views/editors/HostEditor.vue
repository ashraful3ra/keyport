<script setup lang="ts">
import { computed, reactive, ref } from 'vue'
import { Check, Eye, EyeOff, Play, Plus, Trash2, X } from 'lucide-vue-next'
import Drawer from '@/components/Drawer.vue'
import Segmented from '@/components/Segmented.vue'
import HostAvatar from '@/components/HostAvatar.vue'
import KeyEditor from './KeyEditor.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { useTabs } from '@/stores/tabs'
import { HOST_COLORS, colorFor } from '@/lib/util'
import type { AuthMethod, Host } from '@shared/types'

const props = defineProps<{ id?: string; preset?: Record<string, unknown> }>()
const emit = defineEmits<{ close: [] }>()
const vault = useVault()
const ui = useUi()
const tabs = useTabs()

const existing = props.id ? vault.get<Host>(props.id) : undefined
const form = reactive({
  label: existing?.label ?? '',
  address: existing?.address ?? '',
  port: existing?.port ?? 22,
  username: existing?.username ?? '',
  auth: (existing?.auth ?? 'password') as AuthMethod,
  password: existing?.password ?? '',
  keyId: existing?.keyId ?? null,
  groupId: existing?.groupId ?? (props.preset?.groupId as string | undefined) ?? null,
  tags: [...(existing?.tags ?? [])],
  color: existing?.color ?? '',
  startupSnippetId: existing?.startupSnippetId ?? null,
  keepAlive: existing?.keepAlive ?? 30
})
const tagInput = ref('')
const showPassword = ref(false)
const errors = ref<Record<string, string>>({})

const authOptions = [
  { value: 'password' as AuthMethod, label: 'Password' },
  { value: 'key' as AuthMethod, label: 'SSH Key' },
  { value: 'agent' as AuthMethod, label: 'SSH Agent' }
]

const previewColor = computed(() => form.color || colorFor(existing?.id ?? form.address ?? 'new'))

function addTag(): void {
  const t = tagInput.value.trim().replace(/,$/, '')
  if (t && !form.tags.includes(t)) form.tags.push(t)
  tagInput.value = ''
}

function validate(): boolean {
  const e: Record<string, string> = {}
  const addr = form.address.trim()
  if (!addr) e.address = 'Address is required'
  else if (/\s/.test(addr)) e.address = 'No spaces allowed'
  if (!form.username.trim()) e.username = 'Username is required'
  if (!form.port || form.port < 1 || form.port > 65535) e.port = '1-65535'
  if (form.auth === 'key' && !form.keyId) e.keyId = 'Choose a key, or create one in Keychain'
  errors.value = e
  return !Object.keys(e).length
}

async function save(connect = false): Promise<void> {
  if (tagInput.value) addTag()
  if (!validate()) return
  const saved = await vault.save<Host>({
    ...(existing ?? {}),
    type: 'host',
    label: form.label.trim(),
    address: form.address.trim(),
    port: Number(form.port),
    username: form.username.trim(),
    auth: form.auth,
    password: form.auth !== 'agent' ? form.password : '',
    keyId: form.auth === 'key' ? form.keyId : null,
    groupId: form.groupId || null,
    tags: form.tags,
    color: form.color || undefined,
    startupSnippetId: form.startupSnippetId || null,
    keepAlive: Number(form.keepAlive) || 0
  })
  emit('close')
  if (connect) void tabs.openHost(saved.id)
  else ui.toast('success', existing ? 'Host updated' : 'Host saved', saved.label || saved.address)
}

async function remove(): Promise<void> {
  if (!existing) return
  if (await ui.confirm(`Delete ${existing.label || existing.address}?`, 'Its port forwarding rules will be deleted too.')) {
    await vault.remove(existing.id)
    emit('close')
  }
}

const keyEditorOpen = ref(false)
function newKey(): void {
  keyEditorOpen.value = true
}
</script>

<template>
  <Drawer :title="existing ? 'Edit host' : 'New host'" :subtitle="existing ? `${existing.username}@${existing.address}` : 'Save a server to connect in one click'" @close="emit('close')">
    <div class="flex items-center gap-4 rounded-xl border border-ink-700 bg-ink-800/70 p-4">
      <HostAvatar :label="form.label || form.address || 'New'" :color="previewColor" size="lg" icon />
      <div class="min-w-0">
        <p class="truncate text-[15px] font-semibold text-ink-100">{{ form.label || form.address || 'New host' }}</p>
        <p class="truncate text-xs text-ink-400">ssh {{ form.username || 'user' }}@{{ form.address || 'hostname' }}{{ form.port !== 22 ? ` -p ${form.port}` : '' }}</p>
      </div>
    </div>

    <section class="space-y-4">
      <div>
        <label class="label">Address</label>
        <input v-model="form.address" class="input" placeholder="192.168.1.10 or server.example.com" spellcheck="false" autofocus />
        <p v-if="errors.address" class="mt-1 text-xs text-rose-400">{{ errors.address }}</p>
      </div>
      <div>
        <label class="label">Label</label>
        <input v-model="form.label" class="input" placeholder="Production web server" />
      </div>
      <div class="grid grid-cols-[1fr_110px] gap-3">
        <div>
          <label class="label">Username</label>
          <input v-model="form.username" class="input" placeholder="root" spellcheck="false" />
          <p v-if="errors.username" class="mt-1 text-xs text-rose-400">{{ errors.username }}</p>
        </div>
        <div>
          <label class="label">Port</label>
          <input v-model.number="form.port" class="input" type="number" min="1" max="65535" />
          <p v-if="errors.port" class="mt-1 text-xs text-rose-400">{{ errors.port }}</p>
        </div>
      </div>
    </section>

    <section class="space-y-3 border-t border-ink-700 pt-5">
      <label class="label">Authentication</label>
      <Segmented v-model="form.auth" :options="authOptions" />
      <div v-if="form.auth === 'key'">
        <div class="flex gap-2">
          <select v-model="form.keyId" class="input">
            <option :value="null" disabled>Choose a key…</option>
            <option v-for="k in vault.keys" :key="k.id" :value="k.id">{{ k.label }} · {{ k.keyType }}</option>
          </select>
          <button class="btn-secondary shrink-0" title="New key" @click="newKey"><Plus class="size-4" /></button>
        </div>
        <p v-if="errors.keyId" class="mt-1 text-xs text-rose-400">{{ errors.keyId }}</p>
      </div>
      <div v-if="form.auth !== 'agent'" class="relative">
        <input
          v-model="form.password"
          class="input pr-10"
          :type="showPassword ? 'text' : 'password'"
          :placeholder="form.auth === 'key' ? 'Password (optional fallback)' : 'Password (leave empty to ask every time)'"
          autocomplete="off"
        />
        <button class="absolute top-1/2 right-2 -translate-y-1/2 text-ink-400 hover:text-ink-100" type="button" @click="showPassword = !showPassword">
          <EyeOff v-if="showPassword" class="size-4" /><Eye v-else class="size-4" />
        </button>
      </div>
      <p v-else class="text-xs leading-relaxed text-ink-400">Uses the keys loaded in your running ssh-agent (SSH_AUTH_SOCK).</p>
    </section>

    <section class="space-y-4 border-t border-ink-700 pt-5">
      <div>
        <label class="label">Group</label>
        <select v-model="form.groupId" class="input">
          <option :value="null">No group</option>
          <option v-for="g in vault.groups" :key="g.id" :value="g.id">{{ g.name }}</option>
        </select>
      </div>
      <div>
        <label class="label">Tags</label>
        <div class="flex min-h-9 flex-wrap items-center gap-1.5 rounded-lg border border-ink-600 bg-ink-850 px-2 py-1.5 focus-within:border-brand-500">
          <span v-for="t in form.tags" :key="t" class="chip">
            {{ t }}
            <button class="text-ink-400 hover:text-ink-100" @click="form.tags = form.tags.filter((x) => x !== t)"><X class="size-3" /></button>
          </span>
          <input
            v-model="tagInput"
            class="min-w-20 flex-1 bg-transparent text-[13px] outline-none placeholder:text-ink-400"
            placeholder="Add tag, press Enter"
            @keydown.enter.prevent="addTag"
            @keydown.,.prevent="addTag"
            @keydown.backspace="!tagInput && form.tags.pop()"
          />
        </div>
      </div>
      <div>
        <label class="label">Color</label>
        <div class="flex flex-wrap gap-2">
          <button
            class="flex size-7 items-center justify-center rounded-full border-2 border-dashed border-ink-500 text-[10px] text-ink-400"
            :class="{ 'border-brand-400 text-brand-300': !form.color }"
            title="Automatic"
            @click="form.color = ''"
          >A</button>
          <button
            v-for="c in HOST_COLORS"
            :key="c"
            class="flex size-7 items-center justify-center rounded-full ring-offset-2 ring-offset-ink-850 transition hover:scale-110"
            :class="{ 'ring-2 ring-white/80': form.color === c }"
            :style="{ background: c }"
            @click="form.color = c"
          >
            <Check v-if="form.color === c" class="size-3.5 text-ink-950" :stroke-width="3" />
          </button>
        </div>
      </div>
    </section>

    <section class="space-y-4 border-t border-ink-700 pt-5">
      <div>
        <label class="label">Startup snippet</label>
        <select v-model="form.startupSnippetId" class="input">
          <option :value="null">None</option>
          <option v-for="s in vault.snippets" :key="s.id" :value="s.id">{{ s.label }}</option>
        </select>
        <p class="mt-1 text-xs text-ink-400">Runs automatically after login.</p>
      </div>
      <div>
        <label class="label">Keep-alive interval (seconds)</label>
        <input v-model.number="form.keepAlive" class="input" type="number" min="0" max="600" />
      </div>
    </section>

    <template #footer>
      <button v-if="existing" class="icon-btn text-rose-400 hover:bg-rose-500/15 hover:text-rose-300" title="Delete host" @click="remove"><Trash2 class="size-4" /></button>
      <div class="flex-1" />
      <button class="btn-secondary" @click="save(false)">Save</button>
      <button class="btn-primary" @click="save(true)"><Play class="size-3.5" fill="currentColor" /> Save & Connect</button>
    </template>
  </Drawer>
  <KeyEditor v-if="keyEditorOpen" @close="keyEditorOpen = false" @saved="(id) => { form.keyId = id; errors.keyId = '' }" />
</template>
