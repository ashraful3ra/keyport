import 'package:flutter/material.dart';

import '../data/sessions.dart';
import '../theme.dart';
import 'widgets.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void installPrompts() {
  Prompts.password = (title, message) async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return null;
    final c = TextEditingController();
    return showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(message, style: const TextStyle(color: Tone.c300)),
              ),
            PasswordField(
              controller: c,
              label: 'Password',
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(d, v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel', style: TextStyle(color: Tone.c300)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  };

  Prompts.hostKey = (p) async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return false;
    final changed = p.previous != null;
    final ok = await showDialog<bool>(
      context: ctx,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        icon: Icon(
          changed ? Icons.gpp_bad_rounded : Icons.verified_user_rounded,
          color: changed ? danger : Brand.c400,
          size: 34,
        ),
        title: Text(
          changed ? 'Host key changed!' : 'New host',
          style: const TextStyle(fontSize: 18),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              changed
                  ? 'The key of ${p.host} is not the one saved before. This happens after a reinstall, or when someone is intercepting the connection.'
                  : 'This is the first connection to ${p.host}:${p.port}. Check the fingerprint before you trust it.',
              style: const TextStyle(color: Tone.c300, height: 1.4),
            ),
            const SizedBox(height: 14),
            Text(
              p.keyType,
              style: const TextStyle(color: Tone.c400, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Tone.c900,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Tone.c700),
              ),
              child: SelectableText(
                p.fingerprint,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Brand.c300,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel', style: TextStyle(color: Tone.c300)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              backgroundColor: changed ? const Color(0xFFE5526F) : null,
            ),
            onPressed: () => Navigator.pop(d, true),
            child: Text(changed ? 'Trust new key' : 'Trust and connect'),
          ),
        ],
      ),
    );
    return ok ?? false;
  };
}
