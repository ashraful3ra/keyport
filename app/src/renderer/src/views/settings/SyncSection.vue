<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { Cloud, CloudCheck, Eye, EyeOff, LoaderCircle, LogOut, Monitor, RefreshCw, ShieldCheck, Smartphone, Trash2, TriangleAlert } from 'lucide-vue-next'
import Segmented from '@/components/Segmented.vue'
import Toggle from '@/components/Toggle.vue'
import { useSync } from '@/stores/sync'
import { useSettings } from '@/stores/settings'
import { useUi } from '@/stores/ui'
import { api } from '@/lib/api'
import { formatBytes, timeAgo } from '@/lib/util'
import { DEFAULT_SYNC_SERVER } from '@shared/meta'
import type { SyncAccountInfo } from '@shared/types'

const sync = useSync()
const settings = useSettings()
const ui = useUi()

const mode = ref<'login' | 'register'>('login')
const form = reactive({ server: sync.status.serverUrl || DEFAULT_SYNC_SERVER, email: '', password: '', confirm: '', understood: false })
const customServer = ref(form.server !== DEFAULT_SYNC_SERVER)
const show = ref(false)
const busy = ref(false)
const error = ref('')
const account = ref<SyncAccountInfo | null>(null)

const st = computed(() => sync.status)
const strength = computed(() => {
  const p = form.password
  let score = 0
  if (p.length >= 10) score++
  if (p.length >= 14) score++
  if (/[a-z]/.test(p) && /[A-Z]/.test(p)) score++
  if (/\d/.test(p)) score++
  if (/[^A-Za-z0-9]/.test(p)) score++
  return Math.min(4, score)
})
const strengthLabel = computed(() => ['Too weak', 'Weak', 'Okay', 'Good', 'Strong'][strength.value])
const canSubmit = computed(() => {
  if (!form.email.includes('@') || !form.password) return false
  if (mode.value === 'register') return form.password.length >= 10 && form.password === form.confirm && form.understood
  return true
})

async function loadAccount(): Promise<void> {
  account.value = st.value.signedIn ? await api.sync.account().catch(() => null) : null
}
onMounted(loadAccount)
watch(() => st.value.signedIn, loadAccount)
watch(() => st.value.lastSyncedAt, loadAccount)

async function submit(): Promise<void> {
  if (!canSubmit.value || busy.value) return
  busy.value = true
  error.value = ''
  const server = customServer.value ? form.server : DEFAULT_SYNC_SERVER
  try {
    if (mode.value === 'register') await sync.register(server, form.email, form.password)
    else await sync.login(server, form.email, form.password)
    ui.toast('success', mode.value === 'register' ? 'Sync account created' : 'Signed in', 'Your vault is syncing.')
    form.password = form.confirm = ''
  } catch (err) {
    error.value = (err as Error).message
  } finally {
    busy.value = false
  }
}

async function syncNow(): Promise<void> {
  try {
    await sync.now()
  } catch (err) {
    ui.toast('error', 'Sync failed', (err as Error).message)
  }
}

async function signOut(): Promise<void> {
  if (!(await ui.confirm('Sign out of sync?', 'Your hosts and keys stay on this computer. They stop syncing until you sign in again.', 'Sign out', false))) return
  await sync.logout()
  ui.toast('info', 'Signed out of sync')
}

async function revoke(id: number): Promise<void> {
  await api.sync.revokeDevice(id)
  await loadAccount()
}

async function deleteAccount(): Promise<void> {
  const res = await ui.ask({
    title: 'Delete your sync account?',
    message: 'Everything stored on the sync server is deleted and every device is signed out. Data on your devices stays. Enter your master password to confirm.',
    confirmText: 'Delete account',
    danger: true,
    fields: [{ key: 'password', label: 'Master password', type: 'password' }]
  })
  if (!res?.password) return
  try {
    await sync.deleteAccount(res.password)
    ui.toast('success', 'Sync account deleted')
  } catch (err) {
    ui.toast('error', 'Could not delete the account', (err as Error).message)
  }
}

const setHistory = (v: boolean) => void settings.update({ syncHistory: v })
const host = (url: string) => {
  try {
    return new URL(url).host
  } catch {
    return url
  }
}
</script>

