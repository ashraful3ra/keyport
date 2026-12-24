<script lang="ts">
// Only the top-most drawer reacts to Escape.
const stack: symbol[] = []
</script>

<script setup lang="ts">
import { X } from 'lucide-vue-next'
import { onBeforeUnmount, onMounted } from 'vue'

defineProps<{ title: string; subtitle?: string }>()
const emit = defineEmits<{ close: [] }>()

const me = Symbol('drawer')
function onKey(e: KeyboardEvent): void {
  if (e.key === 'Escape' && stack[stack.length - 1] === me && !document.querySelector('[data-modal-open]')) emit('close')
}
onMounted(() => {
  stack.push(me)
  window.addEventListener('keydown', onKey)
})
onBeforeUnmount(() => {
  stack.splice(stack.indexOf(me), 1)
  window.removeEventListener('keydown', onKey)
})
</script>

<template>
  <div class="absolute inset-0 z-30 flex justify-end">
    <div class="absolute inset-0 animate-fade-in bg-ink-950/40 backdrop-blur-[1px]" @click="emit('close')" />
    <aside
      class="relative flex h-full w-[440px] max-w-full animate-slide-in flex-col border-l border-ink-700 bg-ink-850 shadow-[-24px_0_48px_-12px_rgba(0,0,0,.5)]"
    >
      <header class="flex items-start justify-between gap-3 border-b border-ink-700 px-6 py-4">
        <div class="min-w-0">
          <h2 class="truncate text-[15px] font-semibold text-ink-100">{{ title }}</h2>
          <p v-if="subtitle" class="mt-0.5 truncate text-xs text-ink-400">{{ subtitle }}</p>
        </div>
        <button class="icon-btn -mr-2 shrink-0" title="Close (Esc)" @click="emit('close')"><X class="size-4" /></button>
      </header>
      <div class="flex-1 space-y-5 overflow-y-auto px-6 py-5">
        <slot />
      </div>
      <footer v-if="$slots.footer" class="flex items-center gap-2 border-t border-ink-700 bg-ink-900/40 px-6 py-3.5">
        <slot name="footer" />
      </footer>
    </aside>
  </div>
</template>
