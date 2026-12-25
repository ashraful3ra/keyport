import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/sync.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'hosts.dart' show timeAgo;
import 'update_dialog.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final st = vault.settings;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            children: [
              const PageHeader(title: 'Settings'),
              const FadeSlideIn(child: _SyncCard()),
              const SectionTitle('Terminal'),
              FadeSlideIn(
                index: 1,
                child: Group(
                  children: [
                    Row2(
                      icon: Icons.format_size_rounded,
                      color: const Color(0xFF6AA8FF),
                      title: 'Text size',
                      subtitle: '${st.fontSize.round()} px',
                      trailing: _Stepper(
                        onMinus: st.fontSize > 8
                            ? () => vault.updateSettings((s) => s.fontSize -= 1)
                            : null,
                        onPlus: st.fontSize < 24
                            ? () => vault.updateSettings((s) => s.fontSize += 1)
                            : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D1119),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Tone.c700),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: const [
                              TextSpan(
                                text: 'root@server',
                                style: TextStyle(color: Color(0xFF5EE6A8)),
                              ),
                              TextSpan(
                                text: ':',
                                style: TextStyle(color: Tone.c200),
                              ),
                              TextSpan(
                                text: '~',
                                style: TextStyle(color: Color(0xFF6AA8FF)),
                              ),
                              TextSpan(
                                text: r'$ ls -la',
                                style: TextStyle(color: Tone.c100),
                              ),
                            ],
                          ),
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: st.fontSize,
                          ),
                        ),
                      ),
                    ),
                    Row2(
                      icon: Icons.autorenew_rounded,
                      color: const Color(0xFF5EE6A8),
                      title: 'Reconnect automatically',
                      subtitle: 'Up to 6 tries when a connection drops',
                      trailing: Switch(
                        value: st.autoReconnect,
                        onChanged: (v) =>
                            vault.updateSettings((s) => s.autoReconnect = v),
                      ),
                    ),
                  ],
                ),
              ),
              const SectionTitle('About'),
              FadeSlideIn(index: 2, child: _About()),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.onMinus, required this.onPlus});
  final VoidCallback? onMinus, onPlus;
  @override
  Widget build(BuildContext context) {
    Widget b(IconData i, VoidCallback? f) => Material(
      color: Tone.c750,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: f,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(i, size: 18, color: f == null ? Tone.c500 : Tone.c100),
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        b(Icons.remove_rounded, onMinus),
        const SizedBox(width: 6),
        b(Icons.add_rounded, onPlus),
      ],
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

    if (secrets == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: Tone.c800,
          border: Border.all(color: Tone.c700),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                IconTile(Icons.cloud_sync_rounded, Brand.c400, size: 46),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cloud sync',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'End-to-end encrypted',
                        style: TextStyle(
                          color: Brand.c300,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Sign in with your KeyPort account to bring hosts, keys and snippets from your computer. The server never sees your data or your master password.',
              style: TextStyle(color: Tone.c300, height: 1.45),
            ),
            if (sync.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(sync.error!, style: const TextStyle(color: danger)),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _openAuth(context, false),
                    child: const Text('Sign in'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Tone.c700,
                      foregroundColor: Tone.c100,
                    ),
                    onPressed: () => _openAuth(context, true),
                    child: const Text('Create account'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final error = sync.state == SyncState.error;
    final syncing = sync.state == SyncState.syncing;
    final statusText = error
        ? (sync.error ?? 'Sync failed')
        : (syncing
              ? 'Syncing…'
              : 'Synced ${timeAgo(vault.settings.lastSyncedAt)}');
    final statusColor = error
        ? danger
        : (syncing ? const Color(0xFFF5C776) : const Color(0xFF5EE6A8));
    return Group(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Brand.c400, Brand.c600],
                  ),
                ),
                child: Text(
                  secrets.email.characters.first.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Tone.c950,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      secrets.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: statusColor.withValues(alpha: .6),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            statusText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: error ? danger : Tone.c300,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Brand.c500.withValues(alpha: .15),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: syncing
                      ? null
                      : () async {
                          try {
                            await sync.syncNow();
                            if (context.mounted) toast(context, 'Synced');
                          } catch (e) {
                            if (context.mounted) toast(context, e.toString());
                          }
                        },
                  child: SizedBox.square(
                    dimension: 44,
                    child: AnimatedRotation(
                      turns: syncing ? 1 : 0,
                      duration: const Duration(milliseconds: 900),
                      child: const Icon(Icons.sync_rounded, color: Brand.c300),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Row2(
          icon: Icons.dns_rounded,
          color: Brand.c400,
          title: 'Server',
          subtitle: Uri.parse(secrets.serverUrl).host,
          trailing: const Icon(Icons.lock_rounded, size: 16, color: Tone.c500),
        ),
        Row2(
          icon: Icons.history_rounded,
          color: const Color(0xFFC29BFF),
          title: 'Sync command history',
          subtitle: 'Commands typed on your computer',
          trailing: Switch(
            value: vault.settings.syncHistory,
            onChanged: (v) {
              vault.updateSettings((s) {
                s.syncHistory = v;
                if (v) s.cursor = 0;
              });
              sync.quietSync();
            },
          ),
        ),
        Row2(
          icon: Icons.logout_rounded,
          color: danger,
          title: 'Sign out',
          titleColor: danger,
          subtitle: 'Data stays on this phone',
          onTap: () async {
            if (await confirm(
              context,
              'Sign out of sync?',
              'Your data stays on this phone. It stops syncing until you sign in again.',
              ok: 'Sign out',
            )) {
              await sync.logout();
            }
          },
        ),
      ],
    );
  }

  void _openAuth(BuildContext context, bool create) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => SyncAuthPage(create: create)));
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
  late final _server = TextEditingController(
    text: Vault.instance.settings.serverUrl,
  );
  bool _custom = false;
  bool _understand = false;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (widget.create && !_understand)
      return setState(() => _error = 'Tick the box to confirm you understand.');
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
    appBar: AppBar(
      title: Text(widget.create ? 'Create sync account' : 'Sign in to sync'),
    ),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Center(
            child: Container(
              width: 74,
              height: 74,
              margin: const EdgeInsets.only(bottom: 22),
              decoration: BoxDecoration(
                color: Brand.c500.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Brand.c500.withValues(alpha: .25),
                    blurRadius: 40,
                  ),
                ],
              ),
              child: const Icon(
                Icons.lock_rounded,
                color: Brand.c400,
                size: 34,
              ),
            ),
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email'),
            validator: (v) =>
                v != null &&
                    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())
                ? null
                : 'Enter a valid email',
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _pass,
            label: 'Master password',
            validator: (v) => widget.create && (v ?? '').length < 10
                ? 'At least 10 characters'
                : ((v ?? '').isEmpty ? 'Required' : null),
          ),
          if (widget.create) ...[
            const SizedBox(height: 12),
            PasswordField(
              controller: _pass2,
              label: 'Repeat master password',
              validator: (v) =>
                  v != _pass.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 10),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: Brand.c500,
              value: _understand,
              onChanged: (v) => setState(() => _understand = v ?? false),
              title: const Text(
                'I understand that nobody can recover my data if I forget this master password.',
                style: TextStyle(fontSize: 13, color: Tone.c300),
              ),
            ),
          ],
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Use my own sync server',
              style: TextStyle(fontSize: 14),
            ),
            value: _custom,
            onChanged: (v) => setState(() => _custom = v),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _custom
                ? TextFormField(
                    controller: _server,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Server address',
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(_error!, style: const TextStyle(color: danger)),
                  ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Tone.c950,
                        ),
                      ),
                      SizedBox(width: 12),
                      Text('Unlocking (takes a few seconds)…'),
                    ],
                  )
                : Text(widget.create ? 'Create account' : 'Sign in'),
          ),
        ],
      ),
    ),
  );
}

