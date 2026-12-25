// End-to-end encrypted cloud sync: the same protocol as the desktop app
// (app/src/main/sync/index.ts, docs/SYNC.md). The server only ever sees
// ciphertext; the master password never leaves the phone.

import 'dart:async';
import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'crypto.dart';
import 'vault.dart';

class SyncError implements Exception {
  SyncError(this.message, {this.code = 'error', this.status = 0});
  final String message;
  final String code;
  final int status;
  @override
  String toString() => message;
}

enum SyncState { off, idle, syncing, error }

class SyncService extends ChangeNotifier {
  SyncService._();
  static final SyncService instance = SyncService._();

  final _vault = Vault.instance;
  SyncState state = SyncState.off;
  String? error;
  Future<void>? _running;
  bool _again = false;
  Timer? _changeTimer;
  Timer? _interval;
  String _ua = 'KeyPort-Android';

  bool get signedIn => _vault.syncSecrets != null;

  Future<void> init() async {
    try {
      _ua = 'KeyPort-Android/${(await PackageInfo.fromPlatform()).version}';
    } catch (_) {}
    _vault.onLocalChange = () {
      if (!signedIn) return;
      _changeTimer?.cancel();
      _changeTimer = Timer(const Duration(seconds: 4), quietSync);
    };
    if (signedIn) {
      state = SyncState.idle;
      _schedule();
      Timer(const Duration(seconds: 2), quietSync);
    }
  }

  void _set(SyncState s, [String? err]) {
    state = s;
    error = err;
    notifyListeners();
  }

