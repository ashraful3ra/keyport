// The local vault. Records are kept as plain JSON maps in the desktop app's
// format, so fields this app doesn't know (port forwards, settings added by a
// newer desktop version) survive a round trip through sync untouched.
//
// The file is sealed with XChaCha20-Poly1305 under a random key that lives in
// the Android Keystore (flutter_secure_storage).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'crypto.dart';

typedef Rec = Map<String, dynamic>;

class SyncSecrets {
  SyncSecrets({
    required this.serverUrl,
    required this.email,
    required this.token,
    required this.vaultKey,
  });
  final String serverUrl;
  final String email;
  final String token;

  /// base64
  final String vaultKey;

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl,
    'email': email,
    'token': token,
    'vaultKey': vaultKey,
  };
  static SyncSecrets? fromJson(dynamic j) => j is Map
      ? SyncSecrets(
          serverUrl: j['serverUrl'],
          email: j['email'],
          token: j['token'],
          vaultKey: j['vaultKey'],
        )
      : null;
}

class AppSettings {
  double fontSize = 13;
  bool syncHistory = false;
  bool autoReconnect = true;
  bool keepScreenOn = true;
  String serverUrl = defaultSyncServer;
  int cursor = 0;
  int? lastSyncedAt;
  String? skippedVersion;

  Map<String, dynamic> toJson() => {
    'fontSize': fontSize,
    'syncHistory': syncHistory,
    'autoReconnect': autoReconnect,
    'keepScreenOn': keepScreenOn,
    'serverUrl': serverUrl,
    'cursor': cursor,
    'lastSyncedAt': lastSyncedAt,
    'skippedVersion': skippedVersion,
  };

  void load(dynamic j) {
    if (j is! Map) return;
    fontSize = (j['fontSize'] as num?)?.toDouble() ?? fontSize;
    syncHistory = j['syncHistory'] as bool? ?? syncHistory;
    autoReconnect = j['autoReconnect'] as bool? ?? autoReconnect;
    keepScreenOn = j['keepScreenOn'] as bool? ?? keepScreenOn;
    serverUrl = j['serverUrl'] as String? ?? serverUrl;
    cursor = (j['cursor'] as num?)?.toInt() ?? 0;
    lastSyncedAt = (j['lastSyncedAt'] as num?)?.toInt();
    skippedVersion = j['skippedVersion'] as String?;
  }
}

const defaultSyncServer = 'https://coderxbd.com';

int now() => DateTime.now().millisecondsSinceEpoch;

class Vault extends ChangeNotifier {
  Vault._();
  static final Vault instance = Vault._();

  static const _keyName = 'keyport.vault.key';
  final _storage = const FlutterSecureStorage();
  late File _file;
  late List<int> _key;

  final Map<String, Rec> items = {};
  final List<Rec> history = [];
  final settings = AppSettings();
  SyncSecrets? syncSecrets;

  /// Called after any local change, so sync can push it.
  VoidCallback? onLocalChange;
  Timer? _saveTimer;

