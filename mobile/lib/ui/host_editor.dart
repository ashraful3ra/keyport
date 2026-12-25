import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import '../theme.dart';
import 'keychain.dart';
import 'widgets.dart';

class HostEditor extends StatefulWidget {
  const HostEditor({super.key, this.hostId, this.presetGroup});
  final String? hostId;
  final String? presetGroup;
  @override
  State<HostEditor> createState() => _HostEditorState();
}

class _HostEditorState extends State<HostEditor> {
  final _form = GlobalKey<FormState>();
  late final Rec? _existing = Vault.instance.get(widget.hostId);
  late final _address = TextEditingController(
    text: _existing?['address'] as String? ?? '',
  );
  late final _label = TextEditingController(
    text: _existing?['label'] as String? ?? '',
  );
  late final _user = TextEditingController(
    text: _existing?['username'] as String? ?? 'root',
  );
  late final _port = TextEditingController(text: '${_existing?['port'] ?? 22}');
  late final _password = TextEditingController(
    text: _existing?['password'] as String? ?? '',
  );
  late final _tag = TextEditingController();
  late String _auth = (_existing?['auth'] as String?) == 'key'
      ? 'key'
      : 'password';
  late String? _keyId = _existing?['keyId'] as String?;
  late String? _groupId =
      (_existing?['groupId'] as String?) ?? widget.presetGroup;
  late String? _snippetId = _existing?['startupSnippetId'] as String?;
  late final List<String> _tags = [
    ...((_existing?['tags'] as List?)?.cast<String>() ?? const []),
  ];
  late String? _color = _existing?['color'] as String?;

  @override
  void initState() {
    super.initState();
    for (final c in [_address, _label, _user]) {
      c.addListener(() => setState(() {}));
    }
  }

