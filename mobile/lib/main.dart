import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'data/sessions.dart';
import 'data/sync.dart';
import 'data/vault.dart';
import 'theme.dart';
import 'ui/hosts.dart';
import 'ui/keychain.dart';
import 'ui/prompts.dart';
import 'ui/settings.dart';
import 'ui/snippets.dart';
import 'ui/terminals.dart';
import 'ui/update_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Tone.c850,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  await Vault.instance.load();
  await SyncService.instance.init();
  installPrompts();
  runApp(const KeyPortApp());
}

class KeyPortApp extends StatelessWidget {
  const KeyPortApp({super.key});

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: SyncService.instance),
      ChangeNotifierProvider.value(value: SessionManager.instance),
    ],
    child: MaterialApp(
      title: 'KeyPort',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(),
      home: const HomeShell(),
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) checkForUpdateQuietly(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) Vault.instance.flush();
    if (state == AppLifecycleState.resumed) SyncService.instance.quietSync();
  }

  @override
  Widget build(BuildContext context) {
    final open = context.watch<SessionManager>().sessions.length;
    final pages = [
      const HostsPage(),
      TerminalsPage(onGoHosts: () => setState(() => _tab = 0)),
      const KeychainPage(),
      const SnippetsPage(),
      const SettingsPage(),
    ];
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .02),
              end: Offset.zero,
            ).animate(a),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        decoration: BoxDecoration(
          color: Tone.c850,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Tone.c700),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: NavigationBar(
            backgroundColor: Colors.transparent,
            height: 64,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            animationDuration: const Duration(milliseconds: 400),
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.dns_outlined),
                selectedIcon: Icon(Icons.dns_rounded),
                label: 'Hosts',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: open > 0,
                  label: Text('$open'),
                  backgroundColor: Brand.c500,
                  textColor: Tone.c950,
                  child: const Icon(Icons.terminal_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: open > 0,
                  label: Text('$open'),
                  backgroundColor: Brand.c500,
                  textColor: Tone.c950,
                  child: const Icon(Icons.terminal_rounded),
                ),
                label: 'Terminals',
              ),
              const NavigationDestination(
                icon: Icon(Icons.key_outlined),
                selectedIcon: Icon(Icons.key_rounded),
                label: 'Keychain',
              ),
              const NavigationDestination(
                icon: Icon(Icons.code_outlined),
                selectedIcon: Icon(Icons.code_rounded),
                label: 'Snippets',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
