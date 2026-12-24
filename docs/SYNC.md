# Cloud sync design (planned)

Cloud sync isn't built yet. This document describes the design, and the app already stores the fields it needs.

## Goals

- Sync hosts, groups, keys, snippets, port forwarding rules, known hosts and command history between devices (Linux, Windows, Android).
- **End-to-end encrypted**: the server only ever stores ciphertext. Someone who steals the server database learns nothing about your servers or keys.
- **Self-hostable**: one `docker compose up` runs your own sync server. The app takes a custom server URL.
- Offline first: the app works fully without sync.

## Keys

```
master password ──Argon2id(salt, ops=3, mem=64 MiB)──► 64 byte stretched key
                                                        ├─ bytes  0..31  master key (never leaves the device)
                                                        └─ bytes 32..63  auth key  (sent to the server as the login secret)

vault key = 32 random bytes, created once per account
protected vault key = XChaCha20-Poly1305(master key, vault key)   ← stored on the server
```

- The server stores `bcrypt(auth key)`. It can check a login, but it can't derive the master key.
- Changing the master password only re-encrypts the protected vault key, not every item.
- The Argon2id salt and parameters are stored per user. The client gets them with a pre-login call.

## Items

Every item is serialized as JSON and sealed separately:

```
blob = base64( nonce(24) || XChaCha20-Poly1305(vault key, nonce, JSON.stringify(item)) )
```

The server stores this row:

| column     | meaning                                         |
|------------|-------------------------------------------------|
| id         | item UUID (same on every device)                |
| user_id    | owner                                           |
| revision   | per-user counter, increases on every write      |
| blob       | encrypted item                                  |
| deleted    | tombstone flag                                  |
| updated_at | server time                                     |

## Protocol

```
POST /api/auth/prelogin   {email}                       → {kdf, salt}
POST /api/auth/register   {email, authKey, salt, kdf, protectedVaultKey}
POST /api/auth/login      {email, authKey, device}      → {token, protectedVaultKey}
GET  /api/sync?since=N                                  → {items: [...], cursor}
POST /api/sync            {items: [{id, baseRevision, blob, deleted}]}
                                                        → {accepted: [{id, revision}], conflicts: [...]}
```

Sync loop:

1. **Pull** every item with `revision > cursor`, decrypt it and merge it into the local vault.
2. **Push** local items with `dirty = true`, each with the revision it was based on.
3. On a conflict (the server has a newer revision), decrypt the server copy and keep whichever has the newer `updatedAt` (last write wins). If the local copy wins, push it again.
4. Save the new cursor in `settings.sync.cursor`.

## What the app already has

- `SyncMeta` on every item (`src/shared/types.ts`): `id`, `createdAt`, `updatedAt`, `deletedAt`, `revision`, `dirty`.
- Soft deletes: deleting an item writes a tombstone, so the delete can reach other devices.
- Command history entries carry the same metadata.
- `settings.sync`: `enabled`, `serverUrl`, `cursor`, `lastSyncedAt`.
- `src/main/sync/index.ts`: the `SyncProvider` and `SyncEngine` interfaces.

## Server (phase 2)

Laravel + Sanctum + MySQL/PostgreSQL, Docker Compose with Caddy for HTTPS, rate limited auth endpoints, and an AGPL-3.0 license.
