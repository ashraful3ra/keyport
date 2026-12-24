<script setup lang="ts">
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import {
  ArrowUp, ChevronRight, Copy, Download, Eye, EyeOff, File, FileText, Folder, FolderOpen, FolderPlus, House,
  Link, LoaderCircle, Pencil, RefreshCw, RotateCw, Trash2, TriangleAlert, Upload, X, CircleCheck, CircleAlert
} from 'lucide-vue-next'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { api } from '@/lib/api'
import { formatBytes } from '@/lib/util'
import { useTabs, type Tab } from '@/stores/tabs'
import { useUi } from '@/stores/ui'
import type { SftpEntry, TransferProgress } from '@shared/types'

const props = defineProps<{ tab: Tab; active: boolean }>()
const tabs = useTabs()
const ui = useUi()

const home = ref('/')
const cwd = ref('/')
const entries = ref<SftpEntry[]>([])
const loading = ref(false)
const listError = ref('')
const showHidden = ref(false)
const selected = ref<string | null>(null)
const dragging = ref(false)
const editingPath = ref(false)
const pathInput = ref('')
const pathEl = ref<HTMLInputElement>()
const transfers = ref<Record<string, TransferProgress>>({})
let off: (() => void) | undefined

const sid = () => props.tab.sessionId
const visible = computed(() => entries.value.filter((e) => e.name !== '.' && e.name !== '..' && (showHidden.value || !e.name.startsWith('.'))))
const crumbs = computed(() => {
  const parts = cwd.value.split('/').filter(Boolean)
  return parts.map((name, i) => ({ name, path: '/' + parts.slice(0, i + 1).join('/') }))
})
const transferList = computed(() => Object.values(transfers.value))
const activeTransfers = computed(() => transferList.value.filter((t) => !t.done).length)

async function connect(): Promise<void> {
  try {
    home.value = await api.sftp.open({ sessionId: sid(), hostId: props.tab.hostId, cols: 80, rows: 24, password: props.tab.password, adhoc: props.tab.adhoc })
    await cd(home.value)
  } catch {
    /* status event shows the error */
  }
}

async function cd(path: string): Promise<void> {
  loading.value = true
  listError.value = ''
  try {
    entries.value = await api.sftp.list(sid(), path)
    cwd.value = path
    selected.value = null
  } catch (e) {
    listError.value = (e as Error).message
  } finally {
    loading.value = false
  }
}

const refresh = () => cd(cwd.value)
const up = () => cwd.value !== '/' && cd(cwd.value.replace(/\/[^/]+\/?$/, '') || '/')

async function open(e: SftpEntry): Promise<void> {
  if (e.isDir || (e.isLink && (await api.sftp.isDir(sid(), e.path).catch(() => false)))) return cd(e.path)
  return download(e)
}

async function download(e: SftpEntry): Promise<void> {
  try {
    await api.sftp.download(sid(), e.path, e.name, e.size)
  } catch (err) {
    ui.toast('error', 'Download failed', (err as Error).message)
  }
}

async function upload(paths?: string[]): Promise<void> {
  try {
    await api.sftp.upload(sid(), cwd.value, paths)
  } catch (err) {
    ui.toast('error', 'Upload failed', (err as Error).message)
  }
}

async function mkdir(): Promise<void> {
  const v = await ui.ask({ title: 'New folder', confirmText: 'Create', fields: [{ key: 'name', label: 'Folder name', placeholder: 'new-folder' }] })
  if (!v?.name?.trim()) return
  try {
    await api.sftp.mkdir(sid(), joinPath(cwd.value, v.name.trim()))
    await refresh()
  } catch (e) {
    ui.toast('error', 'Could not create folder', (e as Error).message)
  }
}

async function rename(e: SftpEntry): Promise<void> {
  const v = await ui.ask({ title: `Rename ${e.name}`, confirmText: 'Rename', fields: [{ key: 'name', label: 'New name', value: e.name }] })
  if (!v?.name?.trim() || v.name === e.name) return
  try {
    await api.sftp.rename(sid(), e.path, joinPath(cwd.value, v.name.trim()))
    await refresh()
  } catch (err) {
    ui.toast('error', 'Rename failed', (err as Error).message)
  }
}

