<script setup lang="ts" generic="T extends string | number | null">
import { computed, nextTick, onBeforeUnmount, ref } from 'vue'
import { Check, ChevronDown } from 'lucide-vue-next'

export interface SelectOption<V> {
  value: V
  label: string
  hint?: string
  disabled?: boolean
}

const props = defineProps<{ modelValue: T; options: SelectOption<T>[]; placeholder?: string; disabled?: boolean }>()
const emit = defineEmits<{ 'update:modelValue': [value: T] }>()

const open = ref(false)
const active = ref(-1)
const button = ref<HTMLButtonElement>()
const list = ref<HTMLElement>()
const pos = ref({ left: 0, top: 0, width: 0, maxHeight: 280 })

const selected = computed(() => props.options.find((o) => o.value === props.modelValue))

function place(): void {
  const r = button.value?.getBoundingClientRect()
  if (!r) return
  const below = window.innerHeight - r.bottom - 12
  const above = r.top - 12
  const height = Math.min(280, props.options.length * 34 + 10)
  const up = below < Math.min(height, 160) && above > below
  const maxHeight = Math.max(120, Math.min(280, up ? above : below))
  pos.value = { left: r.left, width: r.width, maxHeight, top: up ? r.top - Math.min(height, maxHeight) - 6 : r.bottom + 6 }
}

async function show(): Promise<void> {
  if (props.disabled) return
  place()
  open.value = true
  active.value = Math.max(0, props.options.findIndex((o) => o.value === props.modelValue))
  window.addEventListener('mousedown', outside, true)
  window.addEventListener('resize', hide)
  window.addEventListener('wheel', onWheel, true)
  await nextTick()
  list.value?.querySelector<HTMLElement>(`[data-i="${active.value}"]`)?.scrollIntoView({ block: 'nearest' })
}

function hide(): void {
  open.value = false
  window.removeEventListener('mousedown', outside, true)
  window.removeEventListener('resize', hide)
  window.removeEventListener('wheel', onWheel, true)
}

function outside(e: MouseEvent): void {
  if (!list.value?.contains(e.target as Node) && !button.value?.contains(e.target as Node)) hide()
}
// Scrolling the page would leave the list floating, so close it, but let the list itself scroll.
function onWheel(e: WheelEvent): void {
  if (!list.value?.contains(e.target as Node)) hide()
}

function choose(o: SelectOption<T>): void {
  if (o.disabled) return
  emit('update:modelValue', o.value)
  hide()
  button.value?.focus()
}

function move(step: number): void {
  const n = props.options.length
  for (let i = 1; i <= n; i++) {
    const next = (active.value + step * i + n) % n
    if (!props.options[next].disabled) {
      active.value = next
      list.value?.querySelector<HTMLElement>(`[data-i="${next}"]`)?.scrollIntoView({ block: 'nearest' })
      return
    }
  }
}

function onKey(e: KeyboardEvent): void {
  if (!open.value) {
    if (['ArrowDown', 'ArrowUp', 'Enter', ' '].includes(e.key)) {
      e.preventDefault()
      void show()
    }
    return
  }
  if (e.key === 'Escape' || e.key === 'Tab') {
    // Escape here must not also close the drawer behind us.
    if (e.key === 'Escape') e.stopPropagation()
    hide()
  } else if (e.key === 'ArrowDown') {
    e.preventDefault()
    move(1)
  } else if (e.key === 'ArrowUp') {
    e.preventDefault()
    move(-1)
  } else if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault()
    const o = props.options[active.value]
    if (o) choose(o)
  }
}

onBeforeUnmount(hide)
</script>

<template>
  <button
    ref="button"
    type="button"
    class="input flex items-center gap-2 text-left"
    :class="[open ? 'border-brand-500 ring-3 ring-brand-500/15' : '', disabled ? 'cursor-not-allowed opacity-50' : 'cursor-pointer']"
    :disabled="disabled"
    aria-haspopup="listbox"
    :aria-expanded="open"
    @click="open ? hide() : show()"
    @keydown="onKey"
  >
    <span class="min-w-0 flex-1 truncate" :class="selected ? 'text-ink-100' : 'text-ink-400'">{{ selected?.label ?? placeholder ?? 'Select…' }}</span>
    <span v-if="selected?.hint" class="shrink-0 text-[11px] text-ink-400">{{ selected.hint }}</span>
    <ChevronDown class="size-4 shrink-0 text-ink-400 transition-transform duration-150" :class="{ 'rotate-180 text-brand-400': open }" />
  </button>

  <Teleport to="body">
    <div
      v-if="open"
      ref="list"
      role="listbox"
      class="fixed z-[120] animate-pop overflow-y-auto rounded-xl border border-ink-600 bg-ink-800/95 p-1 shadow-2xl shadow-black/60 backdrop-blur-md"
      :style="{ left: pos.left + 'px', top: pos.top + 'px', width: pos.width + 'px', maxHeight: pos.maxHeight + 'px' }"
    >
      <p v-if="!options.length" class="px-3 py-2 text-[12px] text-ink-400">Nothing to choose yet</p>
      <button
        v-for="(o, i) in options"
        :key="String(o.value)"
        type="button"
        role="option"
        :data-i="i"
        :aria-selected="o.value === modelValue"
        :disabled="o.disabled"
        class="flex w-full items-center gap-2.5 rounded-lg px-2.5 py-[7px] text-left text-[13px] transition-colors"
        :class="[
          o.disabled ? 'cursor-default text-ink-500' : 'text-ink-100',
          i === active && !o.disabled ? 'bg-brand-500/15 text-brand-100' : '',
        ]"
        @mouseenter="!o.disabled && (active = i)"
        @click="choose(o)"
      >
        <span class="min-w-0 flex-1 truncate">{{ o.label }}</span>
        <span v-if="o.hint" class="shrink-0 font-mono text-[11px] text-ink-400">{{ o.hint }}</span>
        <Check class="size-4 shrink-0 text-brand-400" :class="o.value === modelValue ? 'opacity-100' : 'opacity-0'" />
      </button>
    </div>
  </Teleport>
</template>
