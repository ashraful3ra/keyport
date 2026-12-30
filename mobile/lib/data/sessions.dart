// SSH sessions: one SSHClient + shell per open terminal, with known-host
// checks shared with the desktop app (same fingerprint format), OS detection
// and automatic reconnect.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:xterm/xterm.dart';

import 'vault.dart';

enum SessionStatus { connecting, connected, error, closed }

class HostKeyPrompt {
  HostKeyPrompt({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
    this.previous,
  });
  final String host;
  final int port;
  final String keyType;
  final String fingerprint;
  final String? previous;
}

/// Questions a session may need to ask; the UI fills these in.
class Prompts {
  static Future<String?> Function(String title, String message)? password;
  static Future<bool> Function(HostKeyPrompt p)? hostKey;
}

class RetryInfo {
  RetryInfo(this.attempt, this.max, this.at, this.delay);
  final int attempt;
  final int max;
  final DateTime at;
  final Duration delay;
}

const _retryDelays = [2, 3, 5, 8, 13, 20];
final _retryable = RegExp(
  r'refused|timed out|timeout|unreachable|closed by the server|reset|broken pipe|network|connection',
  caseSensitive: false,
);

String humanError(Object e) {
  final m = e.toString();
  if (e is SSHAuthFailError ||
      m.contains('SSHAuthFail') ||
      m.contains('authentication')) {
    return 'Authentication failed. Check the username, password or key.';
  }
  if (e is SSHHostkeyError || m.contains('hostkey'))
    return 'Host key was rejected.';
  if (e is SocketException) {
    final os = e.osError?.message.toLowerCase() ?? '';
    if (os.contains('refused'))
      return 'Connection refused. Is SSH running on that port?';
    if (os.contains('no address') ||
        os.contains('host lookup') ||
        os.contains('name'))
      return 'Host not found. Check the address.';
    if (os.contains('unreachable')) return 'Host is unreachable.';
    if (os.contains('timed out') || e.message.contains('timed out'))
      return 'Connection timed out.';
    return 'Network error: ${e.osError?.message ?? e.message}';
  }
  if (e is TimeoutException) return 'Connection timed out.';
  if (m.contains('passphrase') || m.contains('encrypted'))
    return 'The key needs a passphrase (or it is wrong).';
  return m.replaceFirst(RegExp(r'^(Exception|SSH\w*Error): ?'), '');
}

/// "ID=ubuntu\nID_LIKE=debian" -> "ubuntu:debian", as the desktop app stores it.
String? parseOs(String text) {
  String? field(String k) => RegExp(
    '^$k=["\']?([^"\'\\n]*)',
    multiLine: true,
  ).firstMatch(text)?.group(1)?.trim().toLowerCase();
  final id = field('ID');
  if (id != null && id.isNotEmpty) {
    if (!RegExp(r'^[a-z0-9._-]{1,40}$').hasMatch(id)) return null;
    final like = field('ID_LIKE') ?? '';
    return like.isNotEmpty ? '$id:${like.split(RegExp(r'\s+')).first}' : id;
  }
  final u = text.trim().split('\n').first.toLowerCase();
  if (u == 'darwin') return 'macos';
  if (['freebsd', 'openbsd', 'linux'].contains(u)) return u;
  return null;
}

class Session extends ChangeNotifier {
  Session(this.hostId) : id = const Uuid().v4() {
    terminal = Terminal(maxLines: 10000);
    terminal.onOutput = (raw) {
      final data = inputFilter?.call(raw) ?? raw;
      if (status == SessionStatus.connected) {
        _shell?.write(utf8.encode(data));
      } else if ((status == SessionStatus.closed ||
              status == SessionStatus.error) &&
          data == '\r') {
        reconnect();
      }
    };
    terminal.onResize = (w, h, pw, ph) {
      _cols = w;
      _rows = h;
      _shell?.resizeTerminal(w, h, pw, ph);
    };
  }

  final String id;
  final String hostId;
  late final Terminal terminal;
  SessionStatus status = SessionStatus.connecting;
  String? message;
  RetryInfo? retry;
  bool gotData = false;

  /// Lets the on-screen Ctrl/Alt keys change what the keyboard types.
  String Function(String data)? inputFilter;

