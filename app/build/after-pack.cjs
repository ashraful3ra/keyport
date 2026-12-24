// AppImage only: wrap the binary in a small launcher.
//
// Chromium needs unprivileged user namespaces for its sandbox. Ubuntu 24.04+
// blocks them through AppArmor unless a profile allows the binary, and an
// AppImage cannot ship a profile or a SUID helper (it is mounted nosuid).
// The .deb and .rpm install both, so they keep the full sandbox and do not
// get this launcher. Inside an AppImage we start with --no-sandbox only when
// user namespaces are not available.
const fs = require('node:fs')
const path = require('node:path')

exports.default = async function afterPack(context) {
  if (context.electronPlatformName !== 'linux' || process.env.KEYPORT_APPIMAGE !== '1') return
  const exe = context.packager.executableName
  const dir = context.appOutDir
  const real = path.join(dir, exe)
  fs.renameSync(real, path.join(dir, `${exe}.bin`))
  fs.writeFileSync(
    real,
    `#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
NEEDS_FLAG=0
if [ "$(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2>/dev/null)" = "1" ]; then NEEDS_FLAG=1; fi
if [ "$(cat /proc/sys/kernel/unprivileged_userns_clone 2>/dev/null)" = "0" ]; then NEEDS_FLAG=1; fi
if [ "$(cat /proc/sys/user/max_user_namespaces 2>/dev/null)" = "0" ]; then NEEDS_FLAG=1; fi
if [ "$NEEDS_FLAG" = "1" ]; then
  exec "$HERE/${exe}.bin" --no-sandbox "$@"
fi
exec "$HERE/${exe}.bin" "$@"
`,
    { mode: 0o755 }
  )
}
