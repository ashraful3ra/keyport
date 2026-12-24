import { defineStore } from 'pinia'
import { ref } from 'vue'
import type { HostKeyPrompt } from '@shared/types'

export type Section = 'hosts' | 'keychain' | 'forwards' | 'snippets' | 'history' | 'knownhosts' | 'settings' | 'about'

export interface Toast {
  id: number
  kind: 'success' | 'error' | 'info'
  title: string
  message?: string
}

export interface DialogField {
  key: string
  label: string
  type?: 'text' | 'password'
  value?: string
  placeholder?: string
}

export interface DialogRequest {
  title: string
  message?: string
  confirmText?: string
  danger?: boolean
  fields?: DialogField[]
  resolve: (values: Record<string, string> | null) => void
}

export type DrawerState =
  | { kind: 'host'; id?: string; preset?: Record<string, unknown> }
  | { kind: 'group'; id?: string }
  | { kind: 'key'; id?: string }
  | { kind: 'snippet'; id?: string }
  | { kind: 'forward'; id?: string }
  | null

let toastSeq = 0

export const useUi = defineStore('ui', () => {
  const section = ref<Section>('hosts')
  const drawer = ref<DrawerState>(null)
  const toasts = ref<Toast[]>([])
  const dialog = ref<DialogRequest | null>(null)
  const hostKeyPrompts = ref<HostKeyPrompt[]>([])
  const groupFilter = ref<string | null>(null)

  function toast(kind: Toast['kind'], title: string, message?: string): void {
    const id = ++toastSeq
    toasts.value.push({ id, kind, title, message })
    setTimeout(() => dismiss(id), kind === 'error' ? 6000 : 3200)
  }

  function dismiss(id: number): void {
    toasts.value = toasts.value.filter((t) => t.id !== id)
  }

  function ask(req: Omit<DialogRequest, 'resolve'>): Promise<Record<string, string> | null> {
    return new Promise((resolve) => {
      dialog.value = { ...req, resolve }
    })
  }

  async function confirm(title: string, message: string, confirmText = 'Delete', danger = true): Promise<boolean> {
    return (await ask({ title, message, confirmText, danger })) !== null
  }

  function closeDialog(values: Record<string, string> | null): void {
    dialog.value?.resolve(values)
    dialog.value = null
  }

  function open(state: DrawerState): void {
    drawer.value = state
  }

  return {
    section,
    drawer,
    toasts,
    dialog,
    hostKeyPrompts,
    groupFilter,
    toast,
    dismiss,
    ask,
    confirm,
    closeDialog,
    open
  }
})
