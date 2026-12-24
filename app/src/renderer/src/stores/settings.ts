import { defineStore } from 'pinia'
import { ref } from 'vue'
import { api } from '@/lib/api'
import { DEFAULT_SETTINGS, type Settings } from '@shared/types'

export const useSettings = defineStore('settings', () => {
  const settings = ref<Settings>(structuredClone(DEFAULT_SETTINGS))

  async function load(): Promise<void> {
    settings.value = await api.settings.get()
  }

  async function update(patch: Partial<Settings>): Promise<void> {
    settings.value = { ...settings.value, ...patch }
    settings.value = await api.settings.set(JSON.parse(JSON.stringify(patch)))
  }

  return { settings, load, update }
})
