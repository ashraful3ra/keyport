import { existsSync, readFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join, resolve } from 'node:path'

export interface ParsedHost {
  alias: string
  hostname: string
  port: number
  user: string
  identityFile?: string
}

/** Minimal ~/.ssh/config reader: Host blocks with HostName, Port, User, IdentityFile. */
export function readSshConfig(): ParsedHost[] {
  const file = join(homedir(), '.ssh', 'config')
  if (!existsSync(file)) return []
  const out: ParsedHost[] = []
  let current: ParsedHost[] = []

  for (const rawLine of readFileSync(file, 'utf8').split(/\r?\n/)) {
    const line = rawLine.trim()
    if (!line || line.startsWith('#')) continue
    const m = line.match(/^(\S+)\s*=?\s*(.+)$/)
    if (!m) continue
    const key = m[1].toLowerCase()
    const value = m[2].replace(/^"|"$/g, '')

    if (key === 'host') {
      current = value
        .split(/\s+/)
        .filter((a) => !/[*?!]/.test(a))
        .map((alias) => ({ alias, hostname: alias, port: 22, user: '' }))
      out.push(...current)
    } else if (key === 'match') {
      current = []
    } else {
      for (const h of current) {
        if (key === 'hostname') h.hostname = value
        else if (key === 'port') h.port = Number(value) || 22
        else if (key === 'user') h.user = value
        else if (key === 'identityfile' && !h.identityFile) {
          h.identityFile = resolve(value.replace(/^~/, homedir()))
        }
      }
    }
  }
  return out
}
