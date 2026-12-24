#!/usr/bin/env bash
# Rebuilds the native modules (node-pty, cpu-features) for Electron
# against glibc 2.28 using Zig as the C/C++ compiler. The result runs on
# AlmaLinux/RHEL/Rocky 8+, Ubuntu 20.04+, Debian 11+ and current Fedora,
# no matter how new the build machine is.
#
# Needs: zig 0.13+ on PATH (or ZIG=/path/to/zig), python3, make.
set -euo pipefail
cd "$(dirname "$0")/.."

ZIG="${ZIG:-zig}"
GLIBC="${GLIBC_TARGET:-2.28}"
TARGET="x86_64-linux-gnu.${GLIBC}"
ELECTRON_VERSION="$(node -p "require('electron/package.json').version")"
command -v "$ZIG" >/dev/null || { echo "zig not found: install it or set ZIG=/path/to/zig" >&2; exit 1; }

# Small wrappers, because node-gyp passes CC/CXX through a shell
WRAP="$(mktemp -d)"
trap 'rm -rf "$WRAP"' EXIT
printf '#!/bin/sh\nexec "%s" cc -target %s "$@"\n' "$(command -v "$ZIG")" "$TARGET" > "$WRAP/cc"
printf '#!/bin/sh\nexec "%s" c++ -target %s "$@"\n' "$(command -v "$ZIG")" "$TARGET" > "$WRAP/c++"
printf '#!/bin/sh\nexec "%s" ar "$@"\n' "$(command -v "$ZIG")" > "$WRAP/ar"
chmod +x "$WRAP"/*

export CC="$WRAP/cc" CXX="$WRAP/c++" AR="$WRAP/ar" LINK="$WRAP/c++"
export npm_config_runtime=electron npm_config_target="$ELECTRON_VERSION" npm_config_disturl=https://electronjs.org/headers

# ssh2's optional native crypto needs OpenSSL headers and Electron ships BoringSSL.
# ssh2 falls back to its JavaScript implementation, so it is left out of packages.
rm -rf node_modules/ssh2/lib/protocol/crypto/build

for mod in node_modules/node-pty node_modules/cpu-features; do
  [ -f "$mod/binding.gyp" ] || continue
  echo "==> building $mod for Electron $ELECTRON_VERSION, glibc $GLIBC"
  (cd "$mod" && npx --yes node-gyp rebuild --release >/dev/null)
done

echo "==> highest glibc symbol needed by each module (must be <= $GLIBC)"
fail=0
for f in $(find node_modules/node-pty node_modules/cpu-features -path '*/build/Release/*.node' -not -path '*obj.target*'); do
  need="$(objdump -T "$f" | grep -o 'GLIBC_[0-9.]*' | sed 's/GLIBC_//' | sort -uV | tail -1)"
  echo "   $f -> $need"
  if [ "$(printf '%s\n%s\n' "$need" "$GLIBC" | sort -V | tail -1)" != "$GLIBC" ]; then fail=1; fi
done
[ "$fail" = 0 ] || { echo "a module needs a newer glibc than $GLIBC" >&2; exit 1; }
echo "==> native modules ready"
