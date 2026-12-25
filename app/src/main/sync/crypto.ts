// End-to-end encryption for cloud sync. See docs/SYNC.md.
//
// master password --Argon2id--> 64 bytes: [0..32) master key (stays here), [32..64) auth key (login secret)
// vault key = 32 random bytes, sealed with the master key and stored on the server
// every item = base64(nonce(24) || XChaCha20-Poly1305(vault key, JSON))

import { argon2id } from 'hash-wasm'
import { xchacha20poly1305 } from '@noble/ciphers/chacha.js'
import { randomBytes } from 'node:crypto'

export interface Kdf {
  alg: 'argon2id'
  ops: number
  /** KiB */
  mem: number
  /** base64, 16 bytes */
  salt: string
}

export function newKdf(): Kdf {
  return { alg: 'argon2id', ops: 3, mem: 65536, salt: randomBytes(16).toString('base64') }
}

export async function deriveKeys(password: string, kdf: Kdf): Promise<{ masterKey: Uint8Array; authKey: string }> {
  if (kdf.alg !== 'argon2id' || kdf.ops < 1 || kdf.ops > 10 || kdf.mem < 16384 || kdf.mem > 1048576) {
    throw new Error('The server sent key settings KeyPort does not accept.')
  }
  const out = await argon2id({
    password: password.normalize('NFC'),
    salt: Buffer.from(kdf.salt, 'base64'),
    parallelism: 1,
    iterations: kdf.ops,
    memorySize: kdf.mem,
    hashLength: 64,
    outputType: 'binary'
  })
  return { masterKey: out.slice(0, 32), authKey: Buffer.from(out.slice(32, 64)).toString('base64') }
}

export function newVaultKey(): Uint8Array {
  return new Uint8Array(randomBytes(32))
}

export function seal(key: Uint8Array, plain: Uint8Array): string {
  const nonce = new Uint8Array(randomBytes(24))
  const ct = xchacha20poly1305(key, nonce).encrypt(plain)
  return Buffer.concat([nonce, ct]).toString('base64')
}

export function open(key: Uint8Array, blob: string): Uint8Array {
  const raw = new Uint8Array(Buffer.from(blob, 'base64'))
  if (raw.length < 24 + 16) throw new Error('Encrypted data is too short.')
  return xchacha20poly1305(key, raw.subarray(0, 24)).decrypt(raw.subarray(24))
}

export const sealText = (key: Uint8Array, text: string): string => seal(key, new TextEncoder().encode(text))
export const openText = (key: Uint8Array, blob: string): string => new TextDecoder().decode(open(key, blob))
