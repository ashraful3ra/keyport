<div align="center">

<img src="docs/logo.png" width="112" alt="KeyPort logo" />

# KeyPort

**A free and open source SSH client for Linux, Windows and Android.**<br/>
Save your servers, connect in one click, move files over SFTP, run tunnels, reuse snippets and find any command you ran before.

[![Release](https://img.shields.io/github/v/release/ashraful3ra/keyport?color=17c8ae)](https://github.com/ashraful3ra/keyport/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/license-GPL--3.0-17c8ae)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20Windows%20%7C%20Android-17c8ae)

[**Download**](https://github.com/ashraful3ra/keyport/releases/latest) · [Features](#features) · [Android](#-android-app) · [Install](#install) · [Build from source](#build-from-source) · [Roadmap](#roadmap)

<img src="docs/screenshots/hosts.png" alt="KeyPort hosts screen" width="900" />

</div>

---

## Why KeyPort?

Most good-looking SSH clients are closed source, want an account and keep your server list on someone else's cloud. KeyPort is different:

- **Open source (GPL-3.0)**: read every line that touches your keys.
- **No account, no telemetry**: it works fully offline.
- **Your data stays yours**: the vault is encrypted with your system keyring.
- **End-to-end encrypted cloud sync**: your vault on every device, readable only by you ([how it works](docs/SYNC.md)).
- **Works on every major distro**: one build runs on Ubuntu, Debian, Fedora, AlmaLinux, Rocky and RHEL. Windows and Android too.

## Features

### 🖥️ Hosts and groups
- Save hosts with a label, address, port, user, tags and a color
- **OS logos**: KeyPort reads `/etc/os-release` when you connect and shows Ubuntu, Debian, AlmaLinux, Rocky, Fedora, Arch, Raspberry Pi OS and many more on the host card
- **One click connects**; the ⋮ menu has SSH, SFTP, edit, duplicate, move to group and delete
- Organize hosts in colored **groups**
- **Recent** hosts row for quick access
- Search everything with <kbd>Ctrl</kbd>+<kbd>K</kbd>
- **Quick connect**: type `user@host:port` (or `ssh user@host -p 2222`) and press Enter
- **Import from `~/.ssh/config`**, including identity files

### 💻 Terminal
- SSH and **local terminal** tabs (your login shell through a real PTY)
- Auth with a **password**, an **SSH key** (with passphrase) or your **ssh-agent**, plus keyboard-interactive
- **Colorful output**: errors, warnings, success words, IPv4/IPv6 addresses, URLs, dates, UUIDs and MAC addresses are highlighted automatically. Programs that print their own colors, and full-screen apps like vim or htop, are left untouched.
- 4 terminal themes, bundled JetBrains Mono font, adjustable size, line height and cursor
- Find in terminal (<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd>), clickable links (<kbd>Ctrl</kbd>+click)
- Copy / paste with <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd> / <kbd>V</kbd>, optional copy-on-select, right-click to copy or paste
- **Side panel** next to the terminal with this host's history, your snippets and the themes: click to paste, ▶ to run
- **Auto reconnect**: when a connection drops, KeyPort tries again with a countdown (up to 6 times), or retry right away
- Startup snippet per host, keep-alive, one-click reconnect (or press Enter when a session ends)

<img src="docs/screenshots/terminal.png" alt="Terminal with the history side panel" width="900" />

### 🪟 Split panes
- Split a tab **right** or **down**, up to 4 terminals side by side, each in its own card
- Maximize one pane and restore it, close panes one by one

<img src="docs/screenshots/split-panes.png" alt="Two terminals side by side" width="900" />

### 📂 SFTP
- Browse remote files with breadcrumbs or type a path
- **Drag and drop** files from your desktop to upload
- Download, rename, delete (folders recursively), make folders, copy paths
- Transfer progress, hidden-file toggle

<img src="docs/screenshots/sftp.png" alt="SFTP file browser" width="900" />

### 🔀 Port forwarding
- **Local** (`-L`), **remote** (`-R`) and **dynamic SOCKS5** (`-D`) tunnels
- Start and stop each rule with a switch, with live status

<img src="docs/screenshots/port-forwarding.png" alt="Port forwarding" width="900" />

### 🔑 Keychain
- Generate **Ed25519**, **ECDSA** or **RSA 4096** keys in one click, optionally with a passphrase
- Import a key file or paste a key, then copy the public key for `authorized_keys`
- See which hosts use each key

### 🧩 Snippets and 🕘 command history
- Save commands as snippets and run them in any open terminal
- **Command history**: every command you run is saved per host, searchable, and can be run again, copied or turned into a snippet
- History reads the command from the screen, not from your keystrokes, so **passwords you type are never saved**

<img src="docs/screenshots/history.png" alt="Command history" width="900" />

### 🛡️ Security
- **Encrypted vault** using the system keyring (GNOME Keyring / KWallet via libsecret)
- **Host key verification** with SHA256 fingerprints and a loud warning if a key changes
- **Known hosts** manager
- Sandboxed, context-isolated UI with no Node.js access

### ☁️ Cloud sync
- **End-to-end encrypted** sync of hosts, groups, keys, snippets, port forwards and known hosts between your devices
- Your master password never leaves the device: items are sealed with XChaCha20-Poly1305 under keys derived with Argon2id, so the server only stores ciphertext
- Create an account right from the app (**Settings → Cloud Sync**). The default server is `coderxbd.com`, or enter your own
- Optional, encrypted command history sync, device list, storage usage, and sign out or delete the account any time
- Details in [docs/SYNC.md](docs/SYNC.md)

### 🔔 Updates
- Checks GitHub for a new release at startup and every 6 hours, and shows a **desktop notification** plus an **Update** button in the title bar
- **One-click update** in the same format you installed: the AppImage replaces itself, `.deb` and `.rpm` install through your system's password prompt (`pkexec`)
- Every download is checked against the SHA256 that GitHub publishes for the release before it is installed
- Shows the release notes, and lets you skip a version or turn checks off in **Settings → Updates**

More in [SECURITY.md](SECURITY.md).

### 📱 Android app
- Sign in with the same sync account and your hosts, keys and snippets are on your phone, end-to-end encrypted
- SSH terminal with a key row (Esc, Tab, Ctrl, Alt, arrows), a History and Snippets sheet, copy and paste, and text size
- Tap a host to connect, OS logos, groups, recent hosts, and pull down to sync
- Generate Ed25519 keys or paste your own, and copy the public key in one tap
- Auto reconnect with a countdown, and updates from GitHub in a popup
- SFTP and port forwarding are not in the Android app yet

| Hosts | Terminal | Keychain | Settings |
|---|---|---|---|
| <img src="docs/screenshots/android-hosts.png" alt="Android hosts" width="200" /> | <img src="docs/screenshots/android-terminal.png" alt="Android terminal" width="200" /> | <img src="docs/screenshots/android-keychain.png" alt="Android keychain" width="200" /> | <img src="docs/screenshots/android-settings.png" alt="Android settings" width="200" /> |

## Screenshots

| Host editor | Keychain |
|---|---|
| <img src="docs/screenshots/host-editor.png" alt="Host editor" /> | <img src="docs/screenshots/keychain.png" alt="Keychain" /> |

| Settings | About |
|---|---|
| <img src="docs/screenshots/settings.png" alt="Settings" /> | <img src="docs/screenshots/about.png" alt="About" /> |

## Install

Download the file for your system from the [**latest release**](https://github.com/ashraful3ra/keyport/releases/latest).

| Distribution | File | Install |
|---|---|---|
| Ubuntu, Debian, Linux Mint, Pop!_OS | `keyport_x.y.z_amd64.deb` | `sudo apt install ./keyport_*_amd64.deb` |
| AlmaLinux, Rocky, RHEL 8+, Fedora | `keyport-x.y.z.x86_64.rpm` | `sudo dnf install ./keyport-*.x86_64.rpm` |
| Any distro | `KeyPort-x.y.z-x86_64.AppImage` | `chmod +x KeyPort-*.AppImage && ./KeyPort-*.AppImage` |
| Any distro (portable) | `keyport-x.y.z.tar.gz` | extract and run `./keyport` |
| **Windows 10/11** (installer) | `KeyPort-Setup-x.y.z.exe` | run it; installs for your user, no admin needed |
| **Windows 10/11** (portable) | `KeyPort-x.y.z-portable.exe` | run it from anywhere, nothing is installed |
| **Android 7+** | `KeyPort-x.y.z-android.apk` | open it on the phone and allow installing apps from your browser or files app |

**Notes**

- `.deb` and `.rpm` are recommended: they add KeyPort to your app menu and keep Chromium's full sandbox (they install an AppArmor profile for Ubuntu 24.04+).
- The AppImage needs FUSE 2. On Ubuntu 22.04+: `sudo apt install libfuse2t64` (or `libfuse2` on older releases). On distros that block unprivileged user namespaces, the AppImage starts with `--no-sandbox`.
- **Android**: the app syncs with the same account as the desktop, end to end encrypted. It checks GitHub for new versions and installs them from a popup. Android builds are in their own releases (tagged `android-v…`), so look past the latest desktop release if you don't see the APK. SFTP and port forwarding aren't in the Android app yet.
- **Windows**: the `.exe` files aren't code-signed yet, so SmartScreen may say "Windows protected your PC". Click **More info → Run anyway**. On Windows the vault is encrypted with Windows Data Protection (DPAPI), the local terminal opens PowerShell, and agent auth uses the Windows OpenSSH agent.
- To keep the vault encrypted on Linux you need a keyring service. GNOME and KDE already have one. On minimal systems, install `gnome-keyring`.

**Updating**: from 0.2.0 on, KeyPort tells you when a new version is out and updates itself in one click. Versions 0.1.0 and 0.1.1 don't have the updater, so install 0.2.0 or later once by hand.

**Supported**: Ubuntu 20.04+, Debian 11+, Linux Mint 20+, Fedora 38+, AlmaLinux / Rocky / RHEL 8 and 9 (glibc 2.28 or newer), x86_64, X11 or Wayland. On openSUSE, Arch and other distros, use the AppImage or the tar.gz.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Search hosts / quick connect | <kbd>Ctrl</kbd>+<kbd>K</kbd> |
| New host | <kbd>Ctrl</kbd>+<kbd>N</kbd> |
| New local terminal | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>T</kbd> |
| Close tab | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>W</kbd> |
| Next / previous tab | <kbd>Ctrl</kbd>+<kbd>Tab</kbd> / <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>Tab</kbd> |
| Back to the vault | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd> |
| Copy / paste in terminal | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>C</kbd> / <kbd>V</kbd> |
| Find in terminal | <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>F</kbd> |
| Close a drawer or dialog | <kbd>Esc</kbd> |

## Build from source

Requirements: Node.js 22+ (24 recommended), npm, python3, make and a C++ compiler.

```bash
git clone https://github.com/ashraful3ra/keyport.git
cd keyport/app
npm install
npm run dev              # Ubuntu 24.04+: npm run dev:nosandbox
```

Release packages:

```bash
# Native modules are compiled with Zig against glibc 2.28,
# so the packages run on AlmaLinux 8 as well as the newest Ubuntu.
# Install zig 0.13+ from https://ziglang.org/download/ first.
npm run native:linux
npm run dist:linux       # app/dist: AppImage, .deb, .rpm (needs rpmbuild), .tar.gz
```

Pushing a `v*` tag builds every package on GitHub Actions and attaches them to the release.

### Tech stack

| Part | Built with |
|---|---|
| Desktop shell | Electron 45, electron-vite, electron-builder |
| UI | Vue 3, Pinia, Tailwind CSS 4, lucide icons, Inter and JetBrains Mono |
| Terminal | xterm.js 6 (fit, search and web-links addons) |
| SSH, SFTP, tunnels | ssh2 |
| Local shell | node-pty |
| Vault encryption | Electron safeStorage (libsecret) |

### Project layout

```
app/
  src/main/          Electron main process: vault, SSH, SFTP, tunnels, PTY, ~/.ssh/config import, updater
  src/preload/       safe bridge between the UI and the main process
  src/renderer/      Vue UI: stores, views, components, terminal highlighter
  src/shared/        types and app metadata used by both sides
  build/             icons and packaging hooks
  scripts/           native module build for glibc 2.28
docs/                sync protocol, screenshots
```

## Roadmap

- [x] Hosts, groups, tags, search, quick connect, `~/.ssh/config` import
- [x] SSH terminal with password, key and agent auth
- [x] Local terminal
- [x] SFTP browser with drag and drop
- [x] Local, remote and SOCKS5 port forwarding
- [x] Keychain with key generation
- [x] Snippets
- [x] Command history
- [x] Colorful output highlighting and terminal themes
- [x] Host key verification and an encrypted vault
- [x] Linux packages: AppImage, deb, rpm, tar.gz
- [x] Update notifications and one-click updates
- [x] **End-to-end encrypted cloud sync** ([how it works](docs/SYNC.md))
- [ ] Split panes
- [ ] Jump hosts (ProxyJump)
- [x] Windows build (installer and portable)
- [x] Android app (Flutter) that syncs with the same vault
- [ ] SFTP and port forwarding on Android
- [ ] macOS build

## Contributing

Issues and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Please report security problems privately, as described in [SECURITY.md](SECURITY.md).

## License

KeyPort is free software, released under the [GNU General Public License v3.0 or later](LICENSE).

## Author

Created and maintained by **[Ashraful Islam](https://github.com/ashraful3ra)**.

If KeyPort is useful to you, please ⭐ the repository: it helps other people find it.