class _About extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Group(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset('assets/icon.png', width: 52, height: 52),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (_, snap) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'KeyPort',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      'Version ${snap.data?.version ?? ''} · Free and open source',
                      style: const TextStyle(color: Tone.c400, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      Row2(
        icon: Icons.system_update_rounded,
        color: Brand.c400,
        title: 'Check for updates',
        subtitle: 'New versions come from GitHub releases',
        trailing: const Icon(Icons.chevron_right_rounded, color: Tone.c400),
        onTap: () => checkForUpdateNow(context),
      ),
      Row2(
        icon: Icons.favorite_rounded,
        color: const Color(0xFFF472B6),
        title: 'Made by Ashraful Islam',
        subtitle: 'github.com/ashraful3ra',
        trailing: const Icon(
          Icons.open_in_new_rounded,
          size: 18,
          color: Tone.c400,
        ),
        onTap: () => launchUrl(
          Uri.parse('https://github.com/ashraful3ra'),
          mode: LaunchMode.externalApplication,
        ),
      ),
      Row2(
        icon: Icons.code_rounded,
        color: const Color(0xFF6AA8FF),
        title: 'Source code',
        subtitle: 'github.com/ashraful3ra/keyport',
        trailing: const Icon(
          Icons.open_in_new_rounded,
          size: 18,
          color: Tone.c400,
        ),
        onTap: () => launchUrl(
          Uri.parse('https://github.com/ashraful3ra/keyport'),
          mode: LaunchMode.externalApplication,
        ),
      ),
    ],
  );
}