  SSHClient? _client;
  SSHSession? _shell;
  Timer? _retryTimer;
  bool _everConnected = false;
  bool _disposed = false;
  int _cols = 80, _rows = 24;
  String? _password;

  Vault get _vault => Vault.instance;
  Rec? get host => _vault.get(hostId);
  String get title => host != null ? Vault.label(host!) : 'Host';
  String get subtitle =>
      host != null ? '${host!['username']}@${host!['address']}' : '';

  void _set(SessionStatus s, [String? msg]) {
    status = s;
    message = msg;
    if (!_disposed) notifyListeners();
  }

  Future<void> connect() async {
    final h = host;
    if (h == null) return _set(SessionStatus.error, 'This host was deleted.');
    _set(SessionStatus.connecting);
    try {
      final address = h['address'] as String;
      final port = (h['port'] as num?)?.toInt() ?? 22;
      final username = h['username'] as String? ?? 'root';
      final auth = h['auth'] as String? ?? 'password';

      final identities = <SSHKeyPair>[];
      if (auth == 'key') {
        final key = _vault.get(h['keyId'] as String?);
        if (key == null) throw Exception('No SSH key selected for this host.');
        final pass = key['passphrase'] as String?;
        identities.addAll(
          SSHKeyPair.fromPem(
            key['privateKey'] as String,
            pass == null || pass.isEmpty ? null : pass,
          ),
        );
      }
      final saved = h['password'] as String?;
      if (saved != null && saved.isNotEmpty) _password ??= saved;

      Future<String?> askPassword() async {
        if (_password != null) return _password;
        final p = await Prompts.password?.call(
          'Password for $username@$address',
          auth == 'agent'
              ? 'Android has no SSH agent. Enter the password instead.'
              : '',
        );
        _password = p;
        return p;
      }

      final socket = await NoDelaySocket.connect(
        address,
        port,
        timeout: const Duration(seconds: 12),
      );
      final keepAlive = (h['keepAlive'] as num?)?.toInt() ?? 30;
      final client = SSHClient(
        socket,
        username: username,
        identities: identities,
        keepAliveInterval: keepAlive > 0 ? Duration(seconds: keepAlive) : null,
        onPasswordRequest: identities.isEmpty || _password != null
            ? askPassword
            : null,
        onUserInfoRequest: (req) async {
          final p = await askPassword();
          return [for (final _ in req.prompts) p ?? ''];
        },
        onVerifyHostKeyBlob: (type, fp, blob) =>
            _verifyHostKey(address, port, utf8.decode(fp), blob),
      );
      _client = client;
      await client.authenticated;
      if (_disposed) {
        client.close();
        return;
      }

      final shell = await client.shell(
        pty: SSHPtyConfig(type: 'xterm-256color', width: _cols, height: _rows),
      );
      _shell = shell;
      final out = const Utf8Decoder(allowMalformed: true);
      shell.stdout.cast<List<int>>().transform(out).listen((d) {
        gotData = true;
        terminal.write(d);
      });
      shell.stderr
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(terminal.write);
      shell.done.then((_) => _onEnd(null), onError: (Object e) => _onEnd(e));
      client.done.then((_) => _onEnd(null), onError: (Object e) => _onEnd(e));

      _everConnected = true;
      retry = null;
      _set(SessionStatus.connected);
      _vault.touch(hostId, {'lastConnectedAt': now()});
      _detectOs(client);
      final snippet = _vault.get(h['startupSnippetId'] as String?);
      if (snippet != null)
        write(
          '${(snippet['script'] as String).replaceAll(RegExp(r'\r?\n'), '\r')}\r',
        );
    } catch (e) {
      _client?.close();
      _client = null;
      final msg = humanError(e);
      if (msg.startsWith('Authentication failed')) _password = null;
      _set(SessionStatus.error, msg);
      if (_everConnected || _retryable.hasMatch(msg)) _scheduleRetry();
    }
  }

  void _onEnd(Object? err) {
    if (_disposed || status != SessionStatus.connected) return;
    _client = null;
    _shell = null;
    if (err != null) {
      _set(SessionStatus.error, humanError(err));
      _scheduleRetry();
    } else {
      _set(SessionStatus.closed, 'Session closed.');
      terminal.write(
        '\r\n\x1b[38;2;138;149;171m── Session closed. Press Enter to reconnect. ──\x1b[0m\r\n',
      );
    }
  }

