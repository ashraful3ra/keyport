<script setup lang="ts">
import Sidebar from '@/components/Sidebar.vue'
import HostsView from './HostsView.vue'
import KeychainView from './KeychainView.vue'
import SnippetsView from './SnippetsView.vue'
import HistoryView from './HistoryView.vue'
import ForwardsView from './ForwardsView.vue'
import KnownHostsView from './KnownHostsView.vue'
import SettingsView from './SettingsView.vue'
import AboutView from './AboutView.vue'
import { useUi } from '@/stores/ui'

const ui = useUi()
const views = {
  hosts: HostsView,
  keychain: KeychainView,
  snippets: SnippetsView,
  history: HistoryView,
  forwards: ForwardsView,
  knownhosts: KnownHostsView,
  settings: SettingsView,
  about: AboutView
}
</script>

<template>
  <div class="flex h-full">
    <Sidebar />
    <main class="min-w-0 flex-1 bg-ink-850">
      <Transition mode="out-in" enter-active-class="transition duration-150 ease-out" enter-from-class="opacity-0 translate-y-1" leave-active-class="transition duration-75" leave-to-class="opacity-0">
        <KeepAlive :include="['HostsView']">
          <component :is="views[ui.section]" :key="ui.section" />
        </KeepAlive>
      </Transition>
    </main>
  </div>
</template>
