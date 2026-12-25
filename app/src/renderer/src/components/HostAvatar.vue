<script setup lang="ts">
import { computed } from 'vue'
import { Server } from 'lucide-vue-next'
import { initials } from '@/lib/util'
import { osLogo } from '@/lib/os'

const props = defineProps<{ label: string; color: string; size?: 'sm' | 'md' | 'lg'; icon?: boolean; os?: string }>()
const dims = computed(() => ({ sm: 'size-7 text-[10px] rounded-md', md: 'size-10 text-[13px] rounded-lg', lg: 'size-14 text-lg rounded-xl' })[props.size ?? 'md'])
const logo = computed(() => (props.icon ? osLogo(props.os) : null))
const bg = computed(() => logo.value?.bg ?? props.color)
</script>

<template>
  <div
    class="relative flex shrink-0 items-center justify-center font-semibold text-white shadow-inner"
    :class="dims"
    :style="{ background: `linear-gradient(140deg, ${bg}, color-mix(in oklab, ${bg} 70%, #000))` }"
    :title="logo?.name"
  >
    <svg v-if="logo" viewBox="0 0 24 24" class="size-[52%]" :fill="logo.fg" aria-hidden="true"><path :d="logo.path" /></svg>
    <Server v-else-if="icon" class="size-[45%]" :stroke-width="2.2" />
    <span v-else class="drop-shadow-sm">{{ initials(label) }}</span>
    <span class="pointer-events-none absolute inset-0 rounded-[inherit] ring-1 ring-white/15 ring-inset" />
  </div>
</template>
