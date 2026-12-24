export const HOST_COLORS = [
  '#17c8ae',
  '#6aa8ff',
  '#a78bfa',
  '#f472b6',
  '#fb923c',
  '#facc15',
  '#4ade80',
  '#f87171',
  '#94a3b8'
]

/** Stable color for a host without a chosen color. */
export function colorFor(seed: string, chosen?: string): string {
  if (chosen) return chosen
  let h = 0
  for (const c of seed) h = (h * 31 + c.charCodeAt(0)) >>> 0
  return HOST_COLORS[h % (HOST_COLORS.length - 1)]
}

export function initials(label: string): string {
  const words = label.replace(/[^a-zA-Z0-9 .-]/g, '').split(/[\s.-]+/).filter(Boolean)
  if (!words.length) return '?'
  if (words.length === 1) return words[0].slice(0, 2).toUpperCase()
  return (words[0][0] + words[1][0]).toUpperCase()
}

export function formatBytes(n: number): string {
  if (n < 1024) return `${n} B`
  const units = ['KB', 'MB', 'GB', 'TB']
  let v = n / 1024
  let i = 0
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024
    i++
  }
  return `${v.toFixed(v < 10 ? 1 : 0)} ${units[i]}`
}

export function timeAgo(ts?: number | null): string {
  if (!ts) return 'never'
  const s = Math.floor((Date.now() - ts) / 1000)
  if (s < 60) return 'just now'
  const m = Math.floor(s / 60)
  if (m < 60) return `${m}m ago`
  const h = Math.floor(m / 60)
  if (h < 24) return `${h}h ago`
  const d = Math.floor(h / 24)
  if (d < 30) return `${d}d ago`
  return new Date(ts).toLocaleDateString()
}

export function formatDate(ts: number): string {
  return new Date(ts).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })
}

/** Parses "user@host:port", "host:port", "ssh user@host -p 2222". */
export function parseQuickConnect(input: string): { username: string; address: string; port: number } | null {
  let s = input.trim().replace(/^ssh\s+/, '')
  let port = 22
  const p = s.match(/\s-p\s*(\d+)/)
  if (p) {
    port = Number(p[1])
    s = s.replace(p[0], '').trim()
  }
  const m = s.match(/^(?:([^@\s]+)@)?(\[[^\]]+\]|[a-zA-Z0-9._-]+)(?::(\d+))?$/)
  if (!m) return null
  const address = m[2].replace(/^\[|\]$/g, '')
  if (!address.includes('.') && !address.includes(':') && address !== 'localhost' && !m[1]) return null
  return { username: m[1] ?? '', address, port: m[3] ? Number(m[3]) : port }
}

export function uid(): string {
  return crypto.randomUUID()
}