async function remove(e: SftpEntry): Promise<void> {
  const what = e.isDir ? 'folder and everything inside it' : 'file'
  if (!(await ui.confirm(`Delete ${e.name}?`, `This ${what} will be permanently deleted from the server.`))) return
  try {
    await api.sftp.remove(sid(), e.path, e.isDir && !e.isLink)
    await refresh()
  } catch (err) {
    ui.toast('error', 'Delete failed', (err as Error).message)
  }
}

function joinPath(dir: string, name: string): string {
  return (dir.endsWith('/') ? dir : dir + '/') + name
}

function menu(e: SftpEntry): (MenuItem | 'divider')[] {
  return [
    e.isDir
      ? { label: 'Open', icon: FolderOpen, action: () => cd(e.path) }
      : { label: 'Download', icon: Download, action: () => download(e) },
    { label: 'Rename', icon: Pencil, action: () => rename(e) },
    { label: 'Copy path', icon: Copy, action: () => navigator.clipboard.writeText(e.path) },
    'divider',
    { label: 'Delete', icon: Trash2, danger: true, action: () => remove(e) }
  ]
}

function perms(mode: number): string {
  const chars = 'rwxrwxrwx'
  let out = ''
  for (let i = 0; i < 9; i++) out += mode & (1 << (8 - i)) ? chars[i] : '-'
  return out
}

