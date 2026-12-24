# Contributing to KeyPort

Thanks for helping! Bug reports, ideas, translations and pull requests are all welcome.

## Development setup

You need Node.js 22+ (24 recommended), npm, python3, make and a C++ compiler (`build-essential` on Ubuntu/Debian, `gcc-c++ make` on Fedora/AlmaLinux).

```bash
git clone https://github.com/ashraful3ra/keyport.git
cd keyport/app
npm install
npm run dev
```

On Ubuntu 24.04 and newer, the Electron binary in `node_modules` can't use the Chromium sandbox (AppArmor blocks unprivileged user namespaces for unknown binaries). For local development, start it with:

```bash
npm run dev:nosandbox
```

Installed `.deb` and `.rpm` packages don't need this, because they ship an AppArmor profile and the SUID sandbox helper.

## Project layout

```
app/
  src/main/        Electron main process: vault, SSH, SFTP, tunnels, local PTY
  src/preload/     the safe bridge between the page and the main process
  src/renderer/    Vue 3 UI (Pinia stores, views, components)
  src/shared/      types shared by both sides
  build/           icons and packaging hooks
  scripts/         native module build for old glibc
docs/              design documents
```

## Before you open a pull request

```bash
npm run typecheck
npm run build
```

- Keep pull requests focused: one feature or fix per PR.
- Match the existing style: TypeScript strict mode, Vue `<script setup>`, Tailwind classes.
- Never log passwords, private keys or vault contents.
- UI text is short and clear English.

## Building release packages

```bash
# once: install zig (https://ziglang.org/download/) so native modules target glibc 2.28
npm run native:linux
npm run dist:linux        # AppImage, .deb, .rpm and .tar.gz in app/dist
```

Building the `.rpm` needs `rpmbuild` (`sudo apt install rpm` on Ubuntu).

## Reporting security issues

Please don't open a public issue for security problems. See [SECURITY.md](SECURITY.md).
