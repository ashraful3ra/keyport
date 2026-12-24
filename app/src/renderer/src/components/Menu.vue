<script setup lang="ts">
import { nextTick, onBeforeUnmount, ref, type Component } from 'vue'

export interface MenuItem {
  label: string
  icon?: Component
  danger?: boolean
  disabled?: boolean
  hint?: string
  action: () => void
}

const props = defineProps<{ items: (MenuItem | 'divider')[]; align?: 'left' | 'right' }>()
const open = ref(false)
const pos = ref({ x: 0, y: 0 })
const menuEl = ref<HTMLElement>()

async function show(e: MouseEvent): Promise<void> {
  e.preventDefault()
  e.stopPropagation()
  const el = (e.currentTarget as HTMLElement | null)?.getBoundingClientRect()
  pos.value = el && e.type === 'click' ? { x: props.align === 'left' ? el.left : el.right, y: el.bottom + 4 } : { x: e.clientX, y: e.clientY }
  open.value = true
  await nextTick()
  const m = menuEl.value?.getBoundingClientRect()
  if (!m) return
  let x = props.align === 'left' || e.type !== 'click' ? pos.value.x : pos.value.x - m.width
  let y = pos.value.y
  if (x + m.width > window.innerWidth - 8) x = window.innerWidth - m.width - 8
  if (y + m.height > window.innerHeight - 8) y = Math.max(8, y - m.height - (el && e.type === 'click' ? el.height + 8 : 0))
  pos.value = { x: Math.max(8, x), y }
  window.addEventListener('mousedown', outside, true)
  window.addEventListener('keydown', esc, true)
}

function outside(e: MouseEvent): void {
  if (!menuEl.value?.contains(e.target as Node)) hide()
}
function esc(e: KeyboardEvent): void {
  if (e.key === 'Escape') hide()
}
function hide(): void {
  open.value = false
  window.removeEventListener('mousedown', outside, true)
  window.removeEventListener('keydown', esc, true)
}
function run(item: MenuItem): void {
  if (item.disabled) return
  hide()
  item.action()
}
onBeforeUnmount(hide)
defineExpose({ show })
</script>

<template>
  <slot :show="show" />
  <Teleport to="body">
    <div
      v-if="open"
      ref="menuEl"
      class="fixed z-[100] min-w-48 animate-pop rounded-xl border border-ink-600 bg-ink-750/95 p-1 shadow-2xl shadow-black/50 backdrop-blur-md"
      :style="{ left: pos.x + 'px', top: pos.y + 'px' }"
    >
      <template v-for="(item, i) in items" :key="i">
        <div v-if="item === 'divider'" class="mx-2 my-1 h-px bg-ink-600" />
        <button
          v-else
          class="flex w-full items-center gap-2.5 rounded-lg px-2.5 py-1.5 text-left text-[13px] transition-colors disabled:opacity-40"
          :class="item.danger ? 'text-rose-300 hover:bg-rose-500/15' : 'text-ink-100 hover:bg-ink-600'"
          :disabled="item.disabled"
          @click="run(item)"
        >
          <component :is="item.icon" v-if="item.icon" class="size-4 shrink-0 opacity-80" />
          <span class="flex-1">{{ item.label }}</span>
          <span v-if="item.hint" class="text-[11px] text-ink-400">{{ item.hint }}</span>
        </button>
      </template>
    </div>
  </Teleport>
</template>
