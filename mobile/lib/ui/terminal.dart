import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:xterm/xterm.dart';

import '../data/sessions.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'widgets.dart';

const termTheme = TerminalTheme(
  cursor: Color(0xFF3EE3C8),
  selection: Color(0x553EE3C8),
  foreground: Color(0xFFD8DEE9),
  background: Color(0xFF0D1119),
  black: Color(0xFF1B2130),
  red: Color(0xFFF7768E),
  green: Color(0xFF5EE6A8),
  yellow: Color(0xFFF5C776),
  blue: Color(0xFF6AA8FF),
  magenta: Color(0xFFC29BFF),
  cyan: Color(0xFF3EE3C8),
  white: Color(0xFFC7CFDC),
  brightBlack: Color(0xFF4A5670),
  brightRed: Color(0xFFFF8FA3),
  brightGreen: Color(0xFF7FF2BD),
  brightYellow: Color(0xFFFFD98F),
  brightBlue: Color(0xFF8DBDFF),
  brightMagenta: Color(0xFFD5B8FF),
  brightCyan: Color(0xFF7EF0DC),
  brightWhite: Color(0xFFF1F4F9),
  searchHitBackground: Color(0x55F5C776),
  searchHitBackgroundCurrent: Color(0x993EE3C8),
  searchHitForeground: Color(0xFF0D1119),
);