function mtime(ts: number): string {
  const d = new Date(ts)
  const sameYear = d.getFullYear() === new Date().getFullYear()
  return d.toLocaleString(undefined, sameYear ? { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' } : { year: 'numeric', month: 'short', day: 'numeric' })
}

function icon(e: SftpEntry) {
  if (e.isDir) return Folder
  if (e.isLink) return Link
  if (/\.(txt|md|log|conf|cfg|ini|ya?ml|json|sh|env|php|js|ts|py|html|css|xml)$/i.test(e.name)) return FileText
  return File
}

function onDrop(ev: DragEvent): void {
  dragging.value = false
  const files = [...(ev.dataTransfer?.files ?? [])]
  const paths = files.map((f) => api.pathForFile(f)).filter(Boolean)
  if (paths.length) void upload(paths)
}

async function editPath(): Promise<void> {
  pathInput.value = cwd.value
  editingPath.value = true
  await nextTick()
  pathEl.value?.select()
}

function submitPath(): void {
  editingPath.value = false
  const p = pathInput.value.trim()
  if (p && p !== cwd.value) void cd(p.replace(/^~/, home.value))
}

onMounted(() => {
  off = api.on('sftp:progress', (p: TransferProgress) => {
    if (p.sessionId !== sid()) return
    transfers.value[p.transferId] = p
    if (p.done) {
      if (p.error) ui.toast('error', `${p.direction === 'upload' ? 'Upload' : 'Download'} failed`, `${p.name}: ${p.error}`)
      else if (p.direction === 'upload') void refresh()
      setTimeout(() => delete transfers.value[p.transferId], p.error ? 8000 : 4000)
    }
  })
  void connect()
})
onBeforeUnmount(() => off?.())

watch(() => props.tab.sessionId, connect)
</script>

<template>
  <div class="relative flex h-full flex-col bg-ink-850">
    <!-- toolbar -->
    <div class="flex h-12 shrink-0 items-center gap-1.5 border-b border-ink-700 bg-ink-900/70 px-3">
      <button class="icon-btn" title="Up one folder" :disabled="cwd === '/'" @click="up"><ArrowUp class="size-4" /></button>
      <button class="icon-btn" title="Home" @click="cd(home)"><House class="size-4" /></button>
      <button class="icon-btn" title="Refresh" @click="refresh"><RefreshCw class="size-4" :class="{ 'animate-spin': loading }" /></button>

      <div class="mx-1 flex h-8 min-w-0 flex-1 items-center rounded-lg border border-ink-700 bg-ink-850 px-2" @dblclick="editPath">
        <input v-if="editingPath" ref="pathEl" v-model="pathInput" class="h-full w-full bg-transparent font-mono text-[12px] text-ink-100 outline-none" @keydown.enter="submitPath" @keydown.esc="editingPath = false" @blur="editingPath = false" />
        <div v-else class="flex min-w-0 items-center gap-0.5 overflow-x-auto text-[12px] [scrollbar-width:none]">
          <button class="shrink-0 rounded px-1.5 py-0.5 font-mono text-ink-300 hover:bg-ink-700 hover:text-ink-100" @click="cd('/')">/</button>
          <template v-for="c in crumbs" :key="c.path">
            <ChevronRight class="size-3 shrink-0 text-ink-500" />
            <button class="shrink-0 rounded px-1.5 py-0.5 text-ink-200 hover:bg-ink-700 hover:text-ink-100" @click="cd(c.path)">{{ c.name }}</button>
          </template>
          <button class="ml-auto shrink-0 px-1 text-ink-500 hover:text-ink-200" title="Edit path" @click="editPath"><Pencil class="size-3" /></button>
        </div>
      </div>

      <button class="icon-btn" :title="showHidden ? 'Hide hidden files' : 'Show hidden files'" @click="showHidden = !showHidden">
        <Eye v-if="showHidden" class="size-4" /><EyeOff v-else class="size-4" />
      </button>
      <button class="btn-secondary h-8" @click="mkdir"><FolderPlus class="size-4" /> Folder</button>
      <button class="btn-primary h-8" @click="upload()"><Upload class="size-4" /> Upload</button>
    </div>

    <!-- list -->
    <div
      class="relative min-h-0 flex-1 overflow-y-auto"
      @dragenter.prevent="dragging = true"
      @dragover.prevent="dragging = true"
      @dragleave.self="dragging = false"
      @drop.prevent="onDrop"
      @click.self="selected = null"
    >
      <table v-if="tab.status === 'connected' && !listError" class="w-full table-fixed text-left text-[13px]">
        <thead class="sticky top-0 z-10 bg-ink-850/95 text-[11px] tracking-wider text-ink-400 uppercase backdrop-blur">
          <tr class="border-b border-ink-700">
            <th class="px-4 py-2 font-semibold">Name</th>
            <th class="w-28 px-4 py-2 text-right font-semibold">Size</th>
            <th class="w-44 px-4 py-2 font-semibold">Modified</th>
            <th class="w-32 px-4 py-2 font-semibold">Permissions</th>
          </tr>
        </thead>
        <tbody>
          <Menu v-for="e in visible" :key="e.path" :items="menu(e)">
            <template #default="{ show }">
              <tr
                class="cursor-default border-b border-ink-800 transition-colors"
                :class="selected === e.path ? 'bg-brand-500/12' : 'hover:bg-ink-800'"
                @click="selected = e.path"
                @dblclick="open(e)"
                @contextmenu="(ev) => { selected = e.path; show(ev) }"
              >
                <td class="truncate px-4 py-1.5">
                  <span class="flex items-center gap-2.5">
                    <component :is="icon(e)" class="size-4 shrink-0" :class="e.isDir ? 'fill-sky-400/25 text-sky-400' : e.isLink ? 'text-violet-300' : 'text-ink-400'" />
                    <span class="truncate" :class="e.name.startsWith('.') ? 'text-ink-400' : 'text-ink-100'">{{ e.name }}</span>
                  </span>
                </td>
                <td class="px-4 py-1.5 text-right text-xs text-ink-400 tabular-nums">{{ e.isDir ? '—' : formatBytes(e.size) }}</td>
                <td class="px-4 py-1.5 text-xs text-ink-400">{{ mtime(e.mtime) }}</td>
                <td class="px-4 py-1.5 font-mono text-[11px] text-ink-500">{{ e.isDir ? 'd' : '-' }}{{ perms(e.mode) }}</td>
              </tr>
            </template>
          </Menu>
        </tbody>
      </table>

      <div v-if="tab.status === 'connected' && !visible.length && !loading && !listError" class="py-20 text-center text-[13px] text-ink-400">
        <FolderOpen class="mx-auto mb-3 size-10 text-ink-600" :stroke-width="1.4" />
        This folder is empty. Drop files here to upload.
      </div>

      <div v-if="listError" class="flex flex-col items-center py-20 text-center">
        <CircleAlert class="size-8 text-rose-400" />
        <p class="mt-3 text-[13px] text-ink-200">{{ listError }}</p>
        <button class="btn-secondary mt-4" @click="cd(home)">Go home</button>
      </div>

      <div v-if="tab.status === 'connecting'" class="flex h-full flex-col items-center justify-center text-ink-300">
        <LoaderCircle class="size-7 animate-spin text-brand-400" />
        <p class="mt-3 text-[13px]">Opening SFTP on {{ tab.title }}…</p>
      </div>

      <div v-if="tab.status === 'error' || tab.status === 'closed'" class="flex h-full items-center justify-center p-6">
        <div class="max-w-md text-center">
          <div class="mx-auto flex size-12 items-center justify-center rounded-full bg-rose-500/15"><TriangleAlert class="size-6 text-rose-400" /></div>
          <p class="mt-4 text-[15px] font-semibold text-ink-100">{{ tab.status === 'closed' ? 'SFTP session closed' : `Could not open SFTP on ${tab.title}` }}</p>
          <p class="mt-1.5 text-[13px] text-ink-300">{{ tab.message }}</p>
          <div class="mt-5 flex justify-center gap-2">
            <button class="btn-ghost" @click="tabs.close(tab.id, true)">Close</button>
            <button class="btn-primary" @click="tabs.reconnect(tab.id)"><RotateCw class="size-3.5" /> Retry</button>
          </div>
        </div>
      </div>

      <div v-if="dragging && tab.status === 'connected'" class="pointer-events-none absolute inset-3 z-20 flex items-center justify-center rounded-2xl border-2 border-dashed border-brand-400 bg-brand-500/10 backdrop-blur-[2px]">
        <div class="text-center">
          <Upload class="mx-auto size-9 text-brand-300" />
          <p class="mt-2 font-semibold text-brand-200">Drop to upload to {{ cwd }}</p>
        </div>
      </div>
    </div>

    <!-- status bar -->
    <div class="flex h-8 shrink-0 items-center gap-3 border-t border-ink-700 bg-ink-900/70 px-4 text-[11px] text-ink-400">
      <span>{{ visible.length }} item{{ visible.length === 1 ? '' : 's' }}</span>
      <span class="truncate font-mono">{{ tab.subtitle }}</span>
      <span v-if="activeTransfers" class="ml-auto flex items-center gap-1.5 text-brand-300"><LoaderCircle class="size-3 animate-spin" /> {{ activeTransfers }} transfer{{ activeTransfers > 1 ? 's' : '' }}</span>
    </div>

    <!-- transfers -->
    <div v-if="transferList.length" class="absolute right-5 bottom-12 z-30 w-80 space-y-2">
      <div v-for="t in transferList" :key="t.transferId" class="animate-pop rounded-xl border border-ink-600 bg-ink-750/95 p-3 shadow-2xl backdrop-blur">
        <div class="flex items-center gap-2 text-[12px]">
          <Upload v-if="t.direction === 'upload'" class="size-3.5 text-brand-400" />
          <Download v-else class="size-3.5 text-sky-400" />
          <span class="flex-1 truncate text-ink-100">{{ t.name }}</span>
          <CircleCheck v-if="t.done && !t.error" class="size-4 text-emerald-400" />
          <CircleAlert v-else-if="t.error" class="size-4 text-rose-400" />
          <button v-if="t.done" class="text-ink-500 hover:text-ink-200" @click="delete transfers[t.transferId]"><X class="size-3.5" /></button>
        </div>
        <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-ink-600">
          <div class="h-full rounded-full transition-all duration-200" :class="t.error ? 'bg-rose-400' : t.done ? 'bg-emerald-400' : 'bg-brand-400'" :style="{ width: (t.total ? Math.round((t.transferred / t.total) * 100) : t.done ? 100 : 0) + '%' }" />
        </div>
        <p class="mt-1 text-[10.5px] text-ink-400 tabular-nums">{{ formatBytes(t.transferred) }} / {{ formatBytes(t.total) }}</p>
      </div>
    </div>
  </div>
</template>
