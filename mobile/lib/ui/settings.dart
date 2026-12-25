import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/sync.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'hosts.dart' show timeAgo;
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final st = vault.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        const FadeSlideIn(child: _SyncCard()),
        const SectionTitle('Terminal'),
        FadeSlideIn(
          index: 1,
          child: Card2(
            padding: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                title: const Text('Text size'),
                subtitle: Text('${st.fontSize.round()} px', style: const TextStyle(color: Tone.c400)),
                trailing: SizedBox(
                  width: 170,
                  child: Slider(
                    value: st.fontSize,
                    min: 8,
                    max: 24,
                    divisions: 16,
                    activeColor: Brand.c400,
                    inactiveColor: Tone.c600,
                    onChanged: (v) => vault.updateSettings((s) => s.fontSize = v),
                  ),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Reconnect automatically'),
                subtitle: const Text('Try again up to 6 times when a connection drops', style: TextStyle(color: Tone.c400)),
                value: st.autoReconnect,
                onChanged: (v) => vault.updateSettings((s) => s.autoReconnect = v),
              ),
            ]),
          ),
        ),
        const SectionTitle('About'),
        FadeSlideIn(index: 2, child: _About()),
      ]),
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard();

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    final vault = context.watch<Vault>();
    final secrets = vault.syncSecrets;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Brand.c500.withValues(alpha: .35)),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Brand.c500.withValues(alpha: .14), Tone.c800]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: sync.state == SyncState.syncing
                ? const SizedBox.square(key: ValueKey('s'), dimension: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Brand.c400))
                : Icon(
                    key: ValueKey(sync.state),
                    sync.state == SyncState.error ? Icons.cloud_off_rounded : (secrets != null ? Icons.cloud_done_rounded : Icons.cloud_outlined),
                    color: sync.state == SyncState.error ? danger : Brand.c400,
                    size: 28,
                  ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Text('Cloud sync', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          if (secrets != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Brand.c500.withValues(alpha: .2), borderRadius: BorderRadius.circular(8)),
              child: const Text('ON', style: TextStyle(color: Brand.c300, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
        ]),
        const SizedBox(height: 10),
        if (secrets == null) ...[
          const Text('Sign in with the account you use in KeyPort on your computer, and your hosts, keys and snippets show up here. Everything is end-to-end encrypted: the server never sees your data or your master password.',
              style: TextStyle(color: Tone.c300, height: 1.45)),
          if (sync.error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(sync.error!, style: const TextStyle(color: danger))),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: FilledButton(onPressed: () => _openAuth(context, false), child: const Text('Sign in'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: () => _openAuth(context, true), child: const Text('Create account'))),
          ]),
        ] else ...[
          Text(secrets.email, style: const TextStyle(color: Tone.c100, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(
            sync.state == SyncState.error
                ? sync.error ?? 'Sync failed'
                : (sync.state == SyncState.syncing ? 'Syncing…' : 'Synced ${timeAgo(vault.settings.lastSyncedAt)} · ${Uri.parse(secrets.serverUrl).host}'),
            style: TextStyle(color: sync.state == SyncState.error ? danger : Tone.c400, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sync command history'),
            subtitle: const Text('Commands typed on your computer, for the History sheet', style: TextStyle(color: Tone.c400, fontSize: 12)),
            value: vault.settings.syncHistory,
            onChanged: (v) {
              vault.updateSettings((s) {
                s.syncHistory = v;
                if (v) s.cursor = 0;
              });
              sync.quietSync();
            },
          ),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: sync.state == SyncState.syncing
                    ? null
                    : () async {
                        try {
                          await sync.syncNow();
                          if (context.mounted) toast(context, 'Synced');
                        } catch (e) {
                          if (context.mounted) toast(context, e.toString());
                        }
                      },
                icon: const Icon(Icons.sync_rounded),
                label: const Text('Sync now'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  if (await confirm(context, 'Sign out of sync?', 'Your data stays on this phone. It stops syncing until you sign in again.', ok: 'Sign out')) {
                    await sync.logout();
                  }
                },
                child: const Text('Sign out'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  void _openAuth(BuildContext context, bool create) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => SyncAuthPage(create: create)));
}

class SyncAuthPage extends StatefulWidget {
  const SyncAuthPage({super.key, required this.create});
  final bool create;
  @override
  State<SyncAuthPage> createState() => _SyncAuthPageState();
}

class _SyncAuthPageState extends State<SyncAuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  late final _server = TextEditingController(text: Vault.instance.settings.serverUrl);
  bool _custom = false;
  bool _understand = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (widget.create && !_understand) return setState(() => _error = 'Tick the box to confirm you understand.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final server = _custom ? _server.text : defaultSyncServer;
      if (widget.create) {
        await SyncService.instance.register(server, _email.text, _pass.text);
      } else {
        await SyncService.instance.login(server, _email.text, _pass.text);
      }
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'Signed in. Your vault is syncing.');
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.create ? 'Create sync account' : 'Sign in to sync')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
            Center(
              child: Container(
                width: 74,
                height: 74,
                margin: const EdgeInsets.only(bottom: 22),
                decoration: BoxDecoration(
                  color: Brand.c500.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [BoxShadow(color: Brand.c500.withValues(alpha: .25), blurRadius: 40)],
                ),
                child: const Icon(Icons.lock_rounded, color: Brand.c400, size: 34),
              ),
            ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (v) => v != null && RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'Enter a valid email',
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _pass,
              label: 'Master password',
              validator: (v) => widget.create && (v ?? '').length < 10 ? 'At least 10 characters' : ((v ?? '').isEmpty ? 'Required' : null),
            ),
            if (widget.create) ...[
              const SizedBox(height: 12),
              PasswordField(controller: _pass2, label: 'Repeat master password', validator: (v) => v != _pass.text ? 'Passwords do not match' : null),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: Brand.c500,
                value: _understand,
                onChanged: (v) => setState(() => _understand = v ?? false),
                title: const Text('I understand that nobody can recover my data if I forget this master password.', style: TextStyle(fontSize: 13, color: Tone.c300)),
              ),
            ],
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Use my own sync server', style: TextStyle(fontSize: 14)),
              value: _custom,
              onChanged: (v) => setState(() => _custom = v),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: _custom
                  ? TextFormField(controller: _server, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Server address'))
                  : const SizedBox(width: double.infinity),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: const TextStyle(color: danger))),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Tone.c950)),
                      SizedBox(width: 12),
                      Text('Unlocking (takes a few seconds)…'),
                    ])
                  : Text(widget.create ? 'Create account' : 'Sign in'),
            ),
          ]),
        ),
      );
}

class _About extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Card2(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Image.asset('assets/icon.png', width: 44, height: 44),
            const SizedBox(width: 12),
            Expanded(
              child: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (_, snap) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('KeyPort', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  Text('Version ${snap.data?.version ?? ''}', style: const TextStyle(color: Tone.c400, fontSize: 12.5)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          const Text('Your keys. Your ports. Your servers. A free and open source SSH client.', style: TextStyle(color: Tone.c300, height: 1.4)),
          const SizedBox(height: 12),
          InkWell(
            onTap: () => launchUrl(Uri.parse('https://github.com/ashraful3ra'), mode: LaunchMode.externalApplication),
            child: const Text.rich(TextSpan(children: [
              TextSpan(text: 'Made by ', style: TextStyle(color: Tone.c400)),
              TextSpan(text: 'Ashraful Islam', style: TextStyle(color: Brand.c400, fontWeight: FontWeight.w700)),
            ])),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => launchUrl(Uri.parse('https://github.com/ashraful3ra/keyport'), mode: LaunchMode.externalApplication),
            child: const Text('github.com/ashraful3ra/keyport', style: TextStyle(color: Brand.c400)),
          ),
        ]),
      );
}
