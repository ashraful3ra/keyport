<script setup lang="ts">
import { Copy, KeyRound, Pencil, Plus, Trash2, EllipsisVertical } from 'lucide-vue-next'
import PageHeader from './PageHeader.vue'
import EmptyState from '@/components/EmptyState.vue'
import Menu, { type MenuItem } from '@/components/Menu.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { timeAgo } from '@/lib/util'
import type { SshKey } from '@shared/types'

const vault = useVault()
const ui = useUi()
const usage = (k: SshKey) => vault.hosts.filter((h) => h.keyId === k.id).length

async function copy(k: SshKey): Promise<void> {
  await navigator.clipboard.writeText(k.publicKey)
  ui.toast('success', 'Public key copied', 'Paste it into ~/.ssh/authorized_keys on the server.')
}

function menu(k: SshKey): (MenuItem | 'divider')[] {
  return [
    { label: 'Copy public key', icon: Copy, action: () => copy(k) },
    { label: 'Edit', icon: Pencil, action: () => ui.open({ kind: 'key', id: k.id }) },
    'divider',
    {
      label: 'Delete',
      icon: Trash2,
      danger: true,
      action: async () => {
        if (await ui.confirm(`Delete key ${k.label}?`, usage(k) ? `${usage(k)} host(s) use this key.` : 'This cannot be undone.')) await vault.remove(k.id)
      }
    }
  ]
}
</script>

<template>
  <div class="flex h-full flex-col">
    <PageHeader title="Keychain" text="SSH keys stored in your encrypted vault">
      <button class="btn-primary" @click="ui.open({ kind: 'key' })"><Plus class="size-4" /> New Key</button>
    </PageHeader>
    <div class="flex flex-1 flex-col overflow-y-auto px-8 py-6">
      <EmptyState v-if="!vault.keys.length" :icon="KeyRound" title="No keys yet" text="Generate an Ed25519 key in one click, or import the keys you already use from ~/.ssh.">
        <button class="btn-primary" @click="ui.open({ kind: 'key' })"><Plus class="size-4" /> New Key</button>
      </EmptyState>
      <div v-else class="grid grid-cols-[repeat(auto-fill,minmax(280px,1fr))] gap-3">
        <Menu v-for="k in vault.keys" :key="k.id" :items="menu(k)">
          <template #default="{ show }">
            <div class="group flex cursor-pointer items-start gap-3.5 rounded-xl border border-ink-700 bg-ink-800 p-4 transition hover:-translate-y-px hover:border-ink-500 hover:bg-ink-750 hover:shadow-lg hover:shadow-black/20" @click="ui.open({ kind: 'key', id: k.id })" @contextmenu="show">
              <div class="flex size-10 shrink-0 items-center justify-center rounded-lg bg-amber-400/12">
                <KeyRound class="size-5 text-amber-300" />
              </div>
              <div class="min-w-0 flex-1">
                <p class="truncate font-semibold text-ink-100">{{ k.label }}</p>
                <div class="mt-1 flex flex-wrap items-center gap-1.5">
                  <span class="chip">{{ k.keyType }}</span>
                  <span v-if="k.passphrase" class="chip">passphrase</span>
                </div>
                <p class="mt-2 text-[11px] text-ink-400">
                  {{ usage(k) ? `Used by ${usage(k)} host${usage(k) > 1 ? 's' : ''}` : 'Not used yet' }} · added {{ timeAgo(k.createdAt) }}
                </p>
              </div>
              <div class="flex gap-0.5 opacity-0 transition group-hover:opacity-100">
                <button class="icon-btn size-7" title="Copy public key" @click.stop="copy(k)"><Copy class="size-3.5" /></button>
                <button class="icon-btn size-7" @click.stop="show"><EllipsisVertical class="size-4" /></button>
              </div>
            </div>
          </template>
        </Menu>
      </div>
    </div>
  </div>
</template>
