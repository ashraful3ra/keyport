import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/updater.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'widgets.dart';

/// Checks GitHub once, a few seconds after start, and offers a newer version.
Future<void> checkForUpdateQuietly(BuildContext context) async {
  try {
    final u = await Updater.check();
    if (u == null ||
        !context.mounted ||
        Vault.instance.settings.skippedVersion == u.version)
      return;
    await showUpdateDialog(context, u);
  } catch (e) {
    debugPrint('update check: $e');
  }
}

/// The "Check for updates" button in Settings.
Future<void> checkForUpdateNow(BuildContext context) async {
  try {
    final u = await Updater.check();
    if (!context.mounted) return;
    if (u == null) return toast(context, 'KeyPort is up to date');
    await showUpdateDialog(context, u);
  } catch (e) {
    if (context.mounted)
      toast(context, "Couldn't check for updates. Check your connection.");
  }
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo u) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      builder: (_) => _UpdateSheet(info: u),
    );

/// Release notes as plain text: drops markdown marks and the checksum block.
String _plainNotes(String md) {
  final out = <String>[];
  var inCode = false;
  for (final line in md.split('\n')) {
    if (line.trim().startsWith('```')) {
      inCode = !inCode;
      continue;
    }
    if (inCode || line.trim().toLowerCase().startsWith('## sha')) continue;
    out.add(
      line
          .replaceAll(RegExp(r'^#+\s*'), '')
          .replaceAll(RegExp(r'\*\*|__|`'), '')
          .replaceAll(RegExp(r'^\s*[-*]\s+'), '•  '),
    );
  }
  return out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.info});
  final UpdateInfo info;
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  StreamSubscription<OtaEvent>? _sub;
  double? _progress;
  String? _error;
  bool _installing = false;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _start() {
    setState(() {
      _progress = 0;
      _error = null;
    });
    _sub = Updater.install(widget.info).listen(
      (e) {
        if (!mounted) return;
        switch (e.status) {
          case OtaStatus.DOWNLOADING:
            setState(
              () => _progress = (double.tryParse(e.value ?? '') ?? 0) / 100,
            );
          case OtaStatus.INSTALLING:
          case OtaStatus.INSTALLATION_DONE:
            setState(() {
              _progress = 1;
              _installing = true;
            });
          case OtaStatus.CHECKSUM_ERROR:
            setState(() {
              _progress = null;
              _error = "The download didn't match its checksum, so it was not installed. Try again.";
            });
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
            setState(() {
              _progress = null;
              _error = 'Allow KeyPort to install apps (Android asks for this once), then try again.';
            });
          case OtaStatus.CANCELED:
            setState(() => _progress = null);
          default:
            setState(() {
              _progress = null;
              _error = 'Update failed: ${e.value ?? e.status.name}';
            });
        }
      },
      onError: (Object err) {
        if (mounted) {
          setState(() {
            _progress = null;
            _error = 'Update failed: $err';
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.info;
    final notes = _plainNotes(u.notes);
    final mb = (u.size / 1024 / 1024).toStringAsFixed(1);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(
                  Icons.system_update_rounded,
                  Brand.c400,
                  size: 50,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'KeyPort ${u.version} is available',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'You have ${u.current} · $mb MB',
                        style: const TextStyle(color: Tone.c400, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * .32,
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Tone.c900,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Tone.c700),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      notes,
                      style: const TextStyle(
                        color: Tone.c200,
                        height: 1.45,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: danger),
                      ),
                    ),
            ),
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _progress != null
                  ? Column(
                      key: const ValueKey('p'),
                      children: [
                        LinearProgressIndicator(
                          value: _installing ? null : _progress,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(6),
                          color: Brand.c400,
                          backgroundColor: Tone.c700,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _installing
                              ? 'Checksum verified. Follow Android\'s prompt to install.'
                              : 'Downloading… ${((_progress ?? 0) * 100).round()}%',
                          style: const TextStyle(
                            color: Tone.c300,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      key: const ValueKey('b'),
                      children: [
                        TextButton(
                          onPressed: () {
                            Vault.instance.updateSettings(
                              (s) => s.skippedVersion = u.version,
                            );
                            Navigator.pop(context);
                          },
                          child: const Text(
                            'Skip this version',
                            style: TextStyle(color: Tone.c400),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Release page',
                          onPressed: () => launchUrl(
                            Uri.parse(u.pageUrl),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(
                            Icons.open_in_new_rounded,
                            color: Tone.c300,
                          ),
                        ),
                        const SizedBox(width: 4),
                        FilledButton.icon(
                          onPressed: _start,
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Update'),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
