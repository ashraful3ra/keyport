<script setup lang="ts">
defineProps<{ disabled?: boolean }>()
const model = defineModel<boolean>({ required: true })
</script>

<template>
  <button
    type="button"
    role="switch"
    :aria-checked="model"
    :disabled="disabled"
    class="relative inline-flex h-5 w-9 shrink-0 items-center rounded-full transition-colors disabled:opacity-40"
    :class="model ? 'bg-brand-500' : 'bg-ink-600'"
    @click="model = !model"
  >
    <span
      class="inline-block size-4 rounded-full bg-white shadow transition-transform"
      :class="model ? 'translate-x-[18px]' : 'translate-x-0.5'"
    />
  </button>
</template>
