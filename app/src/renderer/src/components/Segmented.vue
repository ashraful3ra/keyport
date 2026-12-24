<script setup lang="ts" generic="T extends string">
defineProps<{ options: { value: T; label: string }[] }>()
const model = defineModel<T>({ required: true })
</script>

<template>
  <div class="flex rounded-lg border border-ink-600 bg-ink-850 p-0.5">
    <button
      v-for="o in options"
      :key="o.value"
      type="button"
      class="flex-1 rounded-md px-2.5 py-1.5 text-[12px] font-medium transition-all"
      :class="model === o.value ? 'bg-ink-600 text-ink-100 shadow-sm' : 'text-ink-300 hover:text-ink-100'"
      @click="model = o.value"
    >
      {{ o.label }}
    </button>
  </div>
</template>
