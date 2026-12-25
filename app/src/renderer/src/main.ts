import { createApp } from 'vue'
import { createPinia } from 'pinia'
import '@fontsource-variable/inter'
import '@fontsource-variable/jetbrains-mono'
import '@xterm/xterm/css/xterm.css'
import './styles.css'
import App from './App.vue'

import { useUi } from './stores/ui'

const app = createApp(App).use(createPinia())

// Never fail silently: show anything that goes wrong as an error toast.
function report(err: unknown): void {
  console.error(err)
  const message = err instanceof Error ? err.message : String(err)
  try {
    useUi().toast('error', 'Something went wrong', message)
  } catch {
    /* store not ready */
  }
}
app.config.errorHandler = (err) => report(err)
window.addEventListener('unhandledrejection', (e) => report(e.reason))

app.mount('#app')
