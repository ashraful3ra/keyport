import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { api } from '@/lib/api'
import type { Group, Host, KnownHost, PortForward, Snippet, SshKey, VaultItem } from '@shared/types'

export const useVault = defineStore('vault', () => {
  const items = ref<VaultItem[]>([])
  const loaded = ref(false)
  const encrypted = ref(true)

  const byType = <T extends VaultItem>(type: T['type']) =>
    computed(() => items.value.filter((i): i is T => i.type === type))

  const hosts = byType<Host>('host')
  const groups = byType<Group>('group')
  const keys = byType<SshKey>('key')
  const snippets = byType<Snippet>('snippet')
  const forwards = byType<PortForward>('forward')
  const knownHosts = byType<KnownHost>('knownhost')

  async function load(): Promise<void> {
    items.value = await api.vault.list()
    if (!loaded.value) {
      encrypted.value = (await api.vault.info()).encrypted
      api.on('vault:changed', () => void load())
    }
    loaded.value = true
  }

  async function save<T extends VaultItem>(item: Partial<T> & { type: T['type'] }): Promise<T> {
    const saved = await api.vault.upsert<T>(item)
    await load()
    return saved
  }

  async function remove(id: string): Promise<void> {
    await api.vault.remove(id)
    await load()
  }

  function get<T extends VaultItem>(id?: string | null): T | undefined {
    return id ? (items.value.find((i) => i.id === id) as T | undefined) : undefined
  }

  return { items, loaded, encrypted, hosts, groups, keys, snippets, forwards, knownHosts, load, save, remove, get }
})
