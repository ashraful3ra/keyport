import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/sessions.dart';
import '../data/sync.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'host_editor.dart';
import 'terminal.dart';
import 'widgets.dart';

void openTerminal(BuildContext context, String hostId) {
  final s = SessionManager.instance.open(hostId);
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => TerminalPage(session: s)));
}

class HostsPage extends StatefulWidget {
  const HostsPage({super.key});
  @override
  State<HostsPage> createState() => _HostsPageState();
}

class _HostsPageState extends State<HostsPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _group;

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<Vault>();
    final groups = vault.groups;
    final hosts = vault.hosts.where((h) {
      if (_group != null && h['groupId'] != _group) return false;
      if (_q.isEmpty) return true;
      final tags = (h['tags'] as List?)?.cast<String>() ?? const [];
      return [
        h['label'],
        h['address'],
        h['username'],
        ...tags,
      ].any((s) => (s as String?)?.toLowerCase().contains(_q) ?? false);
    }).toList();
    final recent = _q.isEmpty && _group == null
        ? (vault.hosts.where((h) => h['lastConnectedAt'] != null).toList()
                ..sort(
                  (a, b) => (b['lastConnectedAt'] as num).compareTo(
                    a['lastConnectedAt'] as num,
                  ),
                ))
              .take(6)
              .toList()
        : <Rec>[];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: SyncRefresh(
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.asset(
                            'assets/icon.png',
                            width: 38,
                            height: 38,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'KeyPort',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: Tone.c100,
                                  letterSpacing: -.4,
                                ),
                              ),
                              Text(
                                '${vault.hosts.length} host${vault.hosts.length == 1 ? '' : 's'}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Tone.c400,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const _SyncPill(),
                        IconButton(
                          tooltip: 'New group',
                          icon: const Icon(
                            Icons.create_new_folder_outlined,
                            color: Tone.c300,
                          ),
                          onPressed: () => _editGroup(context, null),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: TextField(
                      controller: _search,
                      onChanged: (v) =>
                          setState(() => _q = v.trim().toLowerCase()),
                      decoration: InputDecoration(
                        hintText: 'Search hosts',
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Tone.c400,
                        ),
                        suffixIcon: _q.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Tone.c400,
                                ),
                                onPressed: () => setState(() {
                                  _search.clear();
                                  _q = '';
                                }),
                              ),
                      ),
                    ),
                  ),
                ),
                if (groups.isNotEmpty)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 54,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        children: [
                          _chip('All', null, vault.hosts.length),
                          for (final g in groups)
                            _chip(
                              g['name'] as String,
                              g['id'] as String,
                              vault.hosts
                                  .where((h) => h['groupId'] == g['id'])
                                  .length,
                              group: g,
                            ),
                        ],
                      ),
                    ),
                  ),
                if (vault.hosts.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.dns_rounded,
                      title: 'Add your first server',
                      text: 'Save a host once and connect with one tap. Or sign in to sync in Settings to bring hosts from your computer.',
                      action: FilledButton.icon(
                        onPressed: () => _newHost(context),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('New host'),
                      ),
                    ),
                  )
                else ...[
                  if (recent.isNotEmpty) ...[
                    const SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverToBoxAdapter(child: SectionTitle('Recent')),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 92,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: recent.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, i) => FadeSlideIn(
                            index: i,
                            child: _RecentCard(host: recent[i]),
                          ),
                        ),
                      ),
                    ),
                  ],
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverToBoxAdapter(
                      child: SectionTitle(
                        _q.isNotEmpty ? 'Results (${hosts.length})' : 'Hosts',
                      ),
                    ),
                  ),
                  if (hosts.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(
                          child: Text(
                            'No hosts here.',
                            style: TextStyle(color: Tone.c400),
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                    sliver: SliverList.separated(
                      itemCount: hosts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => FadeSlideIn(
                        key: ValueKey(hosts[i]['id']),
                        index: i,
                        child: HostCard(host: hosts[i]),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: vault.hosts.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _newHost(context),
              backgroundColor: Brand.c500,
              foregroundColor: Tone.c950,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'New host',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
    );
  }

  Widget _chip(String label, String? id, int count, {Rec? group}) {
    final sel = _group == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onLongPress: group == null ? null : () => _editGroup(context, group),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: sel ? Brand.c500.withValues(alpha: .16) : Tone.c800,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: sel ? Brand.c500.withValues(alpha: .6) : Tone.c700,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _group = id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  if (id != null) ...[
                    Icon(
                      Icons.folder_rounded,
                      size: 16,
                      color: sel ? Brand.c300 : Tone.c400,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: sel ? Brand.c300 : Tone.c200,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: TextStyle(
                      color: sel ? Brand.c300 : Tone.c400,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _newHost(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => HostEditor(presetGroup: _group)));

  Future<void> _editGroup(BuildContext context, Rec? group) async {
    final c = TextEditingController(text: group?['name'] as String? ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(group == null ? 'New group' : 'Edit group'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          if (group != null)
            TextButton(
              onPressed: () => Navigator.pop(d, '\u0000delete'),
              child: const Text('Delete', style: TextStyle(color: danger)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel', style: TextStyle(color: Tone.c300)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (r == null) return;
    if (r == '\u0000delete') {
      Vault.instance.remove(group!['id'] as String);
      if (_group == group['id']) setState(() => _group = null);
      return;
    }
    if (r.trim().isEmpty) return;
    Vault.instance.upsert({...?group, 'type': 'group', 'name': r.trim()});
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.host});
  final Rec host;
  @override
  Widget build(BuildContext context) {
    final id = host['id'] as String;
    return Pressable(
      child: SizedBox(
        width: 150,
        child: Card2(
          onTap: () => openTerminal(context, id),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HostAvatar(
                color: colorFor(id, host['color'] as String?),
                os: host['os'] as String?,
                size: 32,
              ),
              const Spacer(),
              Text(
                Vault.label(host),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Tone.c100,
                ),
              ),
              Text(
                timeAgo(host['lastConnectedAt'] as num?),
                style: const TextStyle(fontSize: 11.5, color: Tone.c400),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String timeAgo(num? ms) {
  if (ms == null) return 'never';
  final d = DateTime.now().difference(
    DateTime.fromMillisecondsSinceEpoch(ms.toInt()),
  );
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

class HostCard extends StatelessWidget {
  const HostCard({super.key, required this.host});
  final Rec host;

  @override
  Widget build(BuildContext context) {
    final id = host['id'] as String;
    final tags = (host['tags'] as List?)?.cast<String>() ?? const [];
    final port = (host['port'] as num?)?.toInt() ?? 22;
    return Pressable(
      child: Card2(
        onTap: () => openTerminal(context, id),
        onLongPress: () => showHostMenu(context, host),
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          children: [
            Hero(
              tag: 'avatar-$id',
              child: HostAvatar(
                color: colorFor(id, host['color'] as String?),
                os: host['os'] as String?,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Vault.label(host),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Tone.c100,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'ssh, ${host['username']}${port != 22 ? ', :$port' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: Tone.c400),
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      children: [
                        for (final t in tags.take(3))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Tone.c700,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              t,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Tone.c200,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.more_vert_rounded, color: Tone.c400),
              onPressed: () => showHostMenu(context, host),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showHostMenu(BuildContext context, Rec host) async {
  final id = host['id'] as String;
  final vault = Vault.instance;
  Widget item(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? color,
  }) => ListTile(
    leading: Icon(icon, color: color ?? Tone.c300),
    title: Text(
      label,
      style: TextStyle(color: color ?? Tone.c100, fontWeight: FontWeight.w500),
    ),
    onTap: () {
      Navigator.pop(context);
      onTap();
    },
  );
  await showModalBottomSheet<void>(
    context: context,
    builder: (_) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Row(
              children: [
                HostAvatar(
                  color: colorFor(id, host['color'] as String?),
                  os: host['os'] as String?,
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        Vault.label(host),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${host['username']}@${host['address']}',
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
          const Divider(height: 1),
          item(
            Icons.terminal_rounded,
            'Connect',
            () => openTerminal(context, id),
          ),
          item(
            Icons.edit_outlined,
            'Edit host',
            () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => HostEditor(hostId: id))),
          ),
          item(Icons.copy_rounded, 'Duplicate', () {
            final copy = Map<String, dynamic>.from(host)
              ..remove('id')
              ..remove('createdAt')
              ..remove('lastConnectedAt')
              ..remove('revision');
            copy['label'] = '${Vault.label(host)} copy';
            vault.upsert(copy);
          }),
          item(Icons.delete_outline_rounded, 'Delete', () async {
            if (await confirm(
              context,
              'Delete ${Vault.label(host)}?',
              'Its port forwarding rules will be deleted too.',
            ))
              vault.remove(id);
          }, color: danger),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// Sync state at a glance on the hosts page; tap to sync now.
class _SyncPill extends StatelessWidget {
  const _SyncPill();
  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    if (!sync.signedIn) return const SizedBox.shrink();
    final (icon, color, text) = switch (sync.state) {
      SyncState.syncing => (
        Icons.sync_rounded,
        const Color(0xFFF5C776),
        'Syncing',
      ),
      SyncState.error => (Icons.cloud_off_rounded, danger, 'Sync error'),
      _ => (Icons.cloud_done_rounded, Brand.c300, 'Synced'),
    };
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: color.withValues(alpha: .12),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: .35)),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => pullToSync(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 5),
                Text(
                  text,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