  Future<bool> _verifyHostKey(
    String host,
    int port,
    String fp,
    Uint8List blob,
  ) async {
    var keyType = 'unknown';
    try {
      final len = ByteData.sublistView(blob, 0, 4).getUint32(0);
      keyType = ascii.decode(blob.sublist(4, 4 + len));
    } catch (_) {}
    final known = _vault
        .live('knownhost')
        .where((k) => k['host'] == host && k['port'] == port)
        .firstOrNull;
    if (known != null && known['fingerprint'] == fp) return true;
    final ok =
        await (Prompts.hostKey?.call(
              HostKeyPrompt(
                host: host,
                port: port,
                keyType: keyType,
                fingerprint: fp,
                previous: known?['fingerprint'] as String?,
              ),
            ) ??
            Future.value(false));
    if (ok) {
      _vault.upsert({
        ...?known,
        'type': 'knownhost',
        'host': host,
        'port': port,
        'keyType': keyType,
        'fingerprint': fp,
      });
    }
    return ok;
  }

  Future<void> _detectOs(SSHClient client) async {
    try {
      final out = await client
          .run('cat /etc/os-release 2>/dev/null || uname -s')
          .timeout(const Duration(seconds: 8));
      final os = parseOs(utf8.decode(out, allowMalformed: true));
      if (os != null && host?['os'] != os) _vault.touch(hostId, {'os': os});
    } catch (_) {}
  }

  void _scheduleRetry() {
    if (!_vault.settings.autoReconnect || _retryTimer != null) return;
    final attempt = (retry?.attempt ?? 0) + 1;
    if (attempt > _retryDelays.length) {
      retry = null;
      notifyListeners();
      return;
    }
    final delay = Duration(seconds: _retryDelays[attempt - 1]);
    retry = RetryInfo(
      attempt,
      _retryDelays.length,
      DateTime.now().add(delay),
      delay,
    );
    notifyListeners();
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (!_disposed) _restart();
    });
  }

  void stopRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
    retry = null;
    notifyListeners();
  }

  void _restart() {
    _client?.close();
    _client = null;
    _shell = null;
    if (gotData) terminal.write('\r\n\x1b[2m── reconnecting ──\x1b[0m\r\n');
    connect();
  }

  /// Reconnect asked for by the user: a fresh set of retries.
  void reconnect() {
    stopRetry();
    _restart();
  }

  void write(String data) {
    if (status == SessionStatus.connected) _shell?.write(utf8.encode(data));
  }

  void close() {
    _disposed = true;
    _retryTimer?.cancel();
    _shell?.close();
    _client?.close();
  }
}

class SessionManager extends ChangeNotifier {
  SessionManager._();
  static final SessionManager instance = SessionManager._();
  final List<Session> sessions = [];

  Session open(String hostId) {
    final s = Session(hostId);
    sessions.add(s);
    notifyListeners();
    s.connect();
    return s;
  }

  void close(Session s) {
    s.close();
    sessions.remove(s);
    notifyListeners();
  }
}

/// A plain TCP socket for dartssh2 with Nagle's algorithm turned off, so
/// each keystroke is sent at once instead of waiting for the previous packet
/// to be acknowledged (OpenSSH does the same for interactive sessions).
class NoDelaySocket implements SSHSocket {
  NoDelaySocket._(this._socket);
  final Socket _socket;

  static Future<NoDelaySocket> connect(
    String host,
    int port, {
    Duration? timeout,
  }) async {
    final s = await Socket.connect(host, port, timeout: timeout);
    s.setOption(SocketOption.tcpNoDelay, true);
    return NoDelaySocket._(s);
  }

  @override
  Stream<Uint8List> get stream => _socket;

  @override
  StreamSink<List<int>> get sink => _socket;

  @override
  Future<void> get done => _socket.done;

  @override
  Future<void> close() => _socket.close();

  @override
  void destroy() => _socket.destroy();

  @override
  Future<void> flush() => _socket.flush();
}
