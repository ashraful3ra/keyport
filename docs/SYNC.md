# Cloud sync

KeyPort syncs your vault between devices with **end-to-end encryption**. The sync server only stores ciphertext: someone who gets the server database learns your email address, how many items you have and when you synced, but nothing about your hosts, passwords, keys or commands.

The default server is `https://coderxbd.com`. Any server that implements the API below works: enter its address under **Settings → Cloud Sync → change**.

## What syncs

- Hosts, groups, SSH keys, snippets, port forwarding rules and known hosts
- Command history, only if you turn on **Sync command history** (off by default)
- Deletes (as tombstones), so removing a host on one device removes it everywhere

App settings (theme, font, …) stay per device.

## Keys

```
master password ──Argon2id(salt, ops=3, mem=64 MiB, 64 bytes)──►
        bytes  0..31  master key   (never leaves the device)
        bytes 32..63  auth key     (sent to the server as the login secret)

vault key            = 32 random bytes, made once per account
protected vault key  = base64(nonce(24) ‖ XChaCha20-Poly1305(master key, base64(vault key)))
```

- The server stores `bcrypt(auth key)`, the Argon2id parameters and the protected vault key. It can check a login, but it can't derive the master key or the vault key.
- The master password can't be reset. If it's forgotten, the synced copy can't be decrypted. Data on your devices is not affected.
- On a device, the vault key and the device token are kept in the local vault (encrypted by the system keyring), never in the renderer.
- Libraries: [hash-wasm](https://github.com/Daninet/hash-wasm) for Argon2id, [@noble/ciphers](https://github.com/paulmillr/noble-ciphers) for XChaCha20-Poly1305. Both are pure JS/WASM.

## Items

Every record is sealed separately:

```
blob = base64( nonce(24) ‖ XChaCha20-Poly1305(vault key, JSON.stringify({ v: 1, kind: "item" | "history", data })) )
```

`data` is the record without the local fields `dirty` and `revision`. The server stores:

| column     | meaning                                              |
|------------|------------------------------------------------------|
| item_id    | record UUID (same on every device)                   |
| revision   | per-account counter, increases on every write        |
| blob       | encrypted record                                     |
| deleted    | tombstone flag (the blob still holds `deletedAt`)    |
| size       | blob length, for quotas                              |

## API

All endpoints are under `/api/v1/sync` and speak JSON. Authenticated endpoints take `Authorization: Bearer <device token>`.

```
GET    /                      → {service: "keyport-sync", version: 1, registration}
POST   /prelogin              {email} → {kdf}         (unknown emails get stable fake parameters)
POST   /register              {email, auth_key, kdf, protected_vault_key, device} → {token, account, kdf, protected_vault_key}
POST   /login                 {email, auth_key, device} → {token, account, kdf, protected_vault_key}

GET    /account               → {account: {email, usage}, devices: [...]}
POST   /logout                signs out this device
DELETE /devices/{id}          signs out another device
POST   /account/delete        {auth_key} deletes the account and all items
GET    /items?since=N         → {items: [{id, revision, blob, deleted}], cursor, more, reset?}
POST   /items                 {items: [{id, base_revision, blob, deleted}]} → {accepted: [{id, revision}], conflicts: [...], cursor}
```

## Sync loop

1. **Pull** every item with `revision > cursor`, page by page, decrypt it and merge it.
2. **Push** local records marked `dirty`, each with the revision it was based on.
3. A push based on an old revision comes back as a **conflict** with the server copy. The copy with the newer `updatedAt` wins (last write wins). If the local copy wins it's pushed again on top of the server revision.
4. Save the new cursor.

A sync runs 4 seconds after a local change, every 5 minutes, at startup and from **Sync now**. If the server answers `reset` (the account was recreated), the device uploads everything again.

## Server

The reference server is a Laravel module (accounts, devices and items tables, rate limited auth endpoints, per-account quotas, an admin dashboard with users and usage). Limits by default: 25 MB and 20,000 items per account, 20 devices, 64 KB per item. Tombstones older than 180 days are purged weekly.
