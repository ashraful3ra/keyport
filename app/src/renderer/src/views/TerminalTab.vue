<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { Terminal, type IMarker } from '@xterm/xterm'
import { FitAddon } from '@xterm/addon-fit'
import { WebLinksAddon } from '@xterm/addon-web-links'
import { SearchAddon } from '@xterm/addon-search'
import { ChevronDown, ChevronUp, Columns2, Maximize2, Minimize2, FolderOpen, History, PanelRight, Pencil, RotateCw, Rows2, Search, SquareCode, TriangleAlert, X } from 'lucide-vue-next'
import TerminalPanel, { type PanelView } from '@/components/TerminalPanel.vue'
import HostAvatar from '@/components/HostAvatar.vue'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { api } from '@/lib/api'
import { themeById } from '@/lib/themes'
import { OutputHighlighter } from '@/lib/highlight'
import { useSettings } from '@/stores/settings'
import { useTabs, type Tab } from '@/stores/tabs'
import { useUi } from '@/stores/ui'
import { useVault } from '@/stores/vault'
import { useHistory } from '@/stores/history'

const props = defineProps<{ tab: Tab; active: boolean; /** Set when this terminal is a split pane of that tab. */ paneOf?: string; panes?: number; index?: number; zoomed?: boolean }>()
const emit = defineEmits<{ zoom: [] }>()
const settingsStore = useSettings()
const tabs = useTabs()
const ui = useUi()
const vault = useVault()
const history = useHistory()

const el = ref<HTMLDivElement>()
const searchInput = ref<HTMLInputElement>()
const searching = ref(false)
const searchText = ref('')
const gotData = ref(false)

let term: Terminal
let fit: FitAddon
let search: SearchAddon
let ro: ResizeObserver | undefined
const highlighter = new OutputHighlighter()

// ---------- command history ----------
// The command is read from the screen, not from keystrokes: that way arrow-up,
// tab completion and edits are handled, and passwords (never echoed) are never saved.
let lineStart: { marker: IMarker; col: number } | null = null

function markLineStart(): void {
  if (lineStart || term.buffer.active.type !== 'normal') return
  const marker = term.registerMarker(0)
  if (marker) lineStart = { marker, col: term.buffer.active.cursorX }
}

function readLine(row: number, col: number): string {
  const buf = term.buffer.active
  let text = buf.getLine(row)?.translateToString(true).slice(col) ?? ''
  for (let r = row + 1; buf.getLine(r)?.isWrapped; r++) text += buf.getLine(r)!.translateToString(true)
  return text.trim()
}

function captureLine(): void {
  const start = lineStart
  lineStart = null
  if (!start || !s.value.saveHistory || term.buffer.active.type !== 'normal') {
    start?.marker.dispose()
    return
  }
  // Read now (the command may clear the screen), then again shortly after in
  // case the server had not echoed the last keystrokes yet.
  const now = start.marker.line >= 0 ? readLine(start.marker.line, start.col) : ''
  setTimeout(() => {
    const row = start.marker.line
    const later = row >= 0 && term.buffer.active.type === 'normal' ? readLine(row, start.col) : ''
    start.marker.dispose()
    const cmd = later.length > now.length && later.startsWith(now) ? later : now || later
    if (cmd.length < 2 || cmd.length > 1000) return
    void history.add(cmd, props.tab.hostId, props.tab.title)
  }, 150)
}

function trackInput(d: string): void {
  if (d === '\r') return captureLine()
  if (d === '\x03' || d === '\x04') {
    // Ctrl+C / Ctrl+D: the line is abandoned
    lineStart?.marker.dispose()
    lineStart = null
    return
  }
  if (d.includes('\r')) {
    // pasted text with a newline: take the line up to it
    markLineStart()
    return captureLine()
  }
  markLineStart()
}

function insertCommand(cmd: string): void {
  term.paste(cmd)
  term.focus()
}

function runCommand(cmd: string): void {
  if (!isLive.value) return
  api.session.write(props.tab.sessionId, cmd.replace(/\r?\n/g, '\r') + '\r')
  term.focus()
}

