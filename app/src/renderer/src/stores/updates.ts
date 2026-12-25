import { defineStore } from 'pinia'
import { computed, ref } from 'vue'
import { api } from '@/lib/api'
import { useSettings } from './settings'
import type { UpdateInfo, UpdateProgress } from '@shared/types'

export type UpdatePhase = 'idle' | 'checking' | 'downloading' | 'installing' | 'ready' | 'error'

export const useUpdates = defineStore('updates', () => {
  const info = ref<UpdateInfo | null>(null)
  const open = ref(false)
  const phase = ref<UpdatePhase>('idle')
  const received = ref(0)
  const total = ref(0)
  const error = ref('')
  const lastChecked = ref<number | null>(null)

  const percent = computed(() => (total.value ? Math.min(100, Math.round((received.value / total.value) * 100)) : 0))
  /** Show the title bar badge unless the user skipped this version. */
  const badge = computed(() => !!info.value && useSettings().settings.updates.skipped !== info.value.version)

  async function init(): Promise<void> {
    api.on('update:available', (u: UpdateInfo) => (info.value = u))
    api.on('update:open', () => (open.value = !!info.value))
    api.on('update:progress', (p: UpdateProgress) => {
      phase.value = p.phase
      if (p.phase === 'downloading') {
        received.value = p.received
        total.value = p.total
      }
    })
    info.value = await api.update.state()
  }

  /** Manual check. Returns the release when there is a newer one. */
  async function check(): Promise<UpdateInfo | null> {
    phase.value = 'checking'
    error.value = ''
    try {
      info.value = await api.update.check()
      lastChecked.value = Date.now()
      phase.value = 'idle'
      return info.value
    } catch (err) {
      phase.value = 'idle'
      throw err
    }
  }

  async function install(): Promise<void> {
    error.value = ''
    received.value = total.value = 0
    phase.value = info.value?.asset && ['appimage', 'deb', 'rpm', 'nsis'].includes(info.value.kind) ? 'downloading' : 'idle'
    try {
      const restart = await api.update.install()
      phase.value = restart ? 'ready' : 'idle'
    } catch (err) {
      phase.value = 'error'
      error.value = (err as Error).message
    }
  }

  async function skip(): Promise<void> {
    if (!info.value) return
    const s = useSettings()
    await s.update({ updates: { ...s.settings.updates, skipped: info.value.version } })
    open.value = false
  }

  return { info, open, phase, received, total, percent, error, lastChecked, badge, init, check, install, skip, restart: () => api.update.restart() }
})
