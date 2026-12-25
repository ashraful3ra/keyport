<script setup lang="ts">
import { computed } from 'vue'
import { CircleCheck, Download, ExternalLink, LoaderCircle, RotateCw, Sparkles, TriangleAlert, X } from 'lucide-vue-next'
import { api } from '@/lib/api'
import { formatBytes } from '@/lib/util'
import { useUpdates } from '@/stores/updates'
import { useTabs } from '@/stores/tabs'

const up = useUpdates()
const tabs = useTabs()

const busy = computed(() => up.phase === 'downloading' || up.phase === 'installing')
const live = computed(() => tabs.tabs.filter((t) => t.status === 'connected' || t.status === 'connecting').length)
const oneClick = computed(() => !!up.info?.asset && ['appimage', 'deb', 'rpm', 'nsis'].includes(up.info.kind))
const kindLabel = computed(
  () => ({ appimage: 'AppImage', deb: '.deb package', rpm: '.rpm package', tar: '.tar.gz archive', nsis: 'Windows installer', portable: 'portable .exe', dev: 'development build' })[up.info?.kind ?? 'dev']
)
const date = computed(() => (up.info ? new Date(up.info.publishedAt).toLocaleDateString(undefined, { dateStyle: 'medium' }) : ''))

type Block = { kind: 'h' | 'li' | 'p' | 'code'; text: string }