  static String normalizeServer(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw SyncError(
        'Enter a valid server address, like https://coderxbd.com',
      );
    }
    final local = ['localhost', '127.0.0.1', '10.0.2.2'].contains(uri.host);
    if (uri.scheme != 'https' && !(local && uri.scheme == 'http'))
      throw SyncError('The sync server must use https://');
    final path = uri.path.replaceAll(RegExp(r'/+$'), '');
    return '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}$path';
  }

  Future<Map<String, dynamic>> _request(
    String server,
    String path, {
    String method = 'GET',
    Object? body,
    String? token,
  }) async {
    final uri = Uri.parse('$server/api/v1/sync$path');
    final headers = {
      'Accept': 'application/json',
      'User-Agent': _ua,
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 30)),
      );
    } catch (_) {
      throw SyncError(
        "Can't reach ${uri.host}. Check your connection.",
        code: 'network',
      );
    }
    dynamic data;
    try {
      data = jsonDecode(res.body);
    } catch (_) {}
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (res.statusCode == 429)
        throw SyncError(
          'Too many attempts. Wait a minute and try again.',
          code: 'rate_limited',
          status: 429,
        );
      if (data is! Map) {
        if (res.statusCode >= 500) {
          throw SyncError(
            'The sync server had an error (HTTP ${res.statusCode}). Try again later.',
            status: res.statusCode,
          );
        }
        throw SyncError(
          'That address is not a KeyPort sync server.',
          code: 'not_sync_server',
          status: res.statusCode,
        );
      }
      String? fieldError;
      final errors = data['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty)
          fieldError = first.first.toString();
      }
      throw SyncError(
        fieldError ??
            data['message']?.toString() ??
            'The server answered ${res.statusCode}.',
        code: data['code']?.toString() ?? 'error',
        status: res.statusCode,
      );
    }
    if (data is! Map<String, dynamic>)
      throw SyncError(
        'That address is not a KeyPort sync server.',
        code: 'not_sync_server',
      );
    return data;
  }

  Future<Map<String, String>> _device() async {
    var name = 'Android phone';
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      name = '${a.manufacturer} ${a.model}'.trim();
    } catch (_) {}
    return {
      'name': name.length > 100 ? name.substring(0, 100) : name,
      'platform': 'android',
    };
  }

  static Rec _strip(Rec r) => Map.of(r)
    ..remove('dirty')
    ..remove('revision');

  static bool _same(Rec a, Rec b) {
    String norm(Rec r) {
      final e = _strip(r).entries.toList()
        ..sort((x, y) => x.key.compareTo(y.key));
      return jsonEncode([
        for (final x in e) [x.key, x.value],
      ]);
    }

    return norm(a) == norm(b);
  }

  Future<Map<String, dynamic>?> _decrypt(SyncSecrets s, Map item) async {
    try {
      final p = jsonDecode(
        await openText(base64.decode(s.vaultKey), item['blob'] as String),
      ) as Map<String, dynamic>;
      if (p['v'] != 1 ||
          (p['kind'] != 'item' && p['kind'] != 'history') ||
          (p['data'] as Map?)?['id'] != item['id'])
        return null;
      return p;
    } catch (_) {
      debugPrint('sync: could not decrypt ${item['id']}');
      return null;
    }
  }

  Future<bool> _merge(SyncSecrets s, Map item) async {
    final p = await _decrypt(s, item);
    if (p == null) return false;
    final kind = p['kind'] as String;
    if (kind == 'history' && !_vault.settings.syncHistory) return false;
    final data = Map<String, dynamic>.from(p['data'] as Map);
    final local = _vault.find(kind, item['id'] as String);
    final revision = (item['revision'] as num).toInt();
    if (local == null ||
        local['dirty'] != true ||
        (data['updatedAt'] as num) > (local['updatedAt'] as num) ||
        _same(local, data)) {
      _vault.applyRemote(kind, data, revision);
      return true;
    }
    _vault.setBaseRevision(kind, item['id'] as String, revision);
    return false;
  }

  Future<void> _runOnce() async {
    final s = _vault.syncSecrets;
    if (s == null) return;
    var cursor = _vault.settings.cursor;
    var changed = false;

    for (;;) {
      final page = await _request(
        s.serverUrl,
        '/items?since=$cursor',
        token: s.token,
      );
      if (page['reset'] == true) {
        cursor = 0;
        _vault.resetSyncState();
        continue;
      }
      for (final item in page['items'] as List) {
        changed = await _merge(s, item as Map) || changed;
      }
      cursor = (page['cursor'] as num).toInt();
      if (page['more'] != true) break;
    }

    final key = base64.decode(s.vaultKey);
    for (var round = 0; round < 4; round++) {
      final dirty = _vault.dirtyRecords(_vault.settings.syncHistory);
      if (dirty.isEmpty) break;
      for (var i = 0; i < dirty.length; i += 200) {
        final batch = dirty.sublist(i, (i + 200).clamp(0, dirty.length));
        final body = [
          for (final (kind, r) in batch)
            {
              'id': r['id'],
              'base_revision': r['revision'] ?? 0,
              'blob': await sealText(
                key,
                jsonEncode({'v': 1, 'kind': kind, 'data': _strip(r)}),
              ),
              'deleted': r['deletedAt'] != null,
            },
        ];
        final res = await _request(
          s.serverUrl,
          '/items',
          method: 'POST',
          token: s.token,
          body: {'items': body},
        );
        final byId = {for (final b in batch) b.$2['id']: b};
        for (final a in res['accepted'] as List) {
          final b = byId[a['id']];
          if (b != null)
            _vault.markPushed(
              b.$1,
              a['id'] as String,
              (a['revision'] as num).toInt(),
              b.$2['updatedAt'] as num,
            );
        }
        for (final c in res['conflicts'] as List) {
          changed = await _merge(s, c as Map) || changed;
        }
      }
    }

    _vault.updateSettings((st) {
      st.cursor = cursor;
      st.lastSyncedAt = now();
    });
    if (changed) _vault.notifyRemote();
  }

  Future<void> syncNow() {
    if (!signedIn) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    _set(SyncState.syncing);
    final f = () async {
      try {
        do {
          _again = false;
          await _runOnce();
        } while (_again);
        _set(SyncState.idle);
      } on SyncError catch (e) {
        if (e.status == 401) {
          await _signOutLocally();
          error = 'You were signed out of sync. Sign in again.';
          notifyListeners();
        } else {
          _set(SyncState.error, e.message);
        }
        rethrow;
      } catch (e) {
        _set(SyncState.error, e.toString());
        rethrow;
      } finally {
        _running = null;
      }
    }();
    _running = f;
    return f;
  }

  void quietSync() =>
      syncNow().catchError((Object e) => debugPrint('sync: $e'));

  Future<void> _signIn(SyncSecrets s) async {
    _vault.resetSyncState();
    _vault.setSyncSecrets(s);
    _vault.updateSettings((st) {
      st.serverUrl = s.serverUrl;
      st.cursor = 0;
      st.lastSyncedAt = null;
    });
    _schedule();
    await syncNow();
  }

  Future<void> register(String server, String email, String password) async {
    final serverUrl = normalizeServer(server);
    final info = await _request(serverUrl, '');
    if (info['service'] != 'keyport-sync')
      throw SyncError('That address is not a KeyPort sync server.');
    if (info['registration'] != true)
      throw SyncError('This server is not accepting new accounts.');
    final mail = email.trim().toLowerCase();
    final kdf = Kdf.fresh();
    final keys = await deriveKeys(password, kdf);
    final vaultKey = randomBytes(32);
    final res = await _request(
      serverUrl,
      '/register',
      method: 'POST',
      body: {
        'email': mail,
        'auth_key': keys.authKey,
        'kdf': kdf.toJson(),
        'protected_vault_key': await sealText(
          keys.masterKey,
          base64.encode(vaultKey),
        ),
        'device': await _device(),
      },
    );
    await _signIn(
      SyncSecrets(
        serverUrl: serverUrl,
        email: mail,
        token: res['token'] as String,
        vaultKey: base64.encode(vaultKey),
      ),
    );
  }

  Future<void> login(String server, String email, String password) async {
    final serverUrl = normalizeServer(server);
    final mail = email.trim().toLowerCase();
    final pre = await _request(
      serverUrl,
      '/prelogin',
      method: 'POST',
      body: {'email': mail},
    );
    final keys = await deriveKeys(
      password,
      Kdf.fromJson(Map<String, dynamic>.from(pre['kdf'] as Map)),
    );
    final res = await _request(
      serverUrl,
      '/login',
      method: 'POST',
      body: {
        'email': mail,
        'auth_key': keys.authKey,
        'device': await _device(),
      },
    );
    String vaultKey;
    try {
      vaultKey = await openText(
        keys.masterKey,
        res['protected_vault_key'] as String,
      );
    } catch (_) {
      throw SyncError(
        'Could not unlock the synced vault with this master password.',
      );
    }
    await _signIn(
      SyncSecrets(
        serverUrl: serverUrl,
        email: mail,
        token: res['token'] as String,
        vaultKey: vaultKey,
      ),
    );
  }

  Future<void> _signOutLocally() async {
    _vault.setSyncSecrets(null);
    _vault.updateSettings((st) {
      st.cursor = 0;
      st.lastSyncedAt = null;
    });
    _vault.resetSyncState();
    _schedule();
    _set(SyncState.off);
  }

  Future<void> logout() async {
    final s = _vault.syncSecrets;
    if (s != null) {
      try {
        await _request(s.serverUrl, '/logout', method: 'POST', token: s.token);
      } catch (_) {}
    }
    await _signOutLocally();
  }

  Future<Map<String, dynamic>?> account() async {
    final s = _vault.syncSecrets;
    if (s == null) return null;
    return _request(s.serverUrl, '/account', token: s.token);
  }

  Future<void> revokeDevice(int id) async {
    final s = _vault.syncSecrets;
    if (s == null) return;
    await _request(
      s.serverUrl,
      '/devices/$id',
      method: 'DELETE',
      token: s.token,
    );
  }

  void _schedule() {
    _interval?.cancel();
    _interval = null;
    if (!signedIn) return;
    _interval = Timer.periodic(const Duration(minutes: 5), (_) => quietSync());
  }
}
