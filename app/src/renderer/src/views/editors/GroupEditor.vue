<script setup lang="ts">
import { ref } from 'vue'
import { Check, Trash2 } from 'lucide-vue-next'
import Drawer from '@/components/Drawer.vue'
import { useVault } from '@/stores/vault'
import { useUi } from '@/stores/ui'
import { HOST_COLORS } from '@/lib/util'
import type { Group } from '@shared/types'

const props = defineProps<{ id?: string }>()
const emit = defineEmits<{ close: [] }>()
const vault = useVault()
const ui = useUi()
const existing = props.id ? vault.get<Group>(props.id) : undefined
const name = ref(existing?.name ?? '')
const color = ref(existing?.color ?? HOST_COLORS[1])
const error = ref('')

async function save(): Promise<void> {
  if (!name.value.trim()) return void (error.value = 'Name is required')
  await vault.save<Group>({ ...(existing ?? {}), type: 'group', name: name.value.trim(), color: color.value })
  emit('close')
}

async function remove(): Promise<void> {
  if (existing && (await ui.confirm(`Delete group ${existing.name}?`, 'Hosts inside it are kept and moved out of the group.'))) {
    await vault.remove(existing.id)
    if (ui.groupFilter === existing.id) ui.groupFilter = null
    emit('close')
  }
}
</script>

<template>
  <Drawer :title="existing ? 'Edit group' : 'New group'" subtitle="Keep related servers together" @close="emit('close')">
    <div>
      <label class="label">Name</label>
      <input v-model="name" class="input" placeholder="Production" autofocus @keydown.enter="save" />
      <p v-if="error" class="mt-1 text-xs text-rose-400">{{ error }}</p>
    </div>
    <div>
      <label class="label">Color</label>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="c in HOST_COLORS"
          :key="c"
          class="flex size-7 items-center justify-center rounded-full ring-offset-2 ring-offset-ink-850 transition hover:scale-110"
          :class="{ 'ring-2 ring-white/80': color === c }"
          :style="{ background: c }"
          @click="color = c"
        >
          <Check v-if="color === c" class="size-3.5 text-ink-950" :stroke-width="3" />
        </button>
      </div>
    </div>
    <template #footer>
      <button v-if="existing" class="icon-btn text-rose-400 hover:bg-rose-500/15" @click="remove"><Trash2 class="size-4" /></button>
      <div class="flex-1" />
      <button class="btn-ghost" @click="emit('close')">Cancel</button>
      <button class="btn-primary" @click="save">Save group</button>
    </template>
  </Drawer>
</template>
