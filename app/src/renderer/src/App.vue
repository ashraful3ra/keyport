<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import TitleBar from '@/components/TitleBar.vue'
import AppDialog from '@/components/AppDialog.vue'
import HostKeyDialog from '@/components/HostKeyDialog.vue'
import Toasts from '@/components/Toasts.vue'
import UpdateDialog from '@/components/UpdateDialog.vue'
import Logo from '@/components/Logo.vue'
import VaultView from '@/views/VaultView.vue'
import TerminalTab from '@/views/TerminalTab.vue'
import SftpTab from '@/views/SftpTab.vue'
import HostEditor from '@/views/editors/HostEditor.vue'
import GroupEditor from '@/views/editors/GroupEditor.vue'
import KeyEditor from '@/views/editors/KeyEditor.vue'
import SnippetEditor from '@/views/editors/SnippetEditor.vue'
import ForwardEditor from '@/views/editors/ForwardEditor.vue'
import { useVault } from '@/stores/vault'
import { useHistory } from '@/stores/history'
import { useSettings } from '@/stores/settings'
import { useTabs } from '@/stores/tabs'
import { useUi } from '@/stores/ui'
import { useUpdates } from '@/stores/updates'
import { useSync } from '@/stores/sync'

const vault = useVault()
const history = useHistory()
const settings = useSettings()
const tabs = useTabs()
const ui = useUi()
const updates = useUpdates()
const syncStore = useSync()
const ready = ref(false)

function onKey(e: KeyboardEvent): void {
  const k = e.key.toLowerCase()
  if (e.ctrlKey && e.key === 'Tab') {
    e.preventDefault()
    tabs.cycle(e.shiftKey ? -1 : 1)
  } else if (e.ctrlKey && e.key === 'PageDown') {
    e.preventDefault()
    tabs.cycle(1)
  } else if (e.ctrlKey && e.key === 'PageUp') {
    e.preventDefault()
    tabs.cycle(-1)
  } else if (e.ctrlKey && e.shiftKey && k === 't') {
    e.preventDefault()
    tabs.openLocal()
  } else if (e.ctrlKey && e.shiftKey && k === 'w') {
    e.preventDefault()
    if (tabs.active) void tabs.close(tabs.active.id)
  } else if (e.ctrlKey && e.shiftKey && k === 'k') {
    e.preventDefault()
    tabs.activeId = 'vault'
    ui.section = 'hosts'
  } else if (e.ctrlKey && !e.shiftKey && k === 'n' && tabs.activeId === 'vault') {
    e.preventDefault()
    ui.open({ kind: 'host' })
  }
}

onMounted(async () => {
  await Promise.all([vault.load(), settings.load(), history.load(), updates.init(), syncStore.init()])
  ready.value = true
  window.addEventListener('keydown', onKey)
})
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))

const closeDrawer = () => (ui.drawer = null)
</script>

<template>
  <div class="flex h-full flex-col">
    <TitleBar />
    <div class="relative min-h-0 flex-1">
      <div v-if="!ready" class="flex h-full items-center justify-center">
        <Logo :size="56" class="animate-pulse" />
      </div>
      <template v-else>
        <VaultView v-show="tabs.activeId === 'vault'" class="absolute inset-0" />
        <div v-for="t in tabs.tabs" v-show="tabs.activeId === t.id" :key="t.id" class="absolute inset-0">
          <SftpTab v-if="t.kind === 'sftp'" :tab="t" :active="tabs.activeId === t.id" />
          <!-- one terminal fills the tab; once split, each pane is a card and the focused one is outlined -->
          <div v-else class="flex h-full" :class="[t.splitDir === 'col' ? 'flex-col' : 'flex-row', t.panes?.length ? 'gap-2 bg-ink-950 p-2' : '']">
            <div
              v-for="(p, i) in [t, ...(t.panes ?? [])]"
              v-show="!t.zoomId || t.zoomId === p.id"
              :key="p.id"
              class="min-h-0 min-w-0 flex-1"
              :class="t.panes?.length ? ['overflow-hidden rounded-xl border transition-colors', (t.focusId ?? t.id) === p.id ? 'border-brand-500/70 shadow-[0_0_0_1px] shadow-brand-500/20' : 'border-ink-700'] : ''"
              @focusin="t.focusId = p.id"
              @mousedown="t.focusId = p.id"
            >
              <TerminalTab
                :tab="p"
                :active="tabs.activeId === t.id && (!t.zoomId || t.zoomId === p.id)"
                :pane-of="i ? t.id : undefined"
                :panes="t.panes?.length ?? 0"
                :index="t.panes?.length ? i + 1 : 0"
                :zoomed="t.zoomId === p.id"
                @zoom="tabs.toggleZoom(t.id, p.id)"
              />
            </div>
          </div>
        </div>

        <template v-if="ui.drawer">
          <HostEditor v-if="ui.drawer.kind === 'host'" :id="ui.drawer.id" :key="'h' + ui.drawer.id" :preset="ui.drawer.preset" @close="closeDrawer" />
          <GroupEditor v-else-if="ui.drawer.kind === 'group'" :id="ui.drawer.id" :key="'g' + ui.drawer.id" @close="closeDrawer" />
          <KeyEditor v-else-if="ui.drawer.kind === 'key'" :id="ui.drawer.id" :key="'k' + ui.drawer.id" @close="closeDrawer" />
          <SnippetEditor v-else-if="ui.drawer.kind === 'snippet'" :id="ui.drawer.id" :key="'s' + ui.drawer.id" @close="closeDrawer" />
          <ForwardEditor v-else-if="ui.drawer.kind === 'forward'" :id="ui.drawer.id" :key="'f' + ui.drawer.id" @close="closeDrawer" />
        </template>
      </template>
    </div>
    <AppDialog />
    <HostKeyDialog />
    <UpdateDialog />
    <Toasts />
  </div>
</template>
