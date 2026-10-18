import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../state/store.dart';

/// Bottom navigation on phones, a side rail on tablets and desktop.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final overdue = ref.watch(ledgerProvider.select((l) => l.openCycles().where((c) => c.due.isBefore(l.today)).length));
    final renewalsDue = ref.watch(ledgerProvider.select((l) => l.renewalsDue().length));

    Widget badged(IconData icon, int count) =>
        count == 0 ? Icon(icon) : Badge(label: Text('$count'), child: Icon(icon));

    final items = [
      (badged(Icons.today_outlined, overdue), badged(Icons.today, overdue), t('Due', 'Bayarin')),
      (const Icon(Icons.receipt_long_outlined), const Icon(Icons.receipt_long), t('Bills', 'Bills')),
      (badged(Icons.badge_outlined, renewalsDue), badged(Icons.badge, renewalsDue), t('Renewals', 'Renewal')),
      (const Icon(Icons.insights_outlined), const Icon(Icons.insights), t('History', 'Kasaysayan')),
    ];

    void go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

    final wide = MediaQuery.sizeOf(context).width >= 840;
    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: go,
            extended: MediaQuery.sizeOf(context).width >= 1100,
            minExtendedWidth: 200,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const AppMark(size: 36),
                if (MediaQuery.sizeOf(context).width >= 1100) ...[
                  const SizedBox(width: 12),
                  Text('Bayarin', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ]),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton(
                    tooltip: t('Settings', 'Settings'),
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => context.push('/settings'),
                  ),
                ),
              ),
            ),
            destinations: [
              for (final (icon, selected, label) in items)
                NavigationRailDestination(icon: icon, selectedIcon: selected, label: Text(label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: shell),
        ]),
      );
    }
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: go,
        destinations: [
          for (final (icon, selected, label) in items) NavigationDestination(icon: icon, selectedIcon: selected, label: label),
        ],
      ),
    );
  }
}

/// The app's logo: a peso sign on a rounded tile.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(size * 0.28)),
      child: Text(
        '₱',
        style: TextStyle(color: scheme.onPrimary, fontSize: size * 0.58, fontWeight: FontWeight.w800, height: 1),
      ),
    );
  }
}
