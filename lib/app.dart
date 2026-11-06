import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'screens/bill_detail.dart';
import 'screens/bill_form.dart';
import 'screens/calendar.dart';
import 'screens/bills.dart';
import 'screens/estimate.dart';
import 'screens/history.dart';
import 'screens/home.dart';
import 'screens/renewals.dart';
import 'screens/scan.dart';
import 'screens/settings.dart';
import 'screens/year.dart';
import 'services/notifications.dart';
import 'state/store.dart';
import 'ui/shell.dart';

final _rootKey = GlobalKey<NavigatorState>();

final router = GoRouter(
  navigatorKey: _rootKey,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/bills', builder: (_, _) => const BillsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/renewals', builder: (_, _) => const RenewalsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/history', builder: (_, _) => const HistoryScreen())]),
      ],
    ),
    GoRoute(
      path: '/bill/new',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => BillFormScreen(preset: s.extra as BillPreset?),
    ),
    GoRoute(
      path: '/bill/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => BillDetailScreen(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/bill/:id/edit',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => BillFormScreen(id: s.pathParameters['id']),
    ),
    GoRoute(
      path: '/renewal/new',
      parentNavigatorKey: _rootKey,
      builder: (_, _) => const RenewalFormScreen(),
    ),
    GoRoute(
      path: '/renewal/:id',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => RenewalFormScreen(id: s.pathParameters['id']),
    ),
    GoRoute(path: '/settings', parentNavigatorKey: _rootKey, builder: (_, _) => const SettingsScreen()),
    GoRoute(path: '/calendar', parentNavigatorKey: _rootKey, builder: (_, _) => const CalendarScreen()),
    GoRoute(path: '/year', parentNavigatorKey: _rootKey, builder: (_, _) => const YearScreen()),
    GoRoute(
      path: '/scan',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => ScanScreen(billId: s.uri.queryParameters['bill']),
    ),
    GoRoute(
      path: '/estimate',
      parentNavigatorKey: _rootKey,
      builder: (_, s) => EstimateScreen(billId: s.uri.queryParameters['bill']),
    ),
  ],
);

const seed = Color(0xFF0F766E);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: scheme.surface,
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, scrolledUnderElevation: 1, centerTitle: false),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class BayarinApp extends ConsumerStatefulWidget {
  const BayarinApp({super.key});

  @override
  ConsumerState<BayarinApp> createState() => _BayarinAppState();
}

class _BayarinAppState extends ConsumerState<BayarinApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reschedule());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.read(todayProvider.notifier).refresh();
  }

  Future<void> _reschedule() async {
    if (!Notifications.supported) return;
    final settings = ref.read(settingsProvider);
    final ledger = ref.read(ledgerProvider);
    if (ledger.data.isEmpty) return;
    if (!settings.askedNotifications) {
      ref.read(settingsProvider.notifier).update((s) => s.copyWith(askedNotifications: true));
      await Notifications.requestPermission();
    }
    await Notifications.reschedule(ledger, ref.read(settingsProvider));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(ledgerProvider, (_, _) => _reschedule());
    ref.listen(settingsProvider.select((s) => (s.reminderHour, s.filipino)), (_, _) => _reschedule());
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'Bayarin',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: settings.theme,
      locale: Locale(settings.filipino ? 'fil' : 'en'),
      supportedLocales: const [Locale('en'), Locale('fil')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}
