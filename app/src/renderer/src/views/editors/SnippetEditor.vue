<script setup lang="ts">
import { ref } from 'vue'
import { Trash2 } from 'lucide-vue-next'
import Drawer from '@/components/Drawer.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import type { Snippet } from '@shared/types'

const props = defineProps<{ id?: string }>()
const emit = defineEmits<{ close: [] }>()
const vault = useVault()
const ui = useUi()
const existing = props.id ? vault.get<Snippet>(props.id) : undefined
const label = ref(existing?.label ?? '')
const script = ref(existing?.script ?? '')
const error = ref('')

async function save(): Promise<void> {
  if (!label.value.trim() || !script.value.trim()) return void (error.value = 'Name and script are both required')
  await vault.save<Snippet>({ ...(existing ?? {}), type: 'snippet', label: label.value.trim(), script: script.value })
  emit('close')
}

async function remove(): Promise<void> {
  if (existing && (await ui.confirm(`Delete snippet ${existing.label}?`, 'This cannot be undone.'))) {
    await vault.remove(existing.id)
    emit('close')
  }
}
</script>

<template>
  <Drawer :title="existing ? 'Edit snippet' : 'New snippet'" subtitle="Commands you run often, one click away" @close="emit('close')">
    <div>
      <label class="label">Name</label>
      <input v-model="label" class="input" placeholder="Update packages" autofocus />
    </div>
    <div>
      <label class="label">Script</label>
      <textarea v-model="script" class="input" rows="10" placeholder="sudo apt update && sudo apt upgrade -y" spellcheck="false" />
      <p class="mt-1.5 text-xs text-ink-400">Each line is sent to the terminal followed by Enter.</p>
    </div>
    <p v-if="error" class="text-xs text-rose-400">{{ error }}</p>
    <template #footer>
      <button v-if="existing" class="icon-btn text-rose-400 hover:bg-rose-500/15" @click="remove"><Trash2 class="size-4" /></button>
      <div class="flex-1" />
      <button class="btn-ghost" @click="emit('close')">Cancel</button>
      <button class="btn-primary" @click="save">Save snippet</button>
    </template>
  </Drawer>
</template>
