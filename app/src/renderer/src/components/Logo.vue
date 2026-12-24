<script setup lang="ts">
defineProps<{ size?: number }>()
</script>

<template>
  <svg :width="size ?? 28" :height="size ?? 28" viewBox="0 0 64 64" fill="none" aria-label="KeyPort">
    <defs>
      <linearGradient id="kp-bg" x1="8" y1="4" x2="58" y2="62" gradientUnits="userSpaceOnUse">
        <stop stop-color="#3EE3C8" />
        <stop offset="1" stop-color="#0B8274" />
      </linearGradient>
      <linearGradient id="kp-shine" x1="32" y1="0" x2="32" y2="34" gradientUnits="userSpaceOnUse">
        <stop stop-color="#fff" stop-opacity=".35" />
        <stop offset="1" stop-color="#fff" stop-opacity="0" />
      </linearGradient>
    </defs>
    <rect x="2" y="2" width="60" height="60" rx="16" fill="url(#kp-bg)" />
    <rect x="2" y="2" width="60" height="32" rx="16" fill="url(#kp-shine)" />
    <!-- key head as a port ring -->
    <circle cx="23" cy="32" r="10" stroke="#081210" stroke-width="5" />
    <circle cx="23" cy="32" r="2.5" fill="#081210" />
    <!-- shaft with teeth -->
    <path d="M33 32h18" stroke="#081210" stroke-width="5" stroke-linecap="round" />
    <path d="M44 32v7M51 32v5" stroke="#081210" stroke-width="5" stroke-linecap="round" />
  </svg>
</template>