// ---------- side panel (history, snippets, themes) ----------
// Open/closed and the chosen view are remembered for every terminal.
const PANEL_KEY = 'keyport.terminalPanel'
const panelState = ref<{ open: boolean; view: PanelView }>((() => {
  try {
    return { open: false, view: 'history', ...JSON.parse(localStorage.getItem(PANEL_KEY) || '{}') }
  } catch {
    return { open: false, view: 'history' as PanelView }
  }
})())
watch(panelState, (v) => localStorage.setItem(PANEL_KEY, JSON.stringify(v)), { deep: true })
window.addEventListener('storage', (e) => {
  if (e.key === PANEL_KEY && e.newValue) panelState.value = JSON.parse(e.newValue)
})
function togglePanel(view?: PanelView): void {
  const p = panelState.value
  if (view && (!p.open || p.view !== view)) panelState.value = { open: true, view }
  else panelState.value = { ...p, open: !p.open }
}

const offs: (() => void)[] = []

// ---------- automatic reconnect countdown ----------
const now = ref(Date.now())
let tick: ReturnType<typeof setInterval> | undefined
watch(
  () => props.tab.retry,
  (r) => {
    clearInterval(tick)
    tick = r ? setInterval(() => (now.value = Date.now()), 250) : undefined
    now.value = Date.now()
  },
  { immediate: true }
)
const retryIn = computed(() => (props.tab.retry ? Math.max(0, Math.ceil((props.tab.retry.at - now.value) / 1000)) : 0))
const hostOs = computed(() => vault.get<import('@shared/types').Host>(props.tab.hostId)?.os)

const theme = computed(() => themeById(settingsStore.settings.terminalTheme).theme)
const s = computed(() => settingsStore.settings)
const isLive = computed(() => props.tab.status === 'connected')

function options() {
  return {
    fontFamily: s.value.fontFamily,
    fontSize: s.value.fontSize,
    lineHeight: s.value.lineHeight,
    cursorStyle: s.value.cursorStyle,
    cursorBlink: s.value.cursorBlink,
    scrollback: s.value.scrollback,
    // xterm sizes its scrollbar from the overview ruler width (14px by default)
    overviewRuler: { width: 8 },
    theme: { ...theme.value, overviewRulerBorder: 'transparent' }
  }
}

function doFit(): void {
  if (!props.active || !el.value?.offsetParent) return
  try {
    fit.fit()
  } catch {
    /* not visible yet */
  }
}

function start(): void {
  gotData.value = false
  highlighter.reset()
  const { cols, rows } = term
  if (props.tab.kind === 'local') {
    void api.local.open(props.tab.sessionId, cols, rows)
  } else {
    void api.ssh.connect({
      sessionId: props.tab.sessionId,
      hostId: props.tab.hostId,
      cols,
      rows,
      password: props.tab.password,
      adhoc: props.tab.adhoc
    })
  }
}

function isAppShortcut(e: KeyboardEvent): boolean {
  const k = e.key.toLowerCase()
  if (e.ctrlKey && e.key === 'Tab') return true
  if (e.ctrlKey && e.shiftKey && ['t', 'w', 'c', 'v', 'f', 'k'].includes(k)) return true
  if (e.ctrlKey && (e.key === 'PageUp' || e.key === 'PageDown')) return true
  return false
}

async function paste(): Promise<void> {
  const text = await navigator.clipboard.readText()
  if (text) term.paste(text)
}

function copySelection(): void {
  if (term.hasSelection()) void navigator.clipboard.writeText(term.getSelection())
}

function openSearch(): void {
  searching.value = true
  void nextTick(() => searchInput.value?.select())
}

function closeSearch(): void {
  searching.value = false
  search.clearDecorations()
  term.focus()
}

