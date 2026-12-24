<script setup lang="ts">
import { CircleAlert, CircleCheck, Info, X } from 'lucide-vue-next'
import { useUi } from '@/stores/ui'
const ui = useUi()
const icons = { success: CircleCheck, error: CircleAlert, info: Info }
const tones = { success: 'text-emerald-400', error: 'text-rose-400', info: 'text-sky-400' }
</script>

<template>
  <div class="pointer-events-none fixed right-4 bottom-4 z-[90] flex w-80 flex-col gap-2">
    <TransitionGroup
      enter-active-class="transition duration-200 ease-out"
      enter-from-class="translate-y-2 opacity-0"
      leave-active-class="transition duration-150 ease-in"
      leave-to-class="translate-x-4 opacity-0"
    >
      <div
        v-for="t in ui.toasts"
        :key="t.id"
        class="pointer-events-auto flex items-start gap-3 rounded-xl border border-ink-600 bg-ink-750/95 p-3.5 shadow-2xl shadow-black/40 backdrop-blur-md"
      >
        <component :is="icons[t.kind]" class="mt-px size-[18px] shrink-0" :class="tones[t.kind]" />
        <div class="min-w-0 flex-1">
          <p class="text-[13px] font-medium text-ink-100">{{ t.title }}</p>
          <p v-if="t.message" class="mt-0.5 text-xs leading-relaxed break-words text-ink-300">{{ t.message }}</p>
        </div>
        <button class="text-ink-400 hover:text-ink-100" @click="ui.dismiss(t.id)"><X class="size-3.5" /></button>
      </div>
    </TransitionGroup>
  </div>
</template>