/** Minimal Markdown for release notes. Rendered as text nodes, never as HTML. */
const blocks = computed<Block[]>(() => {
  const out: Block[] = []
  let code: string[] | null = null
  for (const raw of (up.info?.notes ?? '').replace(/\r/g, '').split('\n')) {
    if (raw.trim().startsWith('```')) {
      if (code) {
        out.push({ kind: 'code', text: code.join('\n') })
        code = null
      } else code = []
      continue
    }
    if (code) {
      code.push(raw)
      continue
    }
    const line = raw.trim()
    if (!line) continue
    const h = line.match(/^#{1,6}\s+(.*)/)
    const li = line.match(/^[-*+]\s+(.*)/)
    if (h) out.push({ kind: 'h', text: h[1] })
    else if (li) out.push({ kind: 'li', text: li[1] })
    else out.push({ kind: 'p', text: line })
  }
  if (code) out.push({ kind: 'code', text: code.join('\n') })
  return out
})

/** Splits `inline code` and **bold** out of a line. */
function inline(text: string): { t: string; code?: boolean; bold?: boolean }[] {
  return text
    .split(/(`[^`]+`|\*\*[^*]+\*\*)/)
    .filter(Boolean)
    .map((t) => (t.startsWith('`') ? { t: t.slice(1, -1), code: true } : t.startsWith('**') ? { t: t.slice(2, -2), bold: true } : { t }))
}

function close(): void {
  if (!busy.value) up.open = false
}
</script>

<template>
  <Teleport to="body">
    <div v-if="up.open && up.info" data-modal-open class="fixed inset-0 z-[85] flex items-center justify-center p-6" @keydown.esc="close">
      <div class="absolute inset-0 animate-fade-in bg-ink-950/60 backdrop-blur-sm" @click="close" />
      <div class="relative flex max-h-[80vh] w-full max-w-lg animate-pop flex-col overflow-hidden rounded-2xl border border-ink-600 bg-ink-800 shadow-2xl shadow-black/60">
        <div class="relative overflow-hidden border-b border-ink-700 px-6 pt-6 pb-5">
          <div class="absolute -top-20 -right-10 size-56 rounded-full bg-brand-500/15 blur-3xl" />
          <button v-if="!busy" class="icon-btn absolute top-4 right-4 size-7" title="Close" @click="close"><X class="size-4" /></button>
          <div class="relative flex items-center gap-4">
            <div class="flex size-11 shrink-0 items-center justify-center rounded-xl bg-brand-500/15"><Sparkles class="size-5 text-brand-300" /></div>
            <div>
              <h3 class="text-[16px] font-semibold text-ink-100">{{ up.info.name }} is available</h3>
              <p class="mt-0.5 text-[12px] text-ink-400">
                You have <span class="chip">v{{ up.info.current }}</span> → <span class="chip text-brand-300">v{{ up.info.version }}</span> · {{ date }}
              </p>
            </div>
          </div>
        </div>

        <div class="min-h-0 flex-1 overflow-y-auto px-6 py-4">
          <p class="section-title">What's new</p>
          <p v-if="!blocks.length" class="mt-2 text-[13px] text-ink-300">See the release page for details.</p>
          <div class="mt-1 space-y-1.5 text-[13px] leading-relaxed text-ink-200 select-text">
            <template v-for="(b, i) in blocks" :key="i">
              <h4 v-if="b.kind === 'h'" class="pt-2.5 text-[13px] font-semibold text-ink-100">{{ b.text }}</h4>
              <pre v-else-if="b.kind === 'code'" class="rounded-lg bg-ink-900 px-3 py-2 font-mono text-[10.5px] leading-relaxed [overflow-wrap:anywhere] whitespace-pre-wrap text-ink-300">{{ b.text }}</pre>
              <p v-else :class="b.kind === 'li' ? 'relative pl-4 before:absolute before:top-[0.6em] before:left-1 before:size-1 before:rounded-full before:bg-brand-400' : ''">
                <template v-for="(part, j) in inline(b.text)" :key="j">
                  <code v-if="part.code" class="rounded bg-ink-700/70 px-1 py-px font-mono text-[11.5px] text-brand-200">{{ part.t }}</code>
                  <strong v-else-if="part.bold" class="font-semibold text-ink-100">{{ part.t }}</strong>
                  <template v-else>{{ part.t }}</template>
                </template>
              </p>
            </template>
          </div>
        </div>

        <div class="border-t border-ink-700 bg-ink-850 px-6 py-4">
          <template v-if="up.phase === 'downloading'">
            <div class="flex items-center justify-between text-[12px] text-ink-300">
              <span class="flex items-center gap-2"><LoaderCircle class="size-3.5 animate-spin" /> Downloading {{ up.info.asset?.name }}</span>
              <span class="tabular-nums">{{ formatBytes(up.received) }} / {{ formatBytes(up.total) }}</span>
            </div>
            <div class="mt-2 h-1.5 overflow-hidden rounded-full bg-ink-700">
              <div class="h-full rounded-full bg-brand-500 transition-[width]" :style="{ width: up.percent + '%' }" />
            </div>
          </template>
          <p v-else-if="up.phase === 'installing'" class="flex items-center gap-2 text-[13px] text-ink-200">
            <LoaderCircle class="size-4 animate-spin text-brand-400" />
            {{ up.info.kind === 'appimage' ? 'Replacing the AppImage…' : 'Installing. Enter your password in the system prompt…' }}
          </p>
          <div v-else-if="up.phase === 'ready'" class="flex items-center justify-between gap-4">
            <p class="flex items-center gap-2 text-[13px] text-emerald-300"><CircleCheck class="size-4" /> {{ up.info.kind === 'nsis' ? `KeyPort ${up.info.version} is ready. It installs when KeyPort restarts.` : `KeyPort ${up.info.version} is installed.` }}</p>
            <button class="btn-primary" @click="up.restart()"><RotateCw class="size-4" /> Restart now</button>
          </div>
          <template v-else>
            <p v-if="up.phase === 'error'" class="mb-3 flex items-start gap-2 rounded-lg bg-rose-500/10 px-3 py-2 text-[12px] text-rose-300">
              <TriangleAlert class="mt-px size-3.5 shrink-0" /> {{ up.error }}
            </p>
            <p v-if="oneClick && live" class="mb-3 text-[12px] text-amber-300/90">
              {{ live }} open {{ live === 1 ? 'session' : 'sessions' }} will close when KeyPort restarts.
            </p>
            <div class="flex items-center gap-2">
              <button class="btn-ghost text-[12px]" @click="up.skip()">Skip this version</button>
              <button class="btn-ghost ml-auto" @click="api.openExternal(up.info.url)"><ExternalLink class="size-4" /> Release page</button>
              <button v-if="oneClick" class="btn-primary" @click="up.install()">
                <Download class="size-4" /> Update now
              </button>
              <button v-else class="btn-primary" @click="api.openExternal(up.info.url)"><Download class="size-4" /> Download</button>
            </div>
            <p class="mt-2.5 text-[11px] text-ink-500">
              Installed as {{ kindLabel }}.
              <template v-if="oneClick">The download is checked against its published SHA256 before it is installed.</template>
              <template v-else>Download the new version from the release page.</template>
            </p>
          </template>
        </div>
      </div>
    </div>
  </Teleport>
</template>
