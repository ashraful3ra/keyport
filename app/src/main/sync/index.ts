// Cloud sync footprint. Not active yet: the main app comes first.
//
// Plan (full design in docs/SYNC.md):
//  1. The master password is stretched with Argon2id (libsodium) into a 64 byte key:
//     the first half encrypts the vault key, the second half is sent to the server
//     as the login secret. The server never sees the master password or a plaintext item.
//  2. Every VaultItem is serialized to JSON and sealed with XChaCha20-Poly1305
//     using the random 32 byte vault key.
//  3. Pull: GET  /api/sync?since=<cursor>  returns items with revision > cursor.
//     Push: POST /api/sync  sends dirty items with their base revision.
//     A conflict keeps the item with the newer updatedAt (last write wins).
//  4. Tombstones (deletedAt) are synced so deletes reach every device.
//
// The vault already records id, updatedAt, deletedAt, revision and dirty
// for every item, and Settings.sync holds serverUrl, cursor and lastSyncedAt.

import type { VaultItem } from '@shared/types'

export interface EncryptedItem {
  id: string
  /** Server-assigned, increases on every accepted write. */
  revision: number
  /** base64(nonce || ciphertext) of JSON.stringify(VaultItem) */
  blob: string
  deleted: boolean
}

export interface PushResult {
  accepted: { id: string; revision: number }[]
  conflicts: EncryptedItem[]
}

export interface SyncProvider {
  login(serverUrl: string, email: string, masterPassword: string): Promise<void>
  logout(): Promise<void>
  pull(since: number): Promise<{ items: EncryptedItem[]; cursor: number }>
  push(items: EncryptedItem[]): Promise<PushResult>
}

export interface SyncEngine {
  /** Pull remote changes, merge, then push local dirty items. */
  syncNow(): Promise<void>
  encrypt(item: VaultItem): Promise<string>
  decrypt(blob: string): Promise<VaultItem>
}

export const SYNC_AVAILABLE = false
