<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { ArrowLeftRight, ExternalLink, FolderOpen, Heart, History, KeyRound, Palette, ShieldCheck, SquareCode, TerminalSquare } from 'lucide-vue-next'
import Logo from '@/components/Logo.vue'
import { api } from '@/lib/api'
import { APP_AUTHOR, APP_AUTHOR_URL, APP_LICENSE, APP_NAME, APP_REPO, APP_TAGLINE } from '@shared/meta'

const version = ref('')
onMounted(async () => (version.value = await api.appVersion()))

const features = [
  { icon: TerminalSquare, text: 'SSH and local terminals in tabs' },
  { icon: FolderOpen, text: 'SFTP file browser with drag and drop' },
  { icon: ArrowLeftRight, text: 'Local, remote and SOCKS5 tunnels' },
  { icon: KeyRound, text: 'Keychain with Ed25519 key generation' },
  { icon: SquareCode, text: 'Snippets you can run anywhere' },
  { icon: History, text: 'Searchable command history' },
  { icon: Palette, text: 'Colorful output and terminal themes' },
  { icon: ShieldCheck, text: 'Host key verification and an encrypted vault' }
]
</script>

<template>
  <div class="h-full overflow-y-auto">
    <div class="relative mx-auto flex max-w-2xl flex-col items-center px-8 py-14 text-center">
      <div class="absolute top-6 size-64 rounded-full bg-brand-500/15 blur-3xl" />
      <div class="relative"><Logo :size="88" /></div>
      <h1 class="relative mt-6 text-3xl font-bold tracking-tight text-ink-100">{{ APP_NAME }}</h1>
      <p class="relative mt-1.5 text-[14px] text-ink-300">{{ APP_TAGLINE }}</p>
      <div class="relative mt-3 flex items-center gap-2">
        <span class="chip">v{{ version }}</span>
        <span class="chip">{{ APP_LICENSE }}</span>
        <span class="chip">Open source</span>
      </div>

      <div class="relative mt-10 w-full rounded-2xl border border-brand-500/30 bg-gradient-to-b from-brand-500/10 to-transparent p-6">
        <p class="section-title text-brand-300/80">Created by</p>
        <p class="mt-2 text-2xl font-semibold text-ink-100">{{ APP_AUTHOR }}</p>
        <button class="mt-1 text-[13px] font-medium text-brand-300 hover:text-brand-200" @click="api.openExternal(APP_AUTHOR_URL)">github.com/ashraful3ra</button>
        <p class="mt-2 flex items-center justify-center gap-1.5 text-[13px] text-ink-300">
          Made with <Heart class="size-3.5 fill-rose-400 text-rose-400" /> as a free and open alternative for everyone
        </p>
      </div>

      <div class="relative mt-6 grid w-full grid-cols-1 gap-2.5 text-left sm:grid-cols-2">
        <div v-for="f in features" :key="f.text" class="flex items-center gap-3 rounded-xl border border-ink-700 bg-ink-800/70 px-4 py-3">
          <component :is="f.icon" class="size-4 shrink-0 text-brand-400" />
          <span class="text-[13px] text-ink-200">{{ f.text }}</span>
        </div>
      </div>

      <div class="relative mt-8 flex gap-2">
        <button class="btn-secondary" @click="api.openExternal(APP_REPO)"><ExternalLink class="size-4" /> Source code</button>
        <button class="btn-ghost" @click="api.openExternal(APP_REPO + '/issues')">Report an issue</button>
      </div>
      <p class="relative mt-8 text-[11px] text-ink-500">© {{ new Date().getFullYear() }} {{ APP_AUTHOR }} · Released under {{ APP_LICENSE }}</p>
    </div>
  </div>
</template>
