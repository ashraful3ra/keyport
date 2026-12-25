// End-to-end encryption, byte for byte the same as the desktop app
// (app/src/main/sync/crypto.ts, docs/SYNC.md):
//
// master password --Argon2id--> 64 bytes: [0..32) master key, [32..64) auth key
// vault key = 32 random bytes, sealed with the master key and stored on the server
// every item = base64(nonce(24) || XChaCha20-Poly1305(vault key, JSON))

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:hashlib/hashlib.dart' as hl;
import 'package:unorm_dart/unorm_dart.dart' as unorm;

class Kdf {
  Kdf({required this.ops, required this.mem, required this.salt});
  final int ops;

  /// KiB
  final int mem;

  /// base64, 16 bytes
  final String salt;

  factory Kdf.fresh() =>
      Kdf(ops: 3, mem: 65536, salt: base64.encode(randomBytes(16)));

  factory Kdf.fromJson(Map<String, dynamic> j) {
    if (j['alg'] != 'argon2id')
      throw const FormatException('Unknown key settings.');
    return Kdf(
      ops: (j['ops'] as num).toInt(),
      mem: (j['mem'] as num).toInt(),
      salt: j['salt'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'alg': 'argon2id',
    'ops': ops,
    'mem': mem,
    'salt': salt,
  };
}

class DerivedKeys {
  DerivedKeys(this.masterKey, this.authKey);
  final Uint8List masterKey;
  final String authKey;
}

final _rng = Random.secure();

Uint8List randomBytes(int n) =>
    Uint8List.fromList(List.generate(n, (_) => _rng.nextInt(256)));

List<int> _argon((String, int, int, String) a) {
  final (password, ops, mem, salt) = a;
  final argon = hl.Argon2(
    version: hl.Argon2Version.v13,
    type: hl.Argon2Type.argon2id,
    hashLength: 64,
    iterations: ops,
    parallelism: 1,
    memorySizeKB: mem,
    salt: base64.decode(salt),
  );
  return argon.convert(utf8.encode(password)).bytes;
}

/// Argon2id takes a few seconds and 64 MiB, so it runs off the UI thread.
Future<DerivedKeys> deriveKeys(String password, Kdf kdf) async {
  if (kdf.ops < 1 || kdf.ops > 10 || kdf.mem < 16384 || kdf.mem > 1048576) {
    throw const FormatException(
      'The server sent key settings KeyPort does not accept.',
    );
  }
  final out = await compute(_argon, (
    unorm.nfc(password),
    kdf.ops,
    kdf.mem,
    kdf.salt,
  ));
  return DerivedKeys(
    Uint8List.fromList(out.sublist(0, 32)),
    base64.encode(out.sublist(32, 64)),
  );
}

final _aead = Xchacha20.poly1305Aead();

Future<String> seal(List<int> key, List<int> plain) async {
  final nonce = randomBytes(24);
  final box = await _aead.encrypt(
    plain,
    secretKey: SecretKey(key),
    nonce: nonce,
  );
  return base64.encode([...nonce, ...box.cipherText, ...box.mac.bytes]);
}

Future<Uint8List> open(List<int> key, String blob) async {
  final raw = base64.decode(blob);
  if (raw.length < 24 + 16)
    throw const FormatException('Encrypted data is too short.');
  final box = SecretBox(
    raw.sublist(24, raw.length - 16),
    nonce: raw.sublist(0, 24),
    mac: Mac(raw.sublist(raw.length - 16)),
  );
  return Uint8List.fromList(
    await _aead.decrypt(box, secretKey: SecretKey(key)),
  );
}

Future<String> sealText(List<int> key, String text) =>
    seal(key, utf8.encode(text));
Future<String> openText(List<int> key, String blob) async =>
    utf8.decode(await open(key, blob));
