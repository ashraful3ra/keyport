import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/keys.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'widgets.dart';

class KeychainPage extends StatelessWidget {
  const KeychainPage({super.key});

  @override
  Widget build(BuildContext context) {
    final keys = context.watch<Vault>().keys;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageHeader(
                title: 'Keychain',
                subtitle:
                    '${keys.length} SSH key${keys.length == 1 ? "" : "s"}',
              ),
              Expanded(
                child: SyncRefresh(
                  child: keys.isEmpty
                      ? LayoutBuilder(
                          builder: (_, c) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: c.maxHeight,
                              child: EmptyState(
                                icon: Icons.key_rounded,
                                title: 'No SSH keys yet',
                                text: 'Generate an Ed25519 key or paste one you already have. Keys sync, encrypted, to your other devices.',
                                action: FilledButton.icon(
                                  onPressed: () => _new(context),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('New key'),
                                ),
                              ),
                            ),
                          ),
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                          itemCount: keys.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final k = keys[i];
                            return FadeSlideIn(
                              key: ValueKey(k['id']),
                              index: i,
                              child: Pressable(
                                child: Card2(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          KeyEditor(keyId: k['id'] as String),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: Brand.c500.withValues(
                                            alpha: .14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.key_rounded,
                                          color: Brand.c400,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              k['label'] as String,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              k['keyType'] as String? ?? '',
                                              style: const TextStyle(
                                                color: Tone.c400,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Copy public key',
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          color: Tone.c300,
                                        ),
                                        onPressed: () {
                                          Clipboard.setData(
                                            ClipboardData(
                                              text:
                                                  k['publicKey'] as String? ??
                                                  '',
                                            ),
                                          );
                                          toast(context, 'Public key copied');
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: keys.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _new(context),
              backgroundColor: Brand.c500,
              foregroundColor: Tone.c950,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'New key',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }

  void _new(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const KeyEditor()));
}

class KeyEditor extends StatefulWidget {
  const KeyEditor({super.key, this.keyId});
  final String? keyId;
  @override
  State<KeyEditor> createState() => _KeyEditorState();
}

class _KeyEditorState extends State<KeyEditor> {
  late final Rec? _existing = Vault.instance.get(widget.keyId);
  late final _label = TextEditingController(
    text: _existing?['label'] as String? ?? 'KeyPort',
  );
  late final _private = TextEditingController(
    text: _existing?['privateKey'] as String? ?? '',
  );
  late final _pass = TextEditingController(
    text: _existing?['passphrase'] as String? ?? '',
  );
  late String _public = _existing?['publicKey'] as String? ?? '';
  late String _type = _existing?['keyType'] as String? ?? '';
  bool _busy = false;
  String? _error;

  Future<void> _generate() async {
    setState(() => _busy = true);
    final k = await generateEd25519(
      _label.text.trim().isEmpty ? 'keyport' : _label.text.trim(),
    );
    setState(() {
      _private.text = k.privateKey;
      _public = k.publicKey;
      _type = k.keyType;
      _pass.clear();
      _busy = false;
      _error = null;
    });
  }

  void _save() {
    try {
      final info = inspectKey(_private.text, _pass.text);
      final saved = Vault.instance.upsert({
        ...?_existing,
        'type': 'key',
        'label': _label.text.trim().isEmpty ? 'Key' : _label.text.trim(),
        'keyType': info.keyType,
        'privateKey': info.privateKey,
        'publicKey': _public.isNotEmpty && _existing == null
            ? _public
            : info.publicKey,
        'passphrase': _pass.text,
      });
      Navigator.pop(context, saved['id'] as String);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_existing == null ? 'New key' : 'Edit key'),
      actions: [
        if (_existing != null)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: danger),
            onPressed: () async {
              if (await confirm(
                context,
                'Delete ${_existing['label']}?',
                'Hosts that use this key will need another one.',
              )) {
                Vault.instance.remove(_existing['id'] as String);
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: _save,
            child: const Text('Save'),
          ),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        TextField(
          controller: _label,
          decoration: const InputDecoration(labelText: 'Label'),
        ),
        const SizedBox(height: 14),
        if (_existing == null)
          OutlinedButton.icon(
            onPressed: _busy ? null : _generate,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome_rounded, color: Brand.c400),
            label: const Text('Generate Ed25519 key'),
          ),
        const SectionTitle('Private key'),
        TextField(
          controller: _private,
          minLines: 5,
          maxLines: 9,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5),
          decoration: const InputDecoration(
            hintText: '-----BEGIN OPENSSH PRIVATE KEY-----\n…',
          ),
          onChanged: (_) => setState(() => _public = ''),
        ),
        const SizedBox(height: 12),
        PasswordField(
          controller: _pass,
          label: 'Passphrase (if the key has one)',
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: danger)),
                ),
        ),
        if (_public.isNotEmpty) ...[
          const SectionTitle('Public key'),
          Card2(
            onTap: () {
              Clipboard.setData(ClipboardData(text: _public));
              toast(context, 'Public key copied');
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _public,
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11.5,
                    color: Brand.c300,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.copy_rounded, size: 15, color: Tone.c400),
                    const SizedBox(width: 6),
                    Text(
                      '$_type  ·  tap to copy, then add it to ~/.ssh/authorized_keys',
                      style: const TextStyle(fontSize: 12, color: Tone.c400),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}
