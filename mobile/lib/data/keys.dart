import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';

class KeyInfo {
  KeyInfo(this.privateKey, this.publicKey, this.keyType);
  final String privateKey;
  final String publicKey;
  final String keyType;
}

Uint8List _sshString(List<int> b) {
  final len = ByteData(4)..setUint32(0, b.length);
  return Uint8List.fromList([...len.buffer.asUint8List(), ...b]);
}

/// A new Ed25519 key in OpenSSH format, like `ssh-keygen -t ed25519`.
Future<KeyInfo> generateEd25519(String comment) async {
  final pair = await Ed25519().newKeyPair();
  final seed = await pair.extractPrivateKeyBytes();
  final pub = (await pair.extractPublicKey()).bytes;
  final key = OpenSSHEd25519KeyPair(
    Uint8List.fromList(pub),
    Uint8List.fromList([...seed, ...pub]),
    comment,
  );
  final blob = [..._sshString(ascii.encode('ssh-ed25519')), ..._sshString(pub)];
  final publicLine =
      'ssh-ed25519 ${base64.encode(blob)}${comment.isEmpty ? '' : ' $comment'}';
  return KeyInfo(key.toPem(), publicLine, 'ED25519');
}

/// Checks a pasted private key and works out its public key and type.
KeyInfo inspectKey(String privateKey, String? passphrase) {
  List<SSHKeyPair> pairs;
  try {
    pairs = SSHKeyPair.fromPem(
      privateKey.trim(),
      passphrase == null || passphrase.isEmpty ? null : passphrase,
    );
  } catch (e) {
    final m = e.toString().toLowerCase();
    if (m.contains('passphrase') || m.contains('encrypt')) {
      throw FormatException(
        passphrase?.isNotEmpty == true
            ? 'Wrong passphrase for this key.'
            : 'This key is encrypted: enter its passphrase.',
      );
    }
    throw const FormatException('Not a valid private key.');
  }
  if (pairs.isEmpty) throw const FormatException('Not a valid private key.');
  final k = pairs.first;
  final pubBlob = k.toPublicKey().encode();
  final type = k.type;
  final pretty = type
      .replaceFirst(RegExp(r'^ssh-'), '')
      .replaceFirst(RegExp(r'^ecdsa-sha2-nistp'), 'ECDSA ')
      .toUpperCase();
  return KeyInfo(privateKey.trim(), '$type ${base64.encode(pubBlob)}', pretty);
}
