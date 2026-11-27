import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/routing/route_names.dart';
import '../l10n/gen/app_localizations.dart';
import '../services/incoming_share.dart';

/// Bottom bar (Home · Projects · Settings) around the three tabs. Also opens
/// images shared into the app, once the user is past onboarding.
class AppShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const AppShell({super.key, required this.navigationShell});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _share = IncomingShare.instance;

  @override
  void initState() {
    super.initState();
    _share.pending.addListener(_openShared);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openShared());
  }

  @override
  void dispose() {
    _share.pending.removeListener(_openShared);
    super.dispose();
  }

  void _openShared() {
    if (!mounted || _share.pending.value.isEmpty) return;
    final files = _share.take();
    if (files.length == 1) {
      context.push(RouteNames.processing, extra: files.first);
    } else {
      context.push(RouteNames.batch, extra: files);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final shell = widget.navigationShell;
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: l.navHome),
          NavigationDestination(
              icon: const Icon(Icons.photo_library_outlined),
              selectedIcon: const Icon(Icons.photo_library),
              label: l.navProjects),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: l.navSettings),
        ],
      ),
    );
  }
}
