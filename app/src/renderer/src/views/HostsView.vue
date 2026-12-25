<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import {
  ChevronRight, Copy, CornerDownLeft, Download, FolderOpen, Folder, Layers, Pencil, Plus, Search, Server,
  TerminalSquare, Trash2, EllipsisVertical, Zap
} from 'lucide-vue-next'
import HostAvatar from '@/components/HostAvatar.vue'
import EmptyState from '@/components/EmptyState.vue'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { useTabs } from '@/stores/tabs'
import { api } from '@/lib/api'
import { colorFor, parseQuickConnect, timeAgo } from '@/lib/util'
import type { Group, Host } from '@shared/types'

const vault = useVault()
const ui = useUi()
const tabs = useTabs()
const query = ref('')
const searchEl = ref<HTMLInputElement>()

const currentGroup = computed(() => vault.get<Group>(ui.groupFilter))
const q = computed(() => query.value.trim().toLowerCase())
const quick = computed(() => parseQuickConnect(query.value))

function matches(h: Host): boolean {
  if (!q.value) return true
  return [h.label, h.address, h.username, ...(h.tags ?? [])].some((s) => s?.toLowerCase().includes(q.value))
}

const groups = computed(() =>
  q.value || ui.groupFilter
    ? []
    : [...vault.groups].sort((a, b) => a.name.localeCompare(b.name))
)

const hosts = computed(() =>
  vault.hosts
    .filter((h) => (q.value ? true : ui.groupFilter ? h.groupId === ui.groupFilter : !h.groupId || !vault.get(h.groupId)))
    .filter(matches)
    .sort((a, b) => (a.label || a.address).localeCompare(b.label || b.address))
)

const recent = computed(() =>
  q.value || ui.groupFilter
    ? []
    : vault.hosts.filter((h) => h.lastConnectedAt).sort((a, b) => b.lastConnectedAt! - a.lastConnectedAt!).slice(0, 4)
)

const countIn = (g: Group) => vault.hosts.filter((h) => h.groupId === g.id).length

function onEnter(): void {
  if (hosts.value.length === 1 && q.value) return void tabs.openHost(hosts.value[0].id)
  if (quick.value) void tabs.quickConnect(quick.value)
}

function hostMenu(h: Host): (MenuItem | 'divider')[] {
  return [
    { label: 'Connect via SSH', icon: TerminalSquare, hint: 'Click', action: () => tabs.openHost(h.id) },
    { label: 'Connect via SFTP', icon: FolderOpen, action: () => tabs.openHost(h.id, 'sftp') },
    'divider',
    { label: 'Edit host', icon: Pencil, action: () => ui.open({ kind: 'host', id: h.id }) },
    { label: 'Duplicate', icon: Copy, action: () => duplicate(h) },
    ...moveItems(h),
    'divider',
    { label: 'Delete', icon: Trash2, danger: true, action: () => removeHost(h) }
  ]
}

/** "Move to …" entries: one per group, plus taking it out of its group. */
function moveItems(h: Host): MenuItem[] {
  const items: MenuItem[] = vault.groups
    .filter((g) => g.id !== h.groupId)
    .sort((a, b) => a.name.localeCompare(b.name))
    .slice(0, 8)
    .map((g) => ({ label: `Move to ${g.name}`, icon: Folder, action: () => moveTo(h, g.id) }))
  if (h.groupId && vault.get(h.groupId)) items.push({ label: 'Remove from group', icon: FolderOpen, action: () => moveTo(h, null) })
  return items
}

async function moveTo(h: Host, groupId: string | null): Promise<void> {
  await vault.save<Host>({ type: 'host', id: h.id, groupId })
  const g = groupId ? vault.get<Group>(groupId) : null
  ui.toast('success', g ? `Moved to ${g.name}` : 'Removed from group', h.label || h.address)
}

function groupMenu(g: Group): (MenuItem | 'divider')[] {
  return [
    { label: 'Open', icon: FolderOpen, action: () => (ui.groupFilter = g.id) },
    { label: 'Edit', icon: Pencil, action: () => ui.open({ kind: 'group', id: g.id }) },
    'divider',
    { label: 'Delete group', icon: Trash2, danger: true, action: () => removeGroup(g) }
  ]
}

async function duplicate(h: Host): Promise<void> {
  const { id: _id, createdAt: _c, updatedAt: _u, lastConnectedAt: _l, ...rest } = h
  const copy = await vault.save<Host>({ ...rest, label: `${h.label || h.address} copy` })
  ui.open({ kind: 'host', id: copy.id })
}

async function removeHost(h: Host): Promise<void> {
  if (await ui.confirm(`Delete ${h.label || h.address}?`, 'Its port forwarding rules will be deleted too.')) {
    await vault.remove(h.id)
    ui.toast('success', 'Host deleted')
  }
}