class TerminalPage extends StatefulWidget {
  const TerminalPage({super.key, required this.session});
  final Session session;
  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  final _controller = TerminalController();
  final _focus = FocusNode();
  bool _ctrl = false;
  bool _alt = false;
  Timer? _tick;

  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.addListener(_onSession);
    s.inputFilter = _filter;
    _onSession();
  }

  @override
  void dispose() {
    s.removeListener(_onSession);
    s.inputFilter = null;
    _tick?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _onSession() {
    _tick?.cancel();
    if (s.retry != null)
      _tick = Timer.periodic(
        const Duration(milliseconds: 250),
        (_) => setState(() {}),
      );
    if (mounted) setState(() {});
  }

  /// Sticky Ctrl / Alt from the key bar apply to the next key typed.
  String _filter(String data) {
    var out = data;
    if (_ctrl && data.length == 1) {
      final c = data.toUpperCase().codeUnitAt(0);
      if (c >= 64 && c <= 95) out = String.fromCharCode(c - 64);
      if (data == ' ') out = '\x00';
      setState(() => _ctrl = false);
    }
    if (_alt) {
      out = '\x1b$out';
      setState(() => _alt = false);
    }
    return out;
  }

  void _key(TerminalKey k) {
    HapticFeedback.selectionClick();
    s.terminal.keyInput(k, ctrl: _ctrl, alt: _alt);
    if (_ctrl || _alt) setState(() => _ctrl = _alt = false);
  }

  void _text(String t) {
    HapticFeedback.selectionClick();
    s.terminal.onOutput?.call(t);
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text != null && d!.text!.isNotEmpty) s.terminal.paste(d.text!);
  }

  void _copy() {
    final sel = _controller.selection;
    if (sel == null)
      return toast(context, 'Long-press and drag to select text');
    Clipboard.setData(ClipboardData(text: s.terminal.buffer.getText(sel)));
    _controller.clearSelection();
    toast(context, 'Copied');
  }

  void _runText(String text) {
    s.write('${text.replaceAll(RegExp(r'\r?\n'), '\r')}\r');
    Navigator.pop(context);
  }

  void _insertText(String text) {
    s.terminal.paste(text);
    Navigator.pop(context);
  }

  Future<void> _showLibrary() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .92,
        builder: (_, scroll) => _Library(
          hostId: s.hostId,
          scroll: scroll,
          onRun: _runText,
          onInsert: _insertText,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final host = vault.get(s.hostId);
    final color = colorFor(s.hostId, host?['color'] as String?);
    return Scaffold(
      backgroundColor: termTheme.background,
      appBar: AppBar(
        backgroundColor: Tone.c900,
        titleSpacing: 0,
        title: Row(
          children: [
            Hero(
              tag: 'avatar-${s.hostId}',
              child: HostAvatar(
                color: color,
                os: host?['os'] as String?,
                size: 34,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: switch (s.status) {
                            SessionStatus.connected => const Color(0xFF34D399),
                            SessionStatus.connecting => const Color(0xFFF5C776),
                            SessionStatus.error => danger,
                            SessionStatus.closed => Tone.c500,
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          s.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    s.subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Tone.c400,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'History & snippets',
            icon: const Icon(Icons.history_rounded),
            onPressed: _showLibrary,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'copy':
                  _copy();
                case 'paste':
                  _paste();
                case 'bigger':
                  vault.updateSettings(
                    (st) => st.fontSize = (st.fontSize + 1).clamp(8, 24),
                  );
                case 'smaller':
                  vault.updateSettings(
                    (st) => st.fontSize = (st.fontSize - 1).clamp(8, 24),
                  );
                case 'reconnect':
                  s.reconnect();
                case 'close':
                  SessionManager.instance.close(s);
                  Navigator.pop(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'copy',
                child: ListTile(
                  leading: Icon(Icons.copy_rounded),
                  title: Text('Copy selection'),
                ),
              ),
              PopupMenuItem(
                value: 'paste',
                child: ListTile(
                  leading: Icon(Icons.paste_rounded),
                  title: Text('Paste'),
                ),
              ),
              PopupMenuItem(
                value: 'bigger',
                child: ListTile(
                  leading: Icon(Icons.text_increase_rounded),
                  title: Text('Larger text'),
                ),
              ),
              PopupMenuItem(
                value: 'smaller',
                child: ListTile(
                  leading: Icon(Icons.text_decrease_rounded),
                  title: Text('Smaller text'),
                ),
              ),
              PopupMenuItem(
                value: 'reconnect',
                child: ListTile(
                  leading: Icon(Icons.refresh_rounded),
                  title: Text('Reconnect'),
                ),
              ),
              PopupMenuItem(
                value: 'close',
                child: ListTile(
                  leading: Icon(Icons.close_rounded, color: danger),
                  title: Text('Disconnect', style: TextStyle(color: danger)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              // expand: the terminal must get the full width even when no overlay is shown
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: TerminalView(
                      s.terminal,
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: true,
                      theme: termTheme,
                      padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
                      textStyle: TerminalStyle(
                        fontSize: vault.settings.fontSize,
                        fontFamily: 'JetBrainsMono',
                      ),
                      keyboardType: TextInputType.visiblePassword,
                      deleteDetection: true,
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _overlay(color, host),
                  ),
                ],
              ),
            ),
            _KeyBar(
              ctrl: _ctrl,
              alt: _alt,
              onCtrl: () => setState(() => _ctrl = !_ctrl),
              onAlt: () => setState(() => _alt = !_alt),
              onKey: _key,
              onText: _text,
              onKeyboard: () {
                _focus.requestFocus();
                SystemChannels.textInput.invokeMethod('TextInput.show');
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _overlay(Color color, Rec? host) {
    if (s.status == SessionStatus.connecting && !s.gotData) {
      return Container(
        key: const ValueKey('connecting'),
        color: Tone.c900.withValues(alpha: .88),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulseRings(
              color: color,
              child: HostAvatar(
                color: color,
                os: host?['os'] as String?,
                size: 64,
              ),
            ),
            const SizedBox(height: 34),
            Text(
              'Connecting to ${s.title}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              s.subtitle,
              style: const TextStyle(color: Tone.c400, fontSize: 12.5),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 170,
              child: LinearProgressIndicator(
                borderRadius: BorderRadius.circular(4),
                color: Brand.c400,
                backgroundColor: Tone.c700,
              ),
            ),
          ],
        ),
      );
    }
    if (s.status == SessionStatus.error && (!s.gotData || s.retry != null)) {
      final r = s.retry;
      final left = r == null ? Duration.zero : r.at.difference(DateTime.now());
      final secs = (left.inMilliseconds / 1000).ceil().clamp(0, 99);
      return Container(
        key: const ValueKey('error'),
        color: Tone.c900.withValues(alpha: .9),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: FadeSlideIn(
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Tone.c800,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Tone.c600),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: danger.withValues(alpha: .15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: danger,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Could not connect to ${s.title}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.message ?? '',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Tone.c300, height: 1.4),
                ),
                if (r != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Tone.c850,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Tone.c600),
                    ),
                    child: Column(
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(
                                text: 'Trying again in ',
                                style: TextStyle(color: Tone.c200),
                              ),
                              TextSpan(
                                text: '${secs}s',
                                style: const TextStyle(
                                  color: Brand.c300,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(
                                text: '  (attempt ${r.attempt} of ${r.max})',
                                style: const TextStyle(color: Tone.c400),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: 170,
                          child: LinearProgressIndicator(
                            value:
                                1 -
                                (left.inMilliseconds / r.delay.inMilliseconds)
                                    .clamp(0.0, 1.0),
                            borderRadius: BorderRadius.circular(4),
                            color: Brand.c400,
                            backgroundColor: Tone.c700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (r != null)
                      TextButton(
                        onPressed: s.stopRetry,
                        child: const Text(
                          'Stop trying',
                          style: TextStyle(color: Tone.c300),
                        ),
                      )
                    else
                      TextButton(
                        onPressed: () {
                          SessionManager.instance.close(s);
                          Navigator.pop(context);
                        },
                        child: const Text(
                          'Close',
                          style: TextStyle(color: Tone.c300),
                        ),
                      ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: s.reconnect,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(r != null ? 'Retry now' : 'Retry'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink(key: ValueKey('none'));
  }
}

class _KeyBar extends StatelessWidget {
  const _KeyBar({
    required this.ctrl,
    required this.alt,
    required this.onCtrl,
    required this.onAlt,
    required this.onKey,
    required this.onText,
    required this.onKeyboard,
  });
  final bool ctrl, alt;
  final VoidCallback onCtrl, onAlt, onKeyboard;
  final void Function(TerminalKey) onKey;
  final void Function(String) onText;

  @override
  Widget build(BuildContext context) {
    Widget k(
      String label,
      VoidCallback onTap, {
      bool active = false,
      IconData? icon,
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Material(
        color: active ? Brand.c500.withValues(alpha: .25) : Tone.c750,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            constraints: const BoxConstraints(minWidth: 42),
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: active ? Brand.c400 : Tone.c600),
            ),
            child: icon != null
                ? Icon(icon, size: 18, color: active ? Brand.c300 : Tone.c100)
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: active ? Brand.c300 : Tone.c100,
                    ),
                  ),
          ),
        ),
      ),
    );
    return Container(
      color: Tone.c900,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            k('', onKeyboard, icon: Icons.keyboard_rounded),
            k('Esc', () => onKey(TerminalKey.escape)),
            k('Tab', () => onKey(TerminalKey.tab)),
            k('Ctrl', onCtrl, active: ctrl),
            k('Alt', onAlt, active: alt),
            k(
              '',
              () => onKey(TerminalKey.arrowLeft),
              icon: Icons.arrow_back_rounded,
            ),
            k(
              '',
              () => onKey(TerminalKey.arrowUp),
              icon: Icons.arrow_upward_rounded,
            ),
            k(
              '',
              () => onKey(TerminalKey.arrowDown),
              icon: Icons.arrow_downward_rounded,
            ),
            k(
              '',
              () => onKey(TerminalKey.arrowRight),
              icon: Icons.arrow_forward_rounded,
            ),
            for (final c in ['|', '/', '-', '~', '_', ':', '\$', '*', '&'])
              k(c, () => onText(c)),
            k('Home', () => onKey(TerminalKey.home)),
            k('End', () => onKey(TerminalKey.end)),
            k('PgUp', () => onKey(TerminalKey.pageUp)),
            k('PgDn', () => onKey(TerminalKey.pageDown)),
          ],
        ),
      ),
    );
  }
}

class _Library extends StatefulWidget {
  const _Library({
    required this.hostId,
    required this.scroll,
    required this.onRun,
    required this.onInsert,
  });
  final String hostId;
  final ScrollController scroll;
  final void Function(String) onRun;
  final void Function(String) onInsert;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  int _tab = 0;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final q = _q.toLowerCase();
    final history = vault
        .historyFor(widget.hostId)
        .where((h) => (h['command'] as String).toLowerCase().contains(q))
        .toList();
    final snippets = vault.snippets
        .where(
          (s) =>
              (s['label'] as String).toLowerCase().contains(q) ||
              (s['script'] as String).toLowerCase().contains(q),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                label: Text('History'),
                icon: Icon(Icons.history_rounded),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Snippets'),
                icon: Icon(Icons.code_rounded),
              ),
            ],
            selected: {_tab},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _tab = v.first),
            style: SegmentedButton.styleFrom(
              backgroundColor: Tone.c850,
              selectedBackgroundColor: Brand.c500.withValues(alpha: .18),
              selectedForegroundColor: Brand.c300,
              foregroundColor: Tone.c300,
              side: const BorderSide(color: Tone.c600),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: _tab == 0 ? 'Search history' : 'Search snippets',
              prefixIcon: const Icon(Icons.search_rounded, color: Tone.c400),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _tab == 0
                ? (history.isEmpty
                      ? _empty(
                          vault.settings.syncHistory
                              ? 'No commands yet for this host.'
                              : 'Command history comes from KeyPort on your computer. Turn on "Sync command history" there and in Settings here.',
                        )
                      : ListView.builder(
                          key: const ValueKey('h'),
                          controller: widget.scroll,
                          itemCount: history.length,
                          itemBuilder: (_, i) {
                            final cmd = history[i]['command'] as String;
                            return FadeSlideIn(
                              index: i,
                              offset: 10,
                              child: ListTile(
                                dense: true,
                                title: Text(
                                  cmd,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Tap to paste',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Tone.c500,
                                  ),
                                ),
                                onTap: () => widget.onInsert(cmd),
                                trailing: IconButton(
                                  icon: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Brand.c400,
                                  ),
                                  tooltip: 'Run',
                                  onPressed: () => widget.onRun(cmd),
                                ),
                              ),
                            );
                          },
                        ))
                : (snippets.isEmpty
                      ? _empty('No snippets yet. Add them in the Snippets tab.')
                      : ListView.builder(
                          key: const ValueKey('s'),
                          controller: widget.scroll,
                          itemCount: snippets.length,
                          itemBuilder: (_, i) {
                            final sn = snippets[i];
                            return FadeSlideIn(
                              index: i,
                              offset: 10,
                              child: ListTile(
                                leading: const Icon(
                                  Icons.code_rounded,
                                  color: Brand.c400,
                                ),
                                title: Text(
                                  sn['label'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  (sn['script'] as String).split('\n').first,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 12,
                                    color: Tone.c400,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.play_arrow_rounded,
                                  color: Brand.c400,
                                ),
                                onTap: () =>
                                    widget.onRun(sn['script'] as String),
                              ),
                            );
                          },
                        )),
          ),
        ),
      ],
    );
  }

  Widget _empty(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Tone.c400, height: 1.4),
      ),
    ),
  );
}
