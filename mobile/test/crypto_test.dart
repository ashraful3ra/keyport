// The phone must produce exactly what the desktop app produces, or the two
// can't share a sync account. Vectors come from the desktop's hash-wasm and
// @noble/ciphers.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:keyport/data/crypto.dart';
import 'package:keyport/data/sessions.dart';

void main() {
  test('Argon2id keys match the desktop app', () async {
    final k = await deriveKeys('correct horse ünïcode', Kdf(ops: 3, mem: 65536, salt: 'BwcHBwcHBwcHBwcHBwcHBw=='));
    expect(base64.encode(k.masterKey), 'CqJK4XOwdvYRddQx4yc5FIK1JX+dZwR69K/5MciCMs4=');
    expect(k.authKey, 'AKJRClmvmaIkzA7HTSKUQ2+GkHpIbbu10HXK1qUiUQo=');
  });

  test('opens a blob sealed by the desktop app, and round-trips its own', () async {
    final key = List.filled(32, 9);
    expect(await openText(key, 'AwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMD5RWg0gYxGFLTrPnABQbMF4AYRQ3MSfcCznDdS78B6RRRov8='), '{"hello":"KeyPort"}');
    final sealed = await sealText(key, 'phone');
    expect(await openText(key, sealed), 'phone');
    expect(() => openText(List.filled(32, 1), sealed), throwsA(anything));
  });

  test('parses os-release like the desktop app', () {
    expect(parseOs('NAME="Ubuntu"\nID=ubuntu\nID_LIKE=debian\n'), 'ubuntu:debian');
    expect(parseOs('ID="almalinux"\nID_LIKE="rhel centos fedora"\n'), 'almalinux:rhel');
    expect(parseOs('Darwin\n'), 'macos');
  });
}