  void _save() {
    if (_tag.text.trim().isNotEmpty) _tags.add(_tag.text.trim());
    if (!_form.currentState!.validate()) return;
    Vault.instance.upsert({
      ...?_existing,
      'type': 'host',
      'label': _label.text.trim(),
      'address': _address.text.trim(),
      'port': int.parse(_port.text.trim()),
      'username': _user.text.trim(),
      // Agent auth from the desktop is kept, but a password is used on the phone.
      'auth': _existing?['auth'] == 'agent' && _auth == 'password'
          ? 'agent'
          : _auth,
      'password': _password.text,
      'keyId': _auth == 'key' ? _keyId : null,
      'groupId': _groupId,
      'tags': _tags,
      'color': _color,
      'startupSnippetId': _snippetId,
      'keepAlive': _existing?['keepAlive'] ?? 30,
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final id = _existing?['id'] as String? ?? 'new';
    final preview = colorFor(
      _existing?['id'] as String? ?? _address.text,
      _color,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_existing == null ? 'New host' : 'Edit host'),
        actions: [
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
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            FadeSlideIn(
              child: Card2(
                child: Row(
                  children: [
                    Hero(
                      tag: 'avatar-$id',
                      child: HostAvatar(
                        color: preview,
                        os: _existing?['os'] as String?,
                        size: 52,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _label.text.isNotEmpty
                                ? _label.text
                                : (_address.text.isNotEmpty
                                      ? _address.text
                                      : 'New host'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ssh ${_user.text}@${_address.text}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Tone.c400,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _address,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Address',
                hintText: '192.168.1.10 or server.example.com',
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? 'Address is required'
                  : (v.trim().contains(' ') ? 'No spaces allowed' : null),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _label,
              decoration: const InputDecoration(
                labelText: 'Label',
                hintText: 'Production web server',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _user,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Required' : null,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 100,
                  child: TextFormField(
                    controller: _port,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Port'),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 65535 ? '1-65535' : null;
                    },
                  ),
                ),
              ],
            ),
            const SectionTitle('Authentication'),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'password',
                  label: Text('Password'),
                  icon: Icon(Icons.password_rounded),
                ),
                ButtonSegment(
                  value: 'key',
                  label: Text('SSH key'),
                  icon: Icon(Icons.key_rounded),
                ),
              ],
              selected: {_auth},
              onSelectionChanged: (s) => setState(() => _auth = s.first),
              style: SegmentedButton.styleFrom(
                backgroundColor: Tone.c850,
                selectedBackgroundColor: Brand.c500.withValues(alpha: .18),
                selectedForegroundColor: Brand.c300,
                foregroundColor: Tone.c300,
                side: const BorderSide(color: Tone.c600),
              ),
            ),
            const SizedBox(height: 12),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: _auth == 'key'
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: vault.get(_keyId) != null
                                  ? _keyId
                                  : null,
                              isExpanded: true,
                              dropdownColor: Tone.c750,
                              borderRadius: BorderRadius.circular(12),
                              decoration: const InputDecoration(
                                labelText: 'Key',
                              ),
                              items: [
                                for (final k in vault.keys)
                                  DropdownMenuItem(
                                    value: k['id'] as String,
                                    child: Text(
                                      '${k['label']}  ·  ${k['keyType']}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _keyId = v),
                              validator: (v) => _auth == 'key' && v == null
                                  ? 'Choose a key, or create one'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'New key',
                            onPressed: () async {
                              final id = await Navigator.of(context)
                                  .push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => const KeyEditor(),
                                    ),
                                  );
                              if (id != null) setState(() => _keyId = id);
                            },
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            PasswordField(
              controller: _password,
              label: _auth == 'key'
                  ? 'Password (optional fallback)'
                  : 'Password (empty = ask each time)',
            ),
            const SectionTitle('Organize'),
            DropdownButtonFormField<String?>(
              initialValue: vault.get(_groupId) != null ? _groupId : null,
              dropdownColor: Tone.c750,
              borderRadius: BorderRadius.circular(12),
              decoration: const InputDecoration(labelText: 'Group'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No group')),
                for (final g in vault.groups)
                  DropdownMenuItem(
                    value: g['id'] as String,
                    child: Text(g['name'] as String),
                  ),
              ],
              onChanged: (v) => setState(() => _groupId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tag,
              decoration: const InputDecoration(
                labelText: 'Tags',
                hintText: 'Type a tag and press enter',
              ),
              onSubmitted: (v) => setState(() {
                if (v.trim().isNotEmpty && !_tags.contains(v.trim()))
                  _tags.add(v.trim());
                _tag.clear();
              }),
            ),
            if (_tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in _tags)
                      InputChip(
                        label: Text(t),
                        backgroundColor: Tone.c750,
                        side: const BorderSide(color: Tone.c600),
                        onDeleted: () => setState(() => _tags.remove(t)),
                      ),
                  ],
                ),
              ),
            const SectionTitle('Color'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [_swatch(null), for (final c in hostColors) _swatch(c)],
            ),
            const SectionTitle('Startup snippet'),
            DropdownButtonFormField<String?>(
              initialValue: vault.get(_snippetId) != null ? _snippetId : null,
              dropdownColor: Tone.c750,
              borderRadius: BorderRadius.circular(12),
              decoration: const InputDecoration(labelText: 'Runs after login'),
              items: [
                const DropdownMenuItem(value: null, child: Text('None')),
                for (final s in vault.snippets)
                  DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text(s['label'] as String),
                  ),
              ],
              onChanged: (v) => setState(() => _snippetId = v),
            ),
          ],
        ),
      ),
    );
  }

  Widget _swatch(Color? c) {
    final hex = c == null ? null : toHex(c);
    final sel = _color == hex;
    return GestureDetector(
      onTap: () => setState(() => _color = hex),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: c ?? Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(
            color: sel
                ? Colors.white
                : (c == null ? Tone.c500 : Colors.transparent),
            width: sel ? 2.5 : 1.5,
          ),
        ),
        child: c == null
            ? const Center(
                child: Text(
                  'A',
                  style: TextStyle(
                    color: Tone.c300,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            : (sel
                  ? const Icon(Icons.check_rounded, size: 18, color: Tone.c950)
                  : null),
      ),
    );
  }
}