  Future<void> load() async {
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}/vault.kpv');
    var keyB64 = await _storage.read(key: _keyName);
    if (keyB64 == null) {
      keyB64 = base64.encode(randomBytes(32));
      await _storage.write(key: _keyName, value: keyB64);
    }
    _key = base64.decode(keyB64);
    if (!await _file.exists()) return;
    try {
      final data = jsonDecode(
        await openText(_key, await _file.readAsString()),
      ) as Map<String, dynamic>;
      for (final e in (data['items'] as Map? ?? {}).entries) {
        items[e.key as String] = Map<String, dynamic>.from(e.value as Map);
      }
      for (final h in (data['history'] as List? ?? [])) {
        history.add(Map<String, dynamic>.from(h as Map));
      }
      settings.load(data['settings']);
      syncSecrets = SyncSecrets.fromJson(data['sync']);
    } catch (e) {
      // Keep the unreadable file instead of overwriting it.
      await _file.rename('${_file.path}.broken-${now()}');
      debugPrint('vault: could not read, started empty: $e');
    }
  }

  Future<void> _save() async {
    final data = {
      'version': 1,
      'items': items,
      'history': history,
      'settings': settings.toJson(),
      'sync': syncSecrets?.toJson(),
    };
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      await sealText(_key, jsonEncode(data)),
      flush: true,
    );
    await tmp.rename(_file.path);
  }

  void scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), _save);
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    await _save();
  }

  void _changed() {
    scheduleSave();
    notifyListeners();
    onLocalChange?.call();
  }

  // ---------- reading ----------

  Iterable<Rec> live(String type) =>
      items.values.where((i) => i['type'] == type && i['deletedAt'] == null);
  List<Rec> get hosts => live('host').toList()
    ..sort((a, b) => label(a).toLowerCase().compareTo(label(b).toLowerCase()));
  List<Rec> get groups => live('group').toList()
    ..sort(
      (a, b) => (a['name'] as String).toLowerCase().compareTo(
        (b['name'] as String).toLowerCase(),
      ),
    );
  List<Rec> get keys => live('key').toList()
    ..sort((a, b) => (a['label'] as String).compareTo(b['label'] as String));
  List<Rec> get snippets => live('snippet').toList()
    ..sort(
      (a, b) => (a['label'] as String).toLowerCase().compareTo(
        (b['label'] as String).toLowerCase(),
      ),
    );

  Rec? get(String? id) {
    if (id == null) return null;
    final i = items[id];
    return i != null && i['deletedAt'] == null ? i : null;
  }

  static String label(Rec host) {
    final l = (host['label'] as String?) ?? '';
    return l.isNotEmpty ? l : (host['address'] as String? ?? '');
  }

  List<Rec> historyFor(String hostId, {int limit = 200}) {
    final list =
        history
            .where((h) => h['deletedAt'] == null && h['hostId'] == hostId)
            .toList()
          ..sort(
            (a, b) => (b['updatedAt'] as num).compareTo(a['updatedAt'] as num),
          );
    return list.take(limit).toList();
  }

  // ---------- writing (same rules as the desktop vault) ----------

  Rec upsert(Rec input) {
    final t = now();
    final id = input['id'] as String?;
    final existing = id != null ? items[id] : null;
    final item = <String, dynamic>{
      ...?existing,
      ...input,
      'id': existing?['id'] ?? id ?? const Uuid().v4(),
      'createdAt': existing?['createdAt'] ?? t,
      'updatedAt': t,
      'deletedAt': null,
      'revision': existing?['revision'] ?? 0,
      'dirty': true,
    };
    items[item['id'] as String] = item;
    _changed();
    return item;
  }

  void remove(String id) {
    final item = items[id];
    if (item == null) return;
    final t = now();
    items[id] = {...item, 'deletedAt': t, 'updatedAt': t, 'dirty': true};
    // Unlink references so nothing points at a deleted item.
    for (final other in items.values) {
      if (other['deletedAt'] != null) continue;
      var changed = false;
      for (final f in ['groupId', 'keyId', 'startupSnippetId']) {
        if (other[f] == id) {
          other[f] = null;
          changed = true;
        }
      }
      if (other['type'] == 'forward' && other['hostId'] == id) {
        other['deletedAt'] = t;
        changed = true;
      }
      if (changed) {
        other['updatedAt'] = t;
        other['dirty'] = true;
      }
    }
    _changed();
  }

  /// Quiet update that still syncs (last connected time, detected OS).
  void touch(String id, Rec patch) {
    final item = get(id);
    if (item == null) return;
    item.addAll(patch);
    item['updatedAt'] = now();
    item['dirty'] = true;
    _changed();
  }

  void removeHistory(String id) {
    final h = history.where((h) => h['id'] == id).firstOrNull;
    if (h == null) return;
    final t = now();
    h.addAll({'deletedAt': t, 'updatedAt': t, 'dirty': true});
    _changed();
  }

  void updateSettings(void Function(AppSettings s) change) {
    change(settings);
    scheduleSave();
    notifyListeners();
  }

  // ---------- sync support ----------

  List<(String, Rec)> dirtyRecords(bool includeHistory) => [
    for (final r in items.values)
      if (r['dirty'] == true) ('item', r),
    if (includeHistory)
      for (final r in history)
        if (r['dirty'] == true) ('history', r),
  ];

  Rec? find(String kind, String id) => kind == 'item'
      ? items[id]
      : history.where((h) => h['id'] == id).firstOrNull;

  void applyRemote(String kind, Rec record, int revision) {
    final clean = {...record, 'revision': revision, 'dirty': false};
    if (kind == 'item') {
      items[clean['id'] as String] = clean;
    } else {
      final i = history.indexWhere((h) => h['id'] == clean['id']);
      if (i >= 0) {
        history[i] = clean;
      } else {
        history.add(clean);
      }
    }
    scheduleSave();
  }

  void markPushed(String kind, String id, int revision, num pushedUpdatedAt) {
    final r = find(kind, id);
    if (r == null) return;
    r['revision'] = revision;
    if (r['updatedAt'] == pushedUpdatedAt) r['dirty'] = false;
    scheduleSave();
  }

  void setBaseRevision(String kind, String id, int revision) {
    find(kind, id)?['revision'] = revision;
    scheduleSave();
  }

  void resetSyncState() {
    for (final r in [...items.values, ...history]) {
      r['revision'] = 0;
      r['dirty'] = true;
    }
    scheduleSave();
  }

  void setSyncSecrets(SyncSecrets? s) {
    syncSecrets = s;
    scheduleSave();
    notifyListeners();
  }

  void notifyRemote() => notifyListeners();
}
