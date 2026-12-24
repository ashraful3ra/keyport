<script setup lang="ts">
import type { Component } from 'vue'
defineProps<{ icon: Component; title: string; text: string }>()
</script>

<template>
  <div class="flex flex-1 flex-col items-center justify-center px-6 py-16 text-center">
    <div class="relative mb-6">
      <div class="absolute inset-0 rounded-full bg-brand-500/25 blur-2xl" />
      <div class="relative flex size-20 items-center justify-center rounded-2xl border border-ink-600 bg-gradient-to-b from-ink-700 to-ink-800 shadow-xl">
        <component :is="icon" class="size-9 text-brand-400" :stroke-width="1.6" />
      </div>
    </div>
    <h3 class="text-base font-semibold text-ink-100">{{ title }}</h3>
    <p class="mt-1.5 max-w-sm text-[13px] leading-relaxed text-ink-300">{{ text }}</p>
    <div class="mt-6 flex flex-wrap justify-center gap-2"><slot /></div>
  </div>
</template>
