import {
  siAlmalinux, siAlpinelinux, siApple, siArchlinux, siCentos, siDebian, siDeepin, siElementary, siEndeavouros,
  siFedora, siFreebsd, siGentoo, siKalilinux, siLinux, siLinuxmint, siManjaro, siNixos, siOpenbsd, siOpensuse,
  siPopos, siRaspberrypi, siRedhat, siRockylinux, siSuse, siUbuntu, siVoidlinux, siZorin, type SimpleIcon
} from 'simple-icons'

// Logos come from Simple Icons (CC0). Brand marks belong to their owners and
// are shown only to tell hosts apart.
const ICONS: Record<string, { icon: SimpleIcon; name: string; bg?: string }> = {
  ubuntu: { icon: siUbuntu, name: 'Ubuntu' },
  debian: { icon: siDebian, name: 'Debian' },
  almalinux: { icon: siAlmalinux, name: 'AlmaLinux', bg: '#0f4266' },
  centos: { icon: siCentos, name: 'CentOS' },
  rocky: { icon: siRockylinux, name: 'Rocky Linux' },
  fedora: { icon: siFedora, name: 'Fedora' },
  rhel: { icon: siRedhat, name: 'Red Hat Enterprise Linux' },
  arch: { icon: siArchlinux, name: 'Arch Linux' },
  alpine: { icon: siAlpinelinux, name: 'Alpine Linux' },
  opensuse: { icon: siOpensuse, name: 'openSUSE' },
  'opensuse-leap': { icon: siOpensuse, name: 'openSUSE Leap' },
  'opensuse-tumbleweed': { icon: siOpensuse, name: 'openSUSE Tumbleweed' },
  sles: { icon: siSuse, name: 'SUSE Linux Enterprise', bg: '#30ba78' },
  linuxmint: { icon: siLinuxmint, name: 'Linux Mint' },
  kali: { icon: siKalilinux, name: 'Kali Linux' },
  manjaro: { icon: siManjaro, name: 'Manjaro' },
  raspbian: { icon: siRaspberrypi, name: 'Raspberry Pi OS' },
  gentoo: { icon: siGentoo, name: 'Gentoo' },
  nixos: { icon: siNixos, name: 'NixOS' },
  void: { icon: siVoidlinux, name: 'Void Linux' },
  pop: { icon: siPopos, name: 'Pop!_OS' },
  elementary: { icon: siElementary, name: 'elementary OS' },
  zorin: { icon: siZorin, name: 'Zorin OS' },
  deepin: { icon: siDeepin, name: 'Deepin' },
  endeavouros: { icon: siEndeavouros, name: 'EndeavourOS' },
  freebsd: { icon: siFreebsd, name: 'FreeBSD' },
  openbsd: { icon: siOpenbsd, name: 'OpenBSD' },
  macos: { icon: siApple, name: 'macOS', bg: '#3a4254' },
  linux: { icon: siLinux, name: 'Linux' }
}
// Distributions without their own logo here use the one they are based on.
const FAMILY: Record<string, string> = { rhel: 'rhel', fedora: 'fedora', debian: 'debian', ubuntu: 'ubuntu', suse: 'opensuse', arch: 'arch' }

export interface OsLogo {
  name: string
  path: string
  bg: string
  fg: string
}

function light(hex: string): boolean {
  const n = parseInt(hex.slice(1), 16)
  const [r, g, b] = [(n >> 16) & 255, (n >> 8) & 255, n & 255]
  return 0.299 * r + 0.587 * g + 0.114 * b > 170
}

/** host.os is "id" or "id:id_like", as found in /etc/os-release. */
export function osLogo(os?: string): OsLogo | null {
  if (!os) return null
  const [id, like] = os.split(':')
  const hit = ICONS[id] || (like ? ICONS[FAMILY[like] ?? like] : undefined) || ICONS.linux
  const bg = hit.bg ?? '#' + hit.icon.hex
  return { name: hit.name, path: hit.icon.path, bg, fg: light(bg) ? '#0b0f17' : '#ffffff' }
}
