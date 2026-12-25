import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/sessions.dart';
import '../data/vault.dart';
import '../theme.dart';
import 'terminal.dart';
import 'widgets.dart';

class TerminalsPage extends StatelessWidget {
  const TerminalsPage({super.key, required this.onGoHosts});
  final VoidCallback onGoHosts;

  @override
  Widget build(BuildContext context) {
    final mgr = context.watch<SessionManager>();
    context.watch<Vault>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GlowBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              PageHeader(
                title: 'Terminals',
                subtitle: mgr.sessions.isEmpty
                    ? 'No open sessions'
                    : '${mgr.sessions.length} open',
              ),
              Expanded(
                child: mgr.sessions.isEmpty
                    ? EmptyState(
                        icon: Icons.terminal_rounded,
                        title: 'No open terminals',
                        text: 'Tap a host to connect. Open sessions stay here while you switch between them.',
                        action: OutlinedButton.icon(
                          onPressed: onGoHosts,
                          icon: const Icon(Icons.dns_rounded),
                          label: const Text('Go to hosts'),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                        itemCount: mgr.sessions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => FadeSlideIn(
                          key: ValueKey(mgr.sessions[i].id),
                          index: i,
                          child: _SessionCard(session: mgr.sessions[i]),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final host = session.host;
      final (label, color) = switch (session.status) {
        SessionStatus.connected => ('Connected', const Color(0xFF34D399)),
        SessionStatus.connecting => ('Connecting…', const Color(0xFFF5C776)),
        SessionStatus.error => (
          session.retry != null ? 'Reconnecting…' : 'Error',
          danger,
        ),
        SessionStatus.closed => ('Closed', Tone.c400),
      };
      return Pressable(
        child: Card2(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => TerminalPage(session: session)),
          ),
          child: Row(
            children: [
              HostAvatar(
                color: colorFor(session.hostId, host?['color'] as String?),
                os: host?['os'] as String?,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(color: color, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Disconnect',
                icon: const Icon(Icons.close_rounded, color: Tone.c400),
                onPressed: () => SessionManager.instance.close(session),
              ),
            ],
          ),
        ),
      );
    },
  );
}
