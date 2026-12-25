import { defineStore } from 'pinia'
import { ref } from 'vue'
import { api } from '@/lib/api'
import { DEFAULT_SYNC_SERVER } from '@shared/meta'
import type { SyncStatus } from '@shared/types'

export const useSync = defineStore('sync', () => {
  const status = ref<SyncStatus>({ state: 'off', signedIn: false, email: '', serverUrl: DEFAULT_SYNC_SERVER, lastSyncedAt: null, error: null })

  async function init(): Promise<void> {
    api.on('sync:status', (s: SyncStatus) => (status.value = s))
    status.value = await api.sync.status()
  }

  async function run<T extends SyncStatus>(p: Promise<T>): Promise<T> {
    try {
      const s = await p
      status.value = s
      return s
    } finally {
      status.value = await api.sync.status()
    }
  }

  return {
    status,
    init,
    register: (server: string, email: string, password: string) => run(api.sync.register(server, email, password)),
    login: (server: string, email: string, password: string) => run(api.sync.login(server, email, password)),
    logout: () => run(api.sync.logout()),
    now: () => run(api.sync.now()),
    deleteAccount: (password: string) => run(api.sync.deleteAccount(password))
  }
})
