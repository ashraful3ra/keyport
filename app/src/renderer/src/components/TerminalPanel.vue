<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import { Check, History, Palette, Play, Plus, Search, SquareCode, Trash2, X } from 'lucide-vue-next'
import { TERMINAL_THEMES } from '@/lib/themes'
import { useHistory } from '@/stores/history'
import { useSettings } from '@/stores/settings'
import { useTabs } from '@/stores/tabs'
import { useUi } from '@/stores/ui'
import { useVault } from '@/stores/vault'

export type PanelView = 'history' | 'snippets' | 'themes'

const props = defineProps<{ view: PanelView; hostId: string; live: boolean }>()
const emit = defineEmits<{
  'update:view': [view: PanelView]
  close: []
  insert: [text: string]
  run: [text: string]
}>()

const history = useHistory()
const vault = useVault()
const settings = useSettings()
const tabs = useTabs()
const ui = useUi()

const query = ref('')
const searchEl = ref<HTMLInputElement>()
watch(
  () => props.view,
  () => {
    query.value = ''
    void nextTick(() => searchEl.value?.focus())
  }
)

const views: { id: PanelView; icon: typeof History; title: string }[] = [
  { id: 'history', icon: History, title: 'History' },
  { id: 'snippets', icon: SquareCode, title: 'Snippets' },
  { id: 'themes', icon: Palette, title: 'Themes' }
]

const q = computed(() => query.value.trim().toLowerCase())
const commands = computed(() => history.forHost(props.hostId, 500).filter((h) => !q.value || h.command.toLowerCase().includes(q.value)))
const snippets = computed(() => vault.snippets.filter((s) => !q.value || s.label.toLowerCase().includes(q.value) || s.script.toLowerCase().includes(q.value)))
const themes = computed(() => TERMINAL_THEMES.filter((t) => !q.value || t.name.toLowerCase().includes(q.value)))

function newSnippet(): void {
  tabs.activeId = 'vault'
  ui.section = 'snippets'
  ui.open({ kind: 'snippet' })
}
</script>