const searchOpts = {
  decorations: { matchOverviewRuler: '#f5c776', activeMatchColorOverviewRuler: '#3ee3c8', matchBackground: '#f5c77655', activeMatchBackground: '#3ee3c899' }
}
function findNext(back = false): void {
  if (!searchText.value) return
  if (back) search.findPrevious(searchText.value, searchOpts)
  else search.findNext(searchText.value, searchOpts)
}

onMounted(async () => {
  term = new Terminal({ ...options(), allowProposedApi: true, macOptionIsMeta: true, rightClickSelectsWord: false, drawBoldTextInBrightColors: true })
  fit = new FitAddon()
  search = new SearchAddon()
  term.loadAddon(fit)
  term.loadAddon(search)
  term.loadAddon(new WebLinksAddon((e, uri) => (e.ctrlKey || e.metaKey) && api.openExternal(uri)))
  term.open(el.value!)

  term.attachCustomKeyEventHandler((e) => {
    if (e.type !== 'keydown') return true
    const k = e.key.toLowerCase()
    if (e.ctrlKey && e.shiftKey && k === 'c') {
      e.preventDefault()
      copySelection()
      return false
    }
    if (e.ctrlKey && e.shiftKey && k === 'v') {
      // Chromium also fires its own paste event for Ctrl+Shift+V, and xterm
      // would paste that too: stop it so the text goes in once.
      e.preventDefault()
      void paste()
      return false
    }
    if (e.ctrlKey && e.shiftKey && k === 'f') {
      openSearch()
      return false
    }
    return !isAppShortcut(e)
  })

  term.onData((d) => {
    if (isLive.value) {
      trackInput(d)
      api.session.write(props.tab.sessionId, d)
    }
    else if ((props.tab.status === 'closed' || props.tab.status === 'error') && d === '\r') tabs.reconnect(props.tab.id)
  })
  term.onResize(({ cols, rows }) => api.session.resize(props.tab.sessionId, cols, rows))
  term.onSelectionChange(() => {
    if (s.value.copyOnSelect) copySelection()
  })

  offs.push(
    api.on('session:data', (p: { sessionId: string; data: string }) => {
      if (p.sessionId !== props.tab.sessionId) return
      gotData.value = true
      term.write(s.value.highlightOutput ? highlighter.process(p.data) : p.data)
    })
  )

  ro = new ResizeObserver(() => doFit())
  ro.observe(el.value!)

  await nextTick()
  await document.fonts.ready
  doFit()
  start()
  term.focus()
})

onBeforeUnmount(() => {
  clearInterval(tick)
  offs.forEach((o) => o())
  ro?.disconnect()
  term?.dispose()
})

watch(
  () => props.active,
  async (a) => {
    if (!a) return
    await nextTick()
    doFit()
    term?.focus()
  }
)

watch(
  () => props.tab.sessionId,
  () => {
    term.write('\r\n\x1b[2m── reconnecting ──\x1b[0m\r\n')
    start()
  }
)

watch(
  () => props.tab.status,
  (st, prev) => {
    if (st === 'connected') {
      api.session.resize(props.tab.sessionId, term.cols, term.rows)
      term.focus()
    }
    if (st === 'closed' && prev === 'connected') {
      term.write(`\r\n\x1b[38;2;138;149;171m── ${props.tab.message ?? 'Session closed'} Press Enter to reconnect. ──\x1b[0m\r\n`)
    }
  }
)

watch(
  options,
  async (o) => {
    if (!term) return
    Object.assign(term.options, o)
    await nextTick()
    doFit()
  },
  { deep: true }
)

function onContextMenu(e: MouseEvent): void {
  e.preventDefault()
  if (term.hasSelection()) {
    copySelection()
    term.clearSelection()
    ui.toast('info', 'Copied')
  } else void paste()
}

function editHost(): void {
  tabs.activeId = 'vault'
  ui.section = 'hosts'
  ui.open({ kind: 'host', id: props.tab.hostId })
}
</script>

