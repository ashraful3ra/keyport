<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { ArrowDownCircle, Check, Cloud, Download, LoaderCircle, Lock, LockOpen, Palette, TerminalSquare } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import Segmented from '@/components/Segmented.vue'
import Toggle from '@/components/Toggle.vue'
import { useSettings } from '@/stores/settings'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { useUpdates } from '@/stores/updates'
import { api } from '@/lib/api'
import { TERMINAL_THEMES } from '@/lib/themes'
import type { CursorStyle, Settings } from '@shared/types'

const store = useSettings()
const vault = useVault()
const ui = useUi()
const s = computed(() => store.settings)
const vaultPath = ref('')
const version = ref('')
const updates = useUpdates()

async function checkNow(): Promise<void> {
  try {
    const found = await updates.check()
    if (found) updates.open = true
    else ui.toast('success', 'KeyPort is up to date', `Version ${version.value} is the latest release.`)
  } catch (err) {
    ui.toast('error', 'Update check failed', (err as Error).message)
  }
}

onMounted(async () => {
  vaultPath.value = (await api.vault.info()).path
  version.value = await api.appVersion()
})

function set<K extends keyof Settings>(key: K, value: Settings[K]): void {
  void store.update({ [key]: value } as Partial<Settings>)
}

async function importConfig(): Promise<void> {
  const n = await api.importSshConfig()
  await vault.load()
  ui.toast(n ? 'success' : 'info', n ? `Imported ${n} hosts` : 'Nothing new to import')
}

