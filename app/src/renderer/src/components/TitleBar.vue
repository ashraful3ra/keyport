<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { ArrowDownCircle, FolderOpen, LayoutGrid, LoaderCircle, Minus, Plus, Square, Copy, TerminalSquare, X } from 'lucide-vue-next'
import Logo from './Logo.vue'
import { api } from '@/lib/api'
import { useTabs } from '@/stores/tabs'
import { useUpdates } from '@/stores/updates'

const tabs = useTabs()
const updates = useUpdates()
const maximized = ref(false)

onMounted(async () => {
  maximized.value = await api.isMaximized()
  api.on('win:maximized', (v: boolean) => (maximized.value = v))
})

const win = () => api.win()

function onMiddle(e: MouseEvent, id: string): void {
  if (e.button === 1) void tabs.close(id)
}
</script>

<template>
  <header class="drag flex h-11 shrink-0 items-center gap-2 border-b border-ink-700/80 bg-ink-950 pl-3" @dblclick.self="win().toggleMaximize()">
    <div class="flex h-full items-center gap-2 pr-2" @dblclick="win().toggleMaximize()">
      <Logo :size="22" />
      <span class="text-[13px] font-semibold tracking-tight text-ink-100">KeyPort</span>
    </div>

    <!-- Tabs only take the width they need. The scroll container is no-drag
         because Chromium ignores drag regions inside scrolling elements. -->
    <nav class="no-drag flex min-w-0 items-center gap-1 overflow-x-auto py-1.5 [scrollbar-width:none]">
      <button
        class="flex h-8 shrink-0 items-center gap-2 rounded-lg px-3 text-[13px] font-medium transition-colors"
        :class="tabs.activeId === 'vault' ? 'bg-ink-700 text-ink-100' : 'text-ink-300 hover:bg-ink-800 hover:text-ink-100'"
        @click="tabs.activeId = 'vault'"
      >
        <LayoutGrid class="size-4" /> Vault
      </button>

      <div v-if="tabs.tabs.length" class="mx-1 h-5 w-px shrink-0 bg-ink-700" />

      <button
        v-for="t in tabs.tabs"
        :key="t.id"
        class="group relative flex h-8 max-w-52 min-w-0 shrink-0 items-center gap-2 rounded-lg pr-1.5 pl-3 text-[13px] transition-colors"
        :class="tabs.activeId === t.id ? 'bg-ink-700 text-ink-100' : 'text-ink-300 hover:bg-ink-800 hover:text-ink-100'"
        :title="t.subtitle"
        @click="tabs.activeId = t.id"
        @mousedown="onMiddle($event, t.id)"
      >
        <span v-if="tabs.activeId === t.id" class="absolute inset-x-3 -bottom-1.5 h-0.5 rounded-full" :style="{ background: t.color }" />
        <LoaderCircle v-if="t.status === 'connecting'" class="size-3.5 shrink-0 animate-spin text-ink-300" />
        <span
          v-else
          class="size-2 shrink-0 rounded-full"
          :class="{ 'bg-emerald-400 shadow-[0_0_8px] shadow-emerald-400/60': t.status === 'connected', 'bg-rose-400': t.status === 'error', 'bg-ink-500': t.status === 'closed' }"
        />
        <FolderOpen v-if="t.kind === 'sftp'" class="size-3.5 shrink-0 text-ink-400" />
        <TerminalSquare v-else-if="t.kind === 'local'" class="size-3.5 shrink-0 text-ink-400" />
        <span class="truncate">{{ t.title }}</span>
        <span v-if="t.panes?.length" class="shrink-0 rounded-md bg-brand-500/15 px-1.5 text-[10.5px] font-semibold text-brand-300" :title="`${t.panes.length + 1} panes`">{{ t.panes.length + 1 }}</span>
        <span
          class="ml-0.5 flex size-5 shrink-0 items-center justify-center rounded-md text-ink-400 opacity-0 transition hover:bg-ink-600 hover:text-ink-100 group-hover:opacity-100"
          :class="{ 'opacity-100': tabs.activeId === t.id }"
          title="Close (Ctrl+Shift+W)"
          @click.stop="tabs.close(t.id)"
        >
          <X class="size-3.5" />
        </span>
      </button>

      <button class="icon-btn size-7 shrink-0" title="New local terminal (Ctrl+Shift+T)" @click="tabs.openLocal()">
        <Plus class="size-4" />
      </button>
    </nav>

    <!-- Empty title bar space: drag to move, double-click to maximize -->
    <div class="drag h-full min-w-20 flex-1" @dblclick="win().toggleMaximize()" />

    <button
      v-if="updates.badge"
      class="no-drag mr-1 flex h-7 shrink-0 items-center gap-1.5 rounded-full border border-brand-500/40 bg-brand-500/15 pr-3 pl-2 text-[12px] font-medium text-brand-200 transition hover:bg-brand-500/25"
      :title="`KeyPort ${updates.info?.version} is available`"
      @click="updates.open = true"
    >
      <ArrowDownCircle class="size-4 text-brand-300" /> Update
      <span class="relative flex size-1.5"><span class="absolute inset-0 animate-ping rounded-full bg-brand-300" /><span class="size-1.5 rounded-full bg-brand-300" /></span>
    </button>

    <div class="no-drag flex h-full items-center">
      <button class="flex h-full w-11 items-center justify-center text-ink-300 transition-colors hover:bg-ink-800 hover:text-ink-100" title="Minimize" @click="win().minimize()">
        <Minus class="size-4" />
      </button>
      <button class="flex h-full w-11 items-center justify-center text-ink-300 transition-colors hover:bg-ink-800 hover:text-ink-100" :title="maximized ? 'Restore' : 'Maximize'" @click="win().toggleMaximize()">
        <Copy v-if="maximized" class="size-3.5 -scale-x-100" />
        <Square v-else class="size-3.5" />
      </button>
      <button class="flex h-full w-12 items-center justify-center text-ink-300 transition-colors hover:bg-rose-500 hover:text-white" title="Close" @click="win().close()">
        <X class="size-4" />
      </button>
    </div>
  </header>
</template>
