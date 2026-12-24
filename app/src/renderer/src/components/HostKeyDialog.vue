<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted } from 'vue'
import { Fingerprint, ShieldAlert } from 'lucide-vue-next'
import { api } from '@/lib/api'
import { useUi } from '@/stores/ui'
import type { HostKeyPrompt } from '@shared/types'

const ui = useUi()
const prompt = computed(() => ui.hostKeyPrompts[0])

const unsubscribe: (() => void)[] = []
onMounted(() => {
  unsubscribe.push(
    api.on('ssh:hostkey', (p: HostKeyPrompt) => ui.hostKeyPrompts.push(p)),
    api.on('ssh:hostkey-dismissed', (id: string) => {
      const index = ui.hostKeyPrompts.findIndex((p) => p.promptId === id)
      if (index >= 0) ui.hostKeyPrompts.splice(index, 1)
    })
  )
})
onBeforeUnmount(() => unsubscribe.forEach((off) => off()))

async function answer(accept: boolean): Promise<void> {
  const p = ui.hostKeyPrompts.shift()
  if (p) await api.ssh.answerHostKey(p.promptId, accept)
}
</script>

<template>
  <Teleport to="body">
    <div v-if="prompt" class="fixed inset-0 z-[85] flex items-center justify-center p-6">
      <div class="absolute inset-0 animate-fade-in bg-ink-950/70 backdrop-blur-sm" />
      <div class="relative w-full max-w-lg animate-pop rounded-2xl border bg-ink-800 p-6 shadow-2xl shadow-black/60"
        :class="prompt.previousFingerprint ? 'border-rose-500/50' : 'border-ink-600'">
        <div class="flex gap-4">
          <div class="flex size-11 shrink-0 items-center justify-center rounded-full"
            :class="prompt.previousFingerprint ? 'bg-rose-500/15' : 'bg-brand-500/15'">
            <ShieldAlert v-if="prompt.previousFingerprint" class="size-5 text-rose-400" />
            <Fingerprint v-else class="size-5 text-brand-400" />
          </div>
          <div class="min-w-0">
            <h3 class="text-[15px] font-semibold text-ink-100">
              {{ prompt.previousFingerprint ? 'Host key has CHANGED' : 'Verify this new host' }}
            </h3>
            <p class="mt-1 text-[13px] leading-relaxed text-ink-300">
              <template v-if="prompt.previousFingerprint">
                The key of <b class="text-ink-100">{{ prompt.host }}:{{ prompt.port }}</b> is different from the one you saved.
                Someone could be intercepting the connection. Continue only if you know the server was reinstalled.
              </template>
              <template v-else>
                You are connecting to <b class="text-ink-100">{{ prompt.host }}:{{ prompt.port }}</b> for the first time.
                Check the fingerprint with the server admin before trusting it.
              </template>
            </p>
          </div>
        </div>
        <div class="mt-5 space-y-2 rounded-xl border border-ink-700 bg-ink-900/60 p-4">
          <div class="flex items-center justify-between text-xs">
            <span class="text-ink-400">Key type</span>
            <span class="font-mono text-ink-200">{{ prompt.keyType }}</span>
          </div>
          <div v-if="prompt.previousFingerprint">
            <p class="text-xs text-ink-400">Saved fingerprint</p>
            <p class="mt-1 font-mono text-[12px] break-all text-rose-300/80 line-through">{{ prompt.previousFingerprint }}</p>
          </div>
          <div>
            <p class="text-xs text-ink-400">{{ prompt.previousFingerprint ? 'New fingerprint' : 'Fingerprint' }}</p>
            <p class="mt-1 font-mono text-[12px] break-all text-brand-300 select-text">{{ prompt.fingerprint }}</p>
          </div>
        </div>
        <div class="mt-6 flex justify-end gap-2">
          <button class="btn-ghost" @click="answer(false)">Cancel</button>
          <button :class="prompt.previousFingerprint ? 'btn-danger' : 'btn-primary'" @click="answer(true)">
            {{ prompt.previousFingerprint ? 'Trust new key' : 'Trust and connect' }}
          </button>
        </div>
      </div>
    </div>
  </Teleport>
</template>
