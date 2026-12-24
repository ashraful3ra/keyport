<script setup lang="ts">
import { nextTick, reactive, ref, watch } from 'vue'
import { TriangleAlert } from 'lucide-vue-next'
import { useUi } from '@/stores/ui'

const ui = useUi()
const values = reactive<Record<string, string>>({})
const firstInput = ref<HTMLInputElement[]>()
const confirmBtn = ref<HTMLButtonElement>()

watch(
  () => ui.dialog,
  async (d) => {
    for (const k of Object.keys(values)) delete values[k]
    if (!d) return
    for (const f of d.fields ?? []) values[f.key] = f.value ?? ''
    await nextTick()
    if (firstInput.value?.[0]) firstInput.value[0].focus()
    else confirmBtn.value?.focus()
  }
)

function submit(): void {
  ui.closeDialog({ ...values })
}
</script>

<template>
  <Teleport to="body">
    <div v-if="ui.dialog" data-modal-open class="fixed inset-0 z-[80] flex items-center justify-center p-6" @keydown.esc="ui.closeDialog(null)">
      <div class="absolute inset-0 animate-fade-in bg-ink-950/60 backdrop-blur-sm" @click="ui.closeDialog(null)" />
      <form
        class="relative w-full max-w-md animate-pop rounded-2xl border border-ink-600 bg-ink-800 p-6 shadow-2xl shadow-black/60"
        @submit.prevent="submit"
      >
        <div class="flex gap-4">
          <div v-if="ui.dialog.danger" class="flex size-10 shrink-0 items-center justify-center rounded-full bg-rose-500/15">
            <TriangleAlert class="size-5 text-rose-400" />
          </div>
          <div class="min-w-0 flex-1">
            <h3 class="text-[15px] font-semibold text-ink-100">{{ ui.dialog.title }}</h3>
            <p v-if="ui.dialog.message" class="mt-1 text-[13px] leading-relaxed text-ink-300">{{ ui.dialog.message }}</p>
          </div>
        </div>
        <div v-if="ui.dialog.fields?.length" class="mt-5 space-y-3">
          <div v-for="f in ui.dialog.fields" :key="f.key">
            <label class="label">{{ f.label }}</label>
            <input
              ref="firstInput"
              v-model="values[f.key]"
              class="input"
              :type="f.type ?? 'text'"
              :placeholder="f.placeholder"
              autocomplete="off"
              spellcheck="false"
            />
          </div>
        </div>
        <div class="mt-6 flex justify-end gap-2">
          <button type="button" class="btn-ghost" @click="ui.closeDialog(null)">Cancel</button>
          <button ref="confirmBtn" type="submit" :class="ui.dialog.danger ? 'btn-danger' : 'btn-primary'">
            {{ ui.dialog.confirmText ?? 'OK' }}
          </button>
        </div>
      </form>
    </div>
  </Teleport>
</template>