async function removeGroup(g: Group): Promise<void> {
  if (await ui.confirm(`Delete group ${g.name}?`, 'Hosts inside it are kept and moved out of the group.')) {
    await vault.remove(g.id)
  }
}

async function importConfig(): Promise<void> {
  try {
    const n = await api.importSshConfig()
    await vault.load()
    ui.toast(n ? 'success' : 'info', n ? `Imported ${n} host${n > 1 ? 's' : ''}` : 'Nothing new to import', n ? 'From ~/.ssh/config' : 'No new hosts found in ~/.ssh/config')
  } catch (e) {
    ui.toast('error', 'Import failed', (e as Error).message)
  }
}

function newHost(): void {
  ui.open({ kind: 'host', preset: ui.groupFilter ? { groupId: ui.groupFilter } : undefined })
}

function onKey(e: KeyboardEvent): void {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k' && tabs.activeId === 'vault') {
    e.preventDefault()
    searchEl.value?.focus()
    searchEl.value?.select()
  }
}
onMounted(() => window.addEventListener('keydown', onKey))
onBeforeUnmount(() => window.removeEventListener('keydown', onKey))
</script>

<template>
  <div class="flex h-full flex-col">
    <!-- search / quick connect -->
    <div class="border-b border-ink-700/80 px-8 pt-6 pb-5">
      <div class="relative">
        <Search class="pointer-events-none absolute top-1/2 left-4 size-[18px] -translate-y-1/2 text-ink-400" />
        <input
          ref="searchEl"
          v-model="query"
          class="h-12 w-full rounded-xl border border-ink-600 bg-ink-850 pr-28 pl-11 text-[14px] text-ink-100 shadow-inner transition outline-none placeholder:text-ink-400 hover:border-ink-500 focus:border-brand-500 focus:ring-4 focus:ring-brand-500/12"
          placeholder="Search hosts, or type user@hostname:port to connect"
          spellcheck="false"
          @keydown.enter="onEnter"
          @keydown.esc="query = ''"
        />
        <div class="absolute top-1/2 right-3 flex -translate-y-1/2 items-center gap-2">
          <span v-if="quick && !hosts.length" class="flex items-center gap-1.5 rounded-md bg-brand-500/15 px-2 py-1 text-[11px] font-medium text-brand-300">
            <CornerDownLeft class="size-3" /> Connect
          </span>
          <span v-else class="kbd">Ctrl K</span>
        </div>
      </div>

      <div class="mt-4 flex flex-wrap items-center gap-2">
        <button class="btn-primary" @click="newHost"><Plus class="size-4" /> New Host</button>
        <button class="btn-secondary" @click="ui.open({ kind: 'group' })"><Layers class="size-4" /> New Group</button>
        <button class="btn-secondary" @click="tabs.openLocal()"><TerminalSquare class="size-4" /> Terminal</button>
        <button class="btn-ghost ml-auto" title="Import hosts from ~/.ssh/config" @click="importConfig"><Download class="size-4" /> Import ~/.ssh/config</button>
      </div>
    </div>

    <div class="flex-1 overflow-y-auto px-8 py-6">
      <!-- breadcrumb -->
      <div v-if="currentGroup" class="mb-5 flex items-center gap-2 text-[13px]">
        <button class="text-ink-400 transition-colors hover:text-ink-100" @click="ui.groupFilter = null">All hosts</button>
        <ChevronRight class="size-4 text-ink-500" />
        <span class="font-semibold text-ink-100">{{ currentGroup.name }}</span>
        <button class="icon-btn ml-1 size-7" title="Edit group" @click="ui.open({ kind: 'group', id: currentGroup.id })"><Pencil class="size-3.5" /></button>
      </div>

      <EmptyState
        v-if="!vault.hosts.length && !vault.groups.length"
        :icon="Server"
        title="Add your first server"
        text="Save hosts once and connect with one click. Passwords and keys stay encrypted on this computer."
      >
        <button class="btn-primary" @click="newHost"><Plus class="size-4" /> New Host</button>
        <button class="btn-secondary" @click="importConfig"><Download class="size-4" /> Import ~/.ssh/config</button>
      </EmptyState>

      <template v-else>
        <!-- recent -->
        <section v-if="recent.length" class="mb-8">
          <h3 class="section-title mb-3 flex items-center gap-1.5"><Zap class="size-3.5" /> Recent</h3>
          <div class="grid grid-cols-[repeat(auto-fill,minmax(210px,1fr))] gap-2.5">
            <button
              v-for="h in recent"
              :key="h.id"
              class="flex items-center gap-3 rounded-xl border border-ink-700 bg-ink-800/60 px-3 py-2.5 text-left transition hover:border-ink-500 hover:bg-ink-750"
              @click="tabs.openHost(h.id)"
            >
              <HostAvatar :label="h.label || h.address" :color="colorFor(h.id, h.color)" size="sm" icon :os="h.os" />
              <div class="min-w-0">
                <p class="truncate text-[13px] font-medium text-ink-100">{{ h.label || h.address }}</p>
                <p class="text-[11px] text-ink-400">{{ timeAgo(h.lastConnectedAt) }}</p>
              </div>
            </button>
          </div>
        </section>

        <!-- groups -->
        <section v-if="groups.length" class="mb-8">
          <h3 class="section-title mb-3">Groups</h3>
          <div class="grid grid-cols-[repeat(auto-fill,minmax(240px,1fr))] gap-3">
            <Menu v-for="g in groups" :key="g.id" :items="groupMenu(g)">
              <template #default="{ show }">
                <div
                  class="group flex cursor-pointer items-center gap-3.5 rounded-xl border border-ink-700 bg-ink-800 p-3.5 transition hover:-translate-y-px hover:border-ink-500 hover:bg-ink-750 hover:shadow-lg hover:shadow-black/20"
                  @click="ui.groupFilter = g.id"
                  @contextmenu="show"
                >
                  <div class="flex size-10 items-center justify-center rounded-lg" :style="{ background: (g.color ?? '#5b6882') + '26' }">
                    <Folder class="size-5" :style="{ color: g.color ?? '#8a95ab' }" fill="currentColor" fill-opacity=".25" />
                  </div>
                  <div class="min-w-0 flex-1">
                    <p class="truncate font-semibold text-ink-100">{{ g.name }}</p>
                    <p class="text-xs text-ink-400">{{ countIn(g) }} host{{ countIn(g) === 1 ? '' : 's' }}</p>
                  </div>
                  <button class="icon-btn size-7 opacity-0 group-hover:opacity-100" @click.stop="show"><EllipsisVertical class="size-4" /></button>
                </div>
              </template>
            </Menu>
          </div>
        </section>

        <!-- hosts -->
        <section>
          <h3 class="section-title mb-3">{{ q ? `Results (${hosts.length})` : 'Hosts' }}</h3>
          <div v-if="hosts.length" class="grid grid-cols-[repeat(auto-fill,minmax(240px,1fr))] gap-3">
            <Menu v-for="h in hosts" :key="h.id" :items="hostMenu(h)">
              <template #default="{ show }">
                <div
                  class="group relative flex cursor-pointer items-center gap-3.5 rounded-xl border border-ink-700 bg-ink-800 p-3.5 transition select-none hover:-translate-y-px hover:border-ink-500 hover:bg-ink-750 hover:shadow-lg hover:shadow-black/20 active:translate-y-0"
                  role="button"
                  tabindex="0"
                  :title="`Connect to ${h.label || h.address}`"
                  @click="tabs.openHost(h.id)"
                  @keydown.enter="tabs.openHost(h.id)"
                  @contextmenu="show"
                >
                  <HostAvatar :label="h.label || h.address" :color="colorFor(h.id, h.color)" icon :os="h.os" />
                  <div class="min-w-0 flex-1">
                    <p class="truncate font-semibold text-ink-100">{{ h.label || h.address }}</p>
                    <p class="truncate text-xs text-ink-400">ssh, {{ h.username }}<span v-if="h.port !== 22">, :{{ h.port }}</span></p>
                    <div v-if="h.tags?.length" class="mt-1.5 flex gap-1 overflow-hidden">
                      <span v-for="t in h.tags.slice(0, 3)" :key="t" class="chip">{{ t }}</span>
                    </div>
                  </div>
                  <button class="icon-btn size-8 shrink-0 opacity-0 transition group-hover:opacity-100 focus-visible:opacity-100" title="More" @click.stop="show"><EllipsisVertical class="size-4" /></button>
                </div>
              </template>
            </Menu>
          </div>
          <div v-else class="rounded-xl border border-dashed border-ink-600 px-6 py-10 text-center">
            <p class="text-[13px] text-ink-300">
              <template v-if="q && quick">No saved host matches. Press <span class="kbd">Enter</span> to connect to <b class="text-ink-100">{{ query.trim() }}</b>.</template>
              <template v-else-if="q">No hosts match "{{ query }}".</template>
              <template v-else>No hosts here yet.</template>
            </p>
            <button v-if="!q" class="btn-secondary mt-4" @click="newHost"><Plus class="size-4" /> New Host</button>
          </div>
        </section>
      </template>
    </div>
  </div>
</template>