<template>
  <section class="card relative overflow-hidden p-6">
    <div class="absolute -top-16 -right-16 size-48 rounded-full bg-brand-500/10 blur-3xl" />
    <h2 class="relative flex items-center gap-2 text-[14px] font-semibold text-ink-100">
      <CloudCheck v-if="st.signedIn" class="size-4 text-emerald-400" /><Cloud v-else class="size-4 text-brand-400" /> Cloud Sync
      <span class="ml-1 flex items-center gap-1 rounded-full bg-emerald-500/10 px-2 py-px text-[10px] font-semibold text-emerald-300"><ShieldCheck class="size-3" /> END-TO-END ENCRYPTED</span>
    </h2>

    <!-- signed out -->
    <template v-if="!st.signedIn">
      <p class="relative mt-2 text-[13px] leading-relaxed text-ink-300">
        Sync hosts, keys, snippets and port forwards between your devices. Everything is encrypted on this computer with your master password before it is sent. The server can't read it.
      </p>
      <p v-if="st.error" class="relative mt-3 flex items-center gap-2 rounded-lg bg-amber-500/10 px-3 py-2 text-[12px] text-amber-300"><TriangleAlert class="size-3.5 shrink-0" /> {{ st.error }}</p>

      <form class="relative mt-5 space-y-3" @submit.prevent="submit">
        <div class="w-64"><Segmented v-model="mode" :options="[{ value: 'login', label: 'Sign in' }, { value: 'register', label: 'Create account' }]" /></div>
        <div>
          <label class="label">Email</label>
          <input v-model="form.email" class="input" type="email" autocomplete="email" spellcheck="false" placeholder="you@example.com" />
        </div>
        <div>
          <label class="label">Master password</label>
          <div class="relative">
            <input v-model="form.password" class="input pr-10" :type="show ? 'text' : 'password'" autocomplete="off" />
            <button type="button" class="icon-btn absolute top-1/2 right-1 size-7 -translate-y-1/2" :title="show ? 'Hide' : 'Show'" @click="show = !show">
              <EyeOff v-if="show" class="size-4" /><Eye v-else class="size-4" />
            </button>
          </div>
          <div v-if="mode === 'register' && form.password" class="mt-2 flex items-center gap-2">
            <div class="flex flex-1 gap-1">
              <span v-for="i in 4" :key="i" class="h-1 flex-1 rounded-full" :class="i <= strength ? ['bg-rose-500', 'bg-amber-500', 'bg-lime-500', 'bg-emerald-500'][strength - 1] : 'bg-ink-700'" />
            </div>
            <span class="text-[11px] text-ink-400">{{ strengthLabel }}<template v-if="form.password.length < 10"> · at least 10 characters</template></span>
          </div>
        </div>
        <div v-if="mode === 'register'">
          <label class="label">Confirm master password</label>
          <input v-model="form.confirm" class="input" :type="show ? 'text' : 'password'" autocomplete="off" />
          <p v-if="form.confirm && form.confirm !== form.password" class="mt-1 text-[11px] text-rose-300">The passwords don't match.</p>
        </div>
        <label v-if="mode === 'register'" class="flex items-start gap-2.5 rounded-lg border border-amber-500/30 bg-amber-500/5 p-3 text-[12px] leading-relaxed text-amber-200/90">
          <input v-model="form.understood" type="checkbox" class="mt-0.5 accent-brand-500" />
          <span>I understand that nobody can reset my master password. If I forget it, my synced data can't be recovered. The data on my devices stays.</span>
        </label>

        <div class="flex items-center gap-3 pt-1">
          <button type="button" class="text-[12px] text-ink-400 hover:text-ink-200" @click="customServer = !customServer">
            Server: <span class="font-medium text-ink-200">{{ customServer ? 'custom' : host(DEFAULT_SYNC_SERVER) }}</span> · change
          </button>
        </div>
        <div v-if="customServer">
          <label class="label">Sync server address</label>
          <input v-model="form.server" class="input" spellcheck="false" placeholder="https://sync.example.com" />
          <p class="mt-1 text-[11px] text-ink-500">Run your own KeyPort sync server and enter its address here.</p>
        </div>

        <p v-if="error" class="flex items-start gap-2 rounded-lg bg-rose-500/10 px-3 py-2 text-[12px] text-rose-300"><TriangleAlert class="mt-px size-3.5 shrink-0" /> {{ error }}</p>
        <button type="submit" class="btn-primary" :disabled="!canSubmit || busy">
          <LoaderCircle v-if="busy" class="size-4 animate-spin" />
          {{ busy ? (mode === 'register' ? 'Creating account…' : 'Signing in…') : mode === 'register' ? 'Create account and sync' : 'Sign in and sync' }}
        </button>
      </form>
    </template>

    <!-- signed in -->
    <template v-else>
      <div class="relative mt-4 flex flex-wrap items-center gap-4 rounded-xl border border-ink-700 bg-ink-850 p-4">
        <div class="flex size-10 items-center justify-center rounded-full bg-brand-500/15 text-[15px] font-semibold text-brand-300">{{ st.email[0]?.toUpperCase() }}</div>
        <div class="min-w-0 flex-1">
          <p class="truncate font-medium text-ink-100">{{ st.email }}</p>
          <p class="text-[12px]" :class="st.state === 'error' ? 'text-amber-300' : 'text-ink-400'">
            <template v-if="st.state === 'syncing'">Syncing…</template>
            <template v-else-if="st.state === 'error'">{{ st.error }}</template>
            <template v-else>Synced {{ timeAgo(st.lastSyncedAt) }}</template>
            · {{ host(st.serverUrl) }}
          </p>
        </div>
        <button class="btn-secondary" :disabled="st.state === 'syncing'" @click="syncNow"><RefreshCw class="size-4" :class="{ 'animate-spin': st.state === 'syncing' }" /> Sync now</button>
        <button class="btn-ghost" @click="signOut"><LogOut class="size-4" /> Sign out</button>
      </div>

      <div class="relative mt-4 divide-y divide-ink-700 rounded-xl border border-ink-700">
        <div class="flex items-center justify-between gap-6 px-4 py-3">
          <div>
            <p class="font-medium text-ink-100">Sync command history</p>
            <p class="text-xs text-ink-400">Commands are encrypted too. Off by default, since history can contain paths and names you'd rather keep on one machine.</p>
          </div>
          <Toggle :model-value="settings.settings.syncHistory" @update:model-value="setHistory" />
        </div>
        <div v-if="account" class="px-4 py-3">
          <div class="flex justify-between text-[12px]"><span class="text-ink-300">Storage</span><span class="text-ink-200">{{ formatBytes(account.usage.bytes) }} of {{ formatBytes(account.usage.max_bytes) }} · {{ account.usage.items }} items</span></div>
          <div class="mt-1.5 h-1.5 overflow-hidden rounded-full bg-ink-700"><div class="h-full rounded-full bg-brand-500" :style="{ width: Math.max(1, Math.min(100, (account.usage.bytes / account.usage.max_bytes) * 100)) + '%' }" /></div>
        </div>
        <div v-if="account" class="px-4 py-3">
          <p class="mb-2 text-[12px] text-ink-300">Devices</p>
          <div v-for="d in account.devices" :key="d.id" class="flex items-center gap-3 py-1.5">
            <Smartphone v-if="d.platform === 'android'" class="size-4 text-ink-400" /><Monitor v-else class="size-4 text-ink-400" />
            <span class="flex-1 truncate text-[13px] text-ink-100">{{ d.name }} <span class="text-ink-500">· {{ d.platform }}</span></span>
            <span v-if="d.current" class="chip text-brand-300">This device</span>
            <template v-else>
              <span class="text-[11px] text-ink-500">{{ d.last_seen_at ? timeAgo(new Date(d.last_seen_at).getTime()) : '' }}</span>
              <button class="icon-btn size-7" title="Sign out this device" @click="revoke(d.id)"><LogOut class="size-3.5" /></button>
            </template>
          </div>
        </div>
      </div>

      <button class="relative mt-4 flex items-center gap-1.5 text-[12px] text-ink-500 hover:text-rose-300" @click="deleteAccount"><Trash2 class="size-3.5" /> Delete sync account</button>
    </template>
  </section>
</template>
