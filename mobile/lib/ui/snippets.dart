import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/vault.dart';
import '../theme.dart';
import 'widgets.dart';

class SnippetsPage extends StatelessWidget {
  const SnippetsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final snippets = context.watch<Vault>().snippets;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageHeader(
                title: 'Snippets',
                subtitle:
                    '${snippets.length} saved command${snippets.length == 1 ? "" : "s"}',
              ),
              Expanded(
                child: SyncRefresh(
                  child: snippets.isEmpty
                      ? LayoutBuilder(
                          builder: (_, c) => SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: SizedBox(
                              height: c.maxHeight,
                              child: EmptyState(
                                icon: Icons.code_rounded,
                                title: 'No snippets yet',
                                text: 'Save commands you run often, then run them from any terminal with one tap.',
                                action: FilledButton.icon(
                                  onPressed: () => _edit(context, null),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('New snippet'),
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
                          itemCount: snippets.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final s = snippets[i];
                            return FadeSlideIn(
                              key: ValueKey(s['id']),
                              index: i,
                              child: Pressable(
                                child: Card2(
                                  onTap: () => _edit(context, s),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFC29BFF)
                                              .withValues(alpha: .14),
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.code_rounded,
                                          color: Color(0xFFC29BFF),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s['label'] as String,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              s['script'] as String,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontFamily: 'JetBrainsMono',
                                                fontSize: 12,
                                                color: Tone.c400,
                                              ),
                                            ),
                                          ],
                                        ),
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
      floatingActionButton: snippets.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(context, null),
              backgroundColor: Brand.c500,
              foregroundColor: Tone.c950,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'New snippet',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }

  Future<void> _edit(BuildContext context, Rec? s) async {
    final label = TextEditingController(text: s?['label'] as String? ?? '');
    final script = TextEditingController(text: s?['script'] as String? ?? '');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(c).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s == null ? 'New snippet' : 'Edit snippet',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: label,
              autofocus: s == null,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'Disk usage',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: script,
              minLines: 3,
              maxLines: 8,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13),
              decoration: const InputDecoration(
                labelText: 'Commands',
                hintText: 'df -h',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (s != null)
                  TextButton.icon(
                    onPressed: () {
                      Vault.instance.remove(s['id'] as String);
                      Navigator.pop(c);
                    },
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: danger,
                    ),
                    label: const Text(
                      'Delete',
                      style: TextStyle(color: danger),
                    ),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    if (label.text.trim().isEmpty || script.text.trim().isEmpty)
                      return;
                    Vault.instance.upsert({
                      ...?s,
                      'type': 'snippet',
                      'label': label.text.trim(),
                      'script': script.text,
                    });
                    Navigator.pop(c);
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
