import type { KeyPortApi } from './index'

declare global {
  interface Window {
    keyport: KeyPortApi
  }
}

export {}
