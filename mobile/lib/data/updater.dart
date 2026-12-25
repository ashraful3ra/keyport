// Update checks against GitHub releases. Android builds are published as
// KeyPort-<version>-android.apk in releases that are not marked "latest"
// (the desktop app follows /releases/latest), so this walks the release list.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _api =
    'https://api.github.com/repos/ashraful3ra/keyport/releases?per_page=20';
final _apk = RegExp(r'^KeyPort-(\d+\.\d+\.\d+)-android\.apk$');

class UpdateInfo {
  UpdateInfo({
    required this.version,
    required this.current,
    required this.url,
    required this.notes,
    required this.pageUrl,
    this.sha256,
    required this.size,
  });
  final String version;
  final String current;
  final String url;
  final String notes;
  final String pageUrl;
  final String? sha256;
  final int size;
}

int _cmp(String a, String b) {
  final x = a.split('.').map(int.parse).toList(),
      y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

class Updater {
  /// The newest Android release, if it is newer than this app.
  static Future<UpdateInfo?> check() async {
    final current = (await PackageInfo.fromPlatform()).version;
    final res = await http
        .get(
          Uri.parse(_api),
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'KeyPort-Android/$current',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200)
      throw Exception('GitHub answered ${res.statusCode}');
    UpdateInfo? best;
    for (final rel in jsonDecode(res.body) as List) {
      if (rel['draft'] == true || rel['prerelease'] == true) continue;
      for (final a in rel['assets'] as List) {
        final m = _apk.firstMatch(a['name'] as String);
        if (m == null) continue;
        final v = m.group(1)!;
        if (best != null && _cmp(v, best.version) <= 0) continue;
        final digest = a['digest'] as String?;
        best = UpdateInfo(
          version: v,
          current: current,
          url: a['browser_download_url'] as String,
          notes: (rel['body'] as String?) ?? '',
          pageUrl: rel['html_url'] as String,
          sha256: digest != null && digest.startsWith('sha256:')
              ? digest.substring(7)
              : null,
          size: (a['size'] as num).toInt(),
        );
      }
    }
    if (best == null || _cmp(best.version, current) <= 0) return null;
    return best;
  }

  /// Downloads the APK, checks its SHA-256 and opens Android's installer.
  static Stream<OtaEvent> install(UpdateInfo u) {
    debugPrint('update: downloading ${u.url}');
    return OtaUpdate().execute(
      u.url,
      destinationFilename: 'KeyPort-${u.version}.apk',
      sha256checksum: u.sha256,
    );
  }
}