<template>
  <div class="flex h-full flex-col" :style="{ background: theme.background }">
    <!-- toolbar -->
    <div class="flex h-10 shrink-0 items-center gap-2 border-b border-ink-700/60 bg-ink-900/80 px-3 backdrop-blur">
      <HostAvatar :label="tab.title" :color="tab.color" size="sm" :icon="tab.kind !== 'local'" :os="hostOs" />
      <div class="min-w-0 leading-tight">
        <p class="truncate text-[12px] font-semibold text-ink-100">{{ tab.title }}<span v-if="index" class="ml-1.5 font-normal text-ink-500">#{{ index }}</span></p>
        <p class="truncate text-[10.5px] text-ink-400">{{ tab.subtitle }}</p>
      </div>
      <div class="flex-1" />

      <div v-if="searching" class="flex items-center gap-1 rounded-lg border border-ink-600 bg-ink-850 pr-1 pl-2.5">
        <Search class="size-3.5 text-ink-400" />
        <input
          ref="searchInput"
          v-model="searchText"
          class="h-7 w-44 bg-transparent text-[12px] text-ink-100 outline-none placeholder:text-ink-500"
          placeholder="Find in terminal"
          @keydown.enter.exact="findNext()"
          @keydown.shift.enter="findNext(true)"
          @keydown.esc="closeSearch"
          @input="findNext()"
        />
        <button class="icon-btn size-6" title="Previous (Shift+Enter)" @click="findNext(true)"><ChevronUp class="size-3.5" /></button>
        <button class="icon-btn size-6" title="Next (Enter)" @click="findNext()"><ChevronDown class="size-3.5" /></button>
        <button class="icon-btn size-6" @click="closeSearch"><X class="size-3.5" /></button>
      </div>
      <button v-else class="icon-btn size-7" title="Find (Ctrl+Shift+F)" @click="openSearch"><Search class="size-4" /></button>

      <button v-if="!paneOf" class="btn-ghost h-7 px-2 text-[12px]" :class="{ 'bg-brand-500/15 text-brand-300': panelState.open && panelState.view === 'history' }" title="Command history on this host" @click="togglePanel('history')"><History class="size-4" /><span v-if="!panes">History</span></button>
      <button v-if="!paneOf" class="btn-ghost h-7 px-2 text-[12px]" :class="{ 'bg-brand-500/15 text-brand-300': panelState.open && panelState.view === 'snippets' }" title="Snippets" @click="togglePanel('snippets')"><SquareCode class="size-4" /><span v-if="!panes">Snippets</span></button>
      <button v-if="tab.kind === 'ssh' && tab.hostId" class="btn-ghost h-7 px-2 text-[12px]" title="Open SFTP for this host" @click="tabs.openHost(tab.hostId, 'sftp')">
        <FolderOpen class="size-4" /><span v-if="!panes && !paneOf">SFTP</span>
      </button>
      <button v-if="tab.kind !== 'local'" class="icon-btn size-7" title="Reconnect" @click="tabs.reconnect(tab.id)"><RotateCw class="size-3.5" /></button>
      <div class="mx-0.5 h-4 w-px bg-ink-700" />
      <button class="icon-btn size-7" title="Split right" @click="tabs.split(tab.id, 'row')"><Columns2 class="size-4" /></button>
      <button class="icon-btn size-7" title="Split down" @click="tabs.split(tab.id, 'col')"><Rows2 class="size-4" /></button>
      <button v-if="panes" class="icon-btn size-7" :title="zoomed ? 'Restore split' : 'Maximize pane'" @click="emit('zoom')"><component :is="zoomed ? Minimize2 : Maximize2" class="size-4" /></button>
      <button v-if="!paneOf" class="icon-btn size-7" :class="{ 'text-brand-300': panelState.open }" title="Side panel" @click="togglePanel()"><PanelRight class="size-4" /></button>
      <button v-else class="icon-btn size-7 hover:text-rose-300" title="Close pane" @click="tabs.closePane(paneOf, tab.id)"><X class="size-4" /></button>
    </div>

    <div class="flex min-h-0 flex-1">
    <!-- terminal -->
    <div class="relative min-w-0 flex-1">
      <div class="absolute inset-0 pt-2.5 pb-1 pl-3.5">
        <div ref="el" class="h-full w-full" @contextmenu="onContextMenu" />
      </div>

      <Transition enter-active-class="transition duration-200" enter-from-class="opacity-0" leave-active-class="transition duration-300" leave-to-class="opacity-0">
        <div v-if="tab.status === 'connecting' && !gotData && tab.kind !== 'local'" class="absolute inset-0 flex items-center justify-center bg-ink-900/70 backdrop-blur-sm">
          <div class="flex flex-col items-center">
            <div class="relative">
              <div class="absolute -inset-3 animate-ping rounded-2xl opacity-30" :style="{ background: tab.color }" />
              <HostAvatar :label="tab.title" :color="tab.color" size="lg" icon :os="hostOs" />
            </div>
            <p class="mt-6 text-[14px] font-semibold text-ink-100">Connecting to {{ tab.title }}</p>
            <p class="mt-1 text-xs text-ink-400">{{ tab.subtitle }}</p>
            <div class="mt-5 h-1 w-48 overflow-hidden rounded-full bg-ink-700">
              <div class="h-full w-1/3 animate-[loading_1.2s_ease-in-out_infinite] rounded-full bg-brand-400" />
            </div>
          </div>
        </div>
      </Transition>

      <div v-if="tab.status === 'error' && (!gotData || tab.retry)" class="absolute inset-0 flex items-center justify-center bg-ink-900/80 p-6 backdrop-blur-sm">
        <div class="w-full max-w-md animate-pop rounded-2xl border border-ink-600 bg-ink-800 p-6 text-center shadow-2xl">
          <div class="mx-auto flex size-12 items-center justify-center rounded-full bg-rose-500/15"><TriangleAlert class="size-6 text-rose-400" /></div>
          <p class="mt-4 text-[15px] font-semibold text-ink-100">Could not connect to {{ tab.title }}</p>
          <p class="mt-1.5 text-[13px] leading-relaxed break-words text-ink-300">{{ tab.message }}</p>
          <div v-if="tab.retry" class="mt-5 rounded-xl border border-ink-600 bg-ink-850 px-4 py-3">
            <p class="text-[13px] text-ink-200">
              Trying again in <b class="text-brand-300 tabular-nums">{{ retryIn }}s</b>&nbsp;<span class="text-ink-400">(attempt {{ tab.retry.attempt }} of {{ tab.retry.max }})</span>
            </p>
            <div class="mx-auto mt-2.5 h-1 w-40 overflow-hidden rounded-full bg-ink-700">
              <div class="h-full rounded-full bg-brand-400 transition-[width] duration-300 ease-linear" :style="{ width: `${Math.min(100, Math.max(0, 100 - ((tab.retry.at - now) / tab.retry.delay) * 100))}%` }" />
            </div>
          </div>
          <div class="mt-6 flex justify-center gap-2">
            <button v-if="tab.retry" class="btn-ghost" @click="tabs.stopRetry(tab.id)">Stop trying</button>
            <button v-else-if="paneOf" class="btn-ghost" @click="tabs.closePane(paneOf, tab.id)">Close pane</button>
            <button v-else class="btn-ghost" @click="tabs.close(tab.id, true)">Close</button>
            <button v-if="tab.hostId" class="btn-secondary" @click="editHost"><Pencil class="size-3.5" /> Edit host</button>
            <button class="btn-primary" @click="tabs.reconnect(tab.id)"><RotateCw class="size-3.5" /> {{ tab.retry ? 'Retry now' : 'Retry' }}</button>
          </div>
        </div>
      </div>
    </div>
    <TerminalPanel
      v-if="panelState.open && !paneOf"
      v-model:view="panelState.view"
      :host-id="tab.hostId"
      :live="isLive"
      @close="panelState.open = false"
      @insert="insertCommand"
      @run="runCommand"
    />
    </div>
  </div>
</template>

<style>
@keyframes loading {
  0% { transform: translateX(-100%); }
  100% { transform: translateX(300%); }
}
</style>