const fonts = [
  { label: 'JetBrains Mono', value: "'JetBrains Mono Variable', monospace" },
  { label: 'Ubuntu Mono', value: "'Ubuntu Mono', 'JetBrains Mono Variable', monospace" },
  { label: 'DejaVu Sans Mono', value: "'DejaVu Sans Mono', 'JetBrains Mono Variable', monospace" },
  { label: 'Fira Code', value: "'Fira Code', 'JetBrains Mono Variable', monospace" },
  { label: 'Noto Sans Mono', value: "'Noto Sans Mono', 'JetBrains Mono Variable', monospace" }
]
const currentFont = computed(() => fonts.find((f) => s.value.fontFamily.startsWith(f.value.split(',')[0]))?.value ?? fonts[0].value)
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="Settings" text="Changes are saved instantly" />
    <div class="flex-1 overflow-y-auto px-8 py-6">
      <div class="mx-auto max-w-3xl space-y-6">
        <!-- appearance -->
        <section class="card p-6">
          <h2 class="flex items-center gap-2 text-[14px] font-semibold text-ink-100"><Palette class="size-4 text-brand-400" /> Terminal theme</h2>
          <div class="mt-4 grid grid-cols-2 gap-3 md:grid-cols-4">
            <button
              v-for="t in TERMINAL_THEMES"
              :key="t.id"
              class="group relative overflow-hidden rounded-xl border-2 text-left transition"
              :class="s.terminalTheme === t.id ? 'border-brand-400' : 'border-ink-700 hover:border-ink-500'"
              @click="set('terminalTheme', t.id)"
            >
              <div class="h-20 p-2.5 font-mono text-[9px] leading-snug" :style="{ background: t.theme.background, color: t.theme.foreground }">
                <p><span :style="{ color: t.theme.green }">user@server</span>:<span :style="{ color: t.theme.blue }">~</span>$ ls</p>
                <p><span :style="{ color: t.theme.blue }">app</span> <span :style="{ color: t.theme.cyan }">logs</span> <span :style="{ color: t.theme.yellow }">run.sh</span></p>
                <p><span :style="{ color: t.theme.red }">error</span> <span :style="{ color: t.theme.magenta }">warn</span> <span class="inline-block h-2.5 w-1.5 align-middle" :style="{ background: t.theme.cursor }" /></p>
              </div>
              <div class="flex items-center justify-between bg-ink-800 px-2.5 py-2 text-[12px] font-medium text-ink-100">
                {{ t.name }}
                <Check v-if="s.terminalTheme === t.id" class="size-3.5 text-brand-400" />
              </div>
            </button>
          </div>
        </section>

        <!-- terminal -->
        <section class="card divide-y divide-ink-700 p-0">
          <h2 class="flex items-center gap-2 px-6 py-4 text-[14px] font-semibold text-ink-100"><TerminalSquare class="size-4 text-brand-400" /> Terminal</h2>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Font</p><p class="text-xs text-ink-400">JetBrains Mono is bundled, so it looks the same on every distro</p></div>
            <select class="input w-52" :value="currentFont" @change="set('fontFamily', ($event.target as HTMLSelectElement).value)">
              <option v-for="f in fonts" :key="f.label" :value="f.value">{{ f.label }}</option>
            </select>
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Font size</p><p class="text-xs text-ink-400">{{ s.fontSize }} px</p></div>
            <input type="range" min="10" max="24" :value="s.fontSize" class="w-52 accent-brand-500" @input="set('fontSize', Number(($event.target as HTMLInputElement).value))" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Line height</p><p class="text-xs text-ink-400">{{ s.lineHeight.toFixed(2) }}</p></div>
            <input type="range" min="1" max="1.6" step="0.05" :value="s.lineHeight" class="w-52 accent-brand-500" @input="set('lineHeight', Number(($event.target as HTMLInputElement).value))" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <p class="font-medium text-ink-100">Cursor style</p>
            <div class="w-52">
              <Segmented :model-value="s.cursorStyle" :options="[{ value: 'block' as CursorStyle, label: 'Block' }, { value: 'bar' as CursorStyle, label: 'Bar' }, { value: 'underline' as CursorStyle, label: 'Line' }]" @update:model-value="(v) => set('cursorStyle', v)" />
            </div>
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <p class="font-medium text-ink-100">Blinking cursor</p>
            <Toggle :model-value="s.cursorBlink" @update:model-value="(v) => set('cursorBlink', v)" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div>
              <p class="font-medium text-ink-100">Colorful output</p>
              <p class="text-xs text-ink-400">Highlights <span class="text-rose-300">errors</span>, <span class="text-amber-300">warnings</span>, <span class="text-emerald-300">success</span>, <span class="text-brand-300">IP addresses</span>, <span class="text-sky-300">URLs</span> and <span class="text-violet-300">dates</span>. Programs with their own colors are left alone.</p>
            </div>
            <Toggle :model-value="s.highlightOutput" @update:model-value="(v) => set('highlightOutput', v)" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div>
              <p class="font-medium text-ink-100">Save command history</p>
              <p class="text-xs text-ink-400">Commands are read from the screen, so passwords you type are never saved</p>
            </div>
            <Toggle :model-value="s.saveHistory" @update:model-value="(v) => set('saveHistory', v)" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Copy on select</p><p class="text-xs text-ink-400">Selected text goes to the clipboard right away</p></div>
            <Toggle :model-value="s.copyOnSelect" @update:model-value="(v) => set('copyOnSelect', v)" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Confirm before closing a live session</p></div>
            <Toggle :model-value="s.confirmCloseTab" @update:model-value="(v) => set('confirmCloseTab', v)" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div><p class="font-medium text-ink-100">Scrollback</p><p class="text-xs text-ink-400">Lines kept in each terminal</p></div>
            <select class="input w-52" :value="s.scrollback" @change="set('scrollback', Number(($event.target as HTMLSelectElement).value))">
              <option v-for="n in [1000, 5000, 10000, 50000, 100000]" :key="n" :value="n">{{ n.toLocaleString() }} lines</option>
            </select>
          </div>
        </section>

        <!-- updates -->
        <section class="card divide-y divide-ink-700 p-0">
          <h2 class="flex items-center gap-2 px-6 py-4 text-[14px] font-semibold text-ink-100"><ArrowDownCircle class="size-4 text-brand-400" /> Updates</h2>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div>
              <p class="font-medium text-ink-100">Check for updates automatically</p>
              <p class="text-xs text-ink-400">Asks GitHub for the latest release at startup and every 6 hours, and shows a notification when there is one. Nothing about you or your hosts is sent.</p>
            </div>
            <Toggle :model-value="s.updates.check" @update:model-value="(v) => set('updates', { ...s.updates, check: v })" />
          </div>
          <div class="flex items-center justify-between gap-6 px-6 py-4">
            <div>
              <p class="font-medium text-ink-100">KeyPort {{ version }}</p>
              <p class="text-xs text-ink-400">
                <template v-if="updates.info">Version {{ updates.info.version }} is available.</template>
                <template v-else-if="updates.lastChecked">You have the latest version.</template>
                <template v-else>Check now to see if a newer release is out.</template>
              </p>
            </div>
            <button v-if="updates.info" class="btn-primary" @click="updates.open = true"><ArrowDownCircle class="size-4" /> See update</button>
            <button v-else class="btn-secondary" :disabled="updates.phase === 'checking'" @click="checkNow">
              <LoaderCircle v-if="updates.phase === 'checking'" class="size-4 animate-spin" /> Check now
            </button>
          </div>
        </section>

        <!-- security -->
        <section class="card p-6">
          <h2 class="flex items-center gap-2 text-[14px] font-semibold text-ink-100">
            <Lock v-if="vault.encrypted" class="size-4 text-emerald-400" /><LockOpen v-else class="size-4 text-amber-400" /> Local vault
          </h2>
          <p class="mt-2 text-[13px] leading-relaxed text-ink-300">
            <template v-if="vault.encrypted">Your hosts, passwords and keys are encrypted with the system keyring (GNOME Keyring or KWallet).</template>
            <template v-else>No system keyring was found, so the vault is a file only your user can read. Install <code class="chip">gnome-keyring</code> or KWallet to encrypt it.</template>
          </p>
          <p class="mt-2 font-mono text-[11px] text-ink-500 select-text">{{ vaultPath }}</p>
          <button class="btn-secondary mt-4" @click="importConfig"><Download class="size-4" /> Import hosts from ~/.ssh/config</button>
        </section>

        <!-- sync footprint -->
        <section class="card relative overflow-hidden p-6">
          <div class="absolute -top-16 -right-16 size-48 rounded-full bg-brand-500/10 blur-3xl" />
          <h2 class="flex items-center gap-2 text-[14px] font-semibold text-ink-100">
            <Cloud class="size-4 text-brand-400" /> Cloud Sync
            <span class="rounded-full bg-brand-500/15 px-2 py-px text-[10px] font-semibold text-brand-300">COMING SOON</span>
          </h2>
          <p class="mt-2 text-[13px] leading-relaxed text-ink-300">
            Sync your vault between devices with end-to-end encryption. Your master password never leaves this computer, and you can run the sync server yourself.
          </p>
          <div class="mt-4 grid grid-cols-[1fr_auto] gap-2 opacity-50">
            <input class="input" disabled placeholder="https://sync.keyport.app" />
            <button class="btn-secondary" disabled>Sign in</button>
          </div>
        </section>
      </div>
    </div>
  </div>
</template>