<template>
  <aside class="flex w-72 shrink-0 animate-[slideIn_.18s_ease-out] flex-col border-l border-ink-700/60 bg-ink-900/95">
    <div class="flex h-11 shrink-0 items-center gap-1 px-2.5">
      <button
        v-for="v in views"
        :key="v.id"
        class="flex h-8 items-center gap-1.5 rounded-lg px-2.5 text-[12px] font-medium transition-colors"
        :class="view === v.id ? 'bg-brand-500/15 text-brand-300' : 'text-ink-400 hover:bg-ink-800 hover:text-ink-100'"
        :title="v.title"
        @click="emit('update:view', v.id)"
      >
        <component :is="v.icon" class="size-4" />
        <span v-if="view === v.id">{{ v.title }}</span>
      </button>
      <div class="flex-1" />
      <button class="icon-btn size-7" title="Close panel" @click="emit('close')"><X class="size-4" /></button>
    </div>

    <div class="px-2.5 pb-2">
      <div class="flex h-8 items-center gap-2 rounded-lg border border-ink-700 bg-ink-850 px-2.5 focus-within:border-brand-500/70">
        <Search class="size-3.5 shrink-0 text-ink-500" />
        <input ref="searchEl" v-model="query" class="min-w-0 flex-1 bg-transparent text-[12px] text-ink-100 outline-none placeholder:text-ink-500" :placeholder="`Search ${view}`" @keydown.esc="query = ''" />
        <button v-if="query" class="text-ink-500 hover:text-ink-200" @click="query = ''"><X class="size-3.5" /></button>
      </div>
    </div>
    <div class="h-px bg-ink-700/60" />

    <div class="min-h-0 flex-1 overflow-y-auto p-1.5">
      <!-- history -->
      <template v-if="view === 'history'">
        <p v-if="!settings.settings.saveHistory" class="px-3 py-6 text-center text-[12px] text-ink-400">History is turned off in Settings.</p>
        <p v-else-if="!commands.length" class="px-3 py-6 text-center text-[12px] text-ink-400">{{ q ? 'No matching commands' : 'Commands you run on this host show up here.' }}</p>
        <div
          v-for="h in commands"
          :key="h.id"
          class="group flex items-center gap-1 rounded-lg pr-1 transition-colors hover:bg-ink-800"
        >
          <button
            class="min-w-0 flex-1 truncate px-2.5 py-2 text-left font-mono text-[12px] text-ink-200 disabled:opacity-50"
            :title="`${h.command}\nClick to paste, double-click to run`"
            :disabled="!live"
            @click="emit('insert', h.command)"
            @dblclick="emit('run', h.command)"
          >
            {{ h.command }}
          </button>
          <button class="icon-btn size-6 opacity-0 group-hover:opacity-100" title="Run" :disabled="!live" @click="emit('run', h.command)"><Play class="size-3.5" /></button>
          <button class="icon-btn size-6 opacity-0 hover:text-rose-300 group-hover:opacity-100" title="Remove from history" @click="history.remove([h.id])"><Trash2 class="size-3.5" /></button>
        </div>
      </template>

      <!-- snippets -->
      <template v-else-if="view === 'snippets'">
        <p v-if="!snippets.length" class="px-3 py-6 text-center text-[12px] text-ink-400">{{ q ? 'No matching snippets' : 'Save commands you use often as snippets.' }}</p>
        <button
          v-for="sn in snippets"
          :key="sn.id"
          class="group flex w-full items-start gap-2.5 rounded-lg px-2.5 py-2 text-left transition-colors hover:bg-ink-800 disabled:opacity-50"
          :disabled="!live"
          :title="`Run ${sn.label}`"
          @click="emit('run', sn.script)"
        >
          <SquareCode class="mt-0.5 size-4 shrink-0 text-brand-400" />
          <span class="min-w-0 flex-1">
            <span class="block truncate text-[12.5px] font-medium text-ink-100">{{ sn.label }}</span>
            <span class="block truncate font-mono text-[11px] text-ink-400">{{ sn.script.split('\n')[0] }}</span>
          </span>
          <Play class="mt-0.5 size-3.5 shrink-0 text-ink-500 opacity-0 group-hover:opacity-100" />
        </button>
        <button class="mt-1 flex w-full items-center gap-2 rounded-lg px-2.5 py-2 text-[12px] text-ink-400 hover:bg-ink-800 hover:text-ink-100" @click="newSnippet">
          <Plus class="size-4" /> New snippet
        </button>
      </template>

      <!-- themes -->
      <template v-else>
        <button
          v-for="t in themes"
          :key="t.id"
          class="flex w-full items-center gap-3 rounded-lg px-2.5 py-2 text-left transition-colors hover:bg-ink-800"
          @click="settings.update({ terminalTheme: t.id })"
        >
          <span class="flex h-8 w-12 shrink-0 flex-col justify-center gap-0.5 rounded-md border border-ink-600 px-1.5" :style="{ background: t.theme.background }">
            <span class="flex gap-0.5">
              <i v-for="c in [t.theme.red, t.theme.green, t.theme.yellow, t.theme.blue]" :key="c" class="size-1.5 rounded-full" :style="{ background: c }" />
            </span>
            <span class="h-0.5 w-6 rounded" :style="{ background: t.theme.foreground }" />
          </span>
          <span class="flex-1 truncate text-[12.5px] text-ink-100">{{ t.name }}</span>
          <Check v-if="settings.settings.terminalTheme === t.id" class="size-4 text-brand-400" />
        </button>
      </template>
    </div>
  </aside>
</template>

<style>
@keyframes slideIn {
  from { opacity: 0; transform: translateX(12px); }
  to { opacity: 1; transform: none; }
}
</style>
