<script setup lang="ts">
defineProps<{ title: string; text?: string }>()
</script>

<template>
  <div class="flex flex-wrap items-end justify-between gap-4 border-b border-ink-700/80 px-8 pt-7 pb-5">
    <div>
      <h1 class="text-xl font-semibold tracking-tight text-ink-100">{{ title }}</h1>
      <p v-if="text" class="mt-1 text-[13px] text-ink-400">{{ text }}</p>
    </div>
    <div class="flex flex-wrap gap-2"><slot /></div>
  </div>
</template>
