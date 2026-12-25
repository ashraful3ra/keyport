import { defineStore } from 'pinia'
import { ref } from 'vue'
import { api } from '@/lib/api'
import type { HistoryEntry } from '@shared/types'

export const useHistory = defineStore('history', () => {
  const entries = ref<HistoryEntry[]>([])

  async function load(): Promise<void> {
    entries.value = await api.history.list()
  }
  // Synced history arrives with vault changes from other devices.
  api.on('vault:changed', (p: { source?: string } | null) => {
    if (p?.source === 'sync') void load()
  })

  async function add(command: string, hostId: string, hostLabel: string): Promise<void> {
    const saved = await api.history.add(command, hostId, hostLabel)
    if (!saved) return
    entries.value = [saved, ...entries.value.filter((e) => e.id !== saved.id)]
  }

  async function remove(ids: string[]): Promise<void> {
    await api.history.remove(ids)
    entries.value = entries.value.filter((e) => !ids.includes(e.id))
  }

  async function clear(): Promise<void> {
    await api.history.clear()
    entries.value = []
  }

  /** Most recent unique commands for one host ('' = local terminal). */
  function forHost(hostId: string, limit = 12): HistoryEntry[] {
    return entries.value.filter((e) => e.hostId === hostId).slice(0, limit)
  }

  return { entries, load, add, remove, clear, forHost }
})
