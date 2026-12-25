# Security

KeyPort holds SSH passwords and private keys, so security reports matter a lot.

## Reporting a vulnerability

Please **don't** open a public issue. Report it privately through GitHub instead: **Security → Report a vulnerability** on this repository.

Include the KeyPort version, your distribution and steps to reproduce. You'll get a reply within a few days.

## How KeyPort protects your data

- **Local vault**: hosts, passwords, keys, snippets and history are stored in one file encrypted with Electron `safeStorage`, which uses the system keyring (GNOME Keyring or KWallet through libsecret). The file is written atomically with mode `0600`.
- **No keyring available**: an existing encrypted vault stays locked until the keyring is available. New vaults and legacy plaintext vaults use a `0600` file and show **Not encrypted** in the sidebar. Install `gnome-keyring` or KWallet to enable encryption.
- **Host key verification**: the first connection shows the server's SHA256 fingerprint, and you have to trust it. If a saved key ever changes, KeyPort shows a red warning before it connects.
- **Command history** is read from the screen, not from keystrokes, so passwords typed at a prompt (which aren't echoed) are never saved.
- **Renderer isolation**: the UI runs with `contextIsolation`, `sandbox` and no Node.js access. It can only call a small, fixed set of IPC functions.
- **Links** open in your browser, never inside the app.
- **No telemetry**: KeyPort sends nothing about you, your hosts or how you use it.
- **Cloud sync** (only when you sign in): everything is encrypted on the device with keys derived from your master password (Argon2id + XChaCha20-Poly1305). The server stores ciphertext, a bcrypt hash of a derived login key, and your email. See [docs/SYNC.md](docs/SYNC.md).
- **Update checks**: apart from sync, the only request KeyPort makes on its own is to the GitHub releases API (`api.github.com/repos/ashraful3ra/keyport/releases/latest`), at startup and every 6 hours. It carries only a `KeyPort/<version>` user agent. You can turn it off in **Settings → Updates**.
- **Updates** are downloaded from the GitHub release and checked against the SHA256 digest GitHub publishes for each file. A file that doesn't match is deleted, not installed. `.deb` and `.rpm` updates install only after you enter your password in the system prompt.

## AppImage and the Chromium sandbox

On distributions that block unprivileged user namespaces (Ubuntu 24.04+), an AppImage can't use Chromium's sandbox, so the AppImage launcher starts with `--no-sandbox` there. The `.deb` and `.rpm` packages keep the full sandbox. Prefer them when you can.
