import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'logic/reminders.dart';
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
import 'services/home_widget.dart';
import 'services/isolate_link_stub.dart' if (dart.library.io) 'services/isolate_link_io.dart';
import 'services/notifications.dart';
import 'services/reminder_actions.dart';
import 'state/store.dart';
import 'ui/shell.dart';
import 'ui/widgets.dart';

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
    if (Notifications.supported) {
      Notifications.onOpen = _openReminder;
      listenForReminders(onAction: _onReminderAction, onDataChanged: _refresh);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reschedule();
      _updateWidget();
      Notifications.openFromLaunch();
      HomeWidget.listen(_openBill);
    });
  }

  @override
  void dispose() {
    if (Notifications.supported) {
      Notifications.onOpen = null;
      stopListeningForReminders();
    }
    HomeWidget.stopListening();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// Rereads the data first, since a new day makes the store save.
  Future<void> _refresh() async {
    if (Notifications.supported) await refreshFromDisk(ProviderScope.containerOf(context, listen: false));
    if (mounted) ref.read(todayProvider.notifier).refresh();
  }

  void _openBill(String id) {
    if (mounted && ref.read(storeProvider).bill(id) != null) router.push('/bill/$id');
  }

  void _openReminder(ReminderPayload p) {
    final data = ref.read(storeProvider);
    final target = p.target;
    if (target != null) _openBill(target.billId);
    if (p.renewalId != null && data.renewal(p.renewalId!) != null) router.push('/renewal/${p.renewalId}');
  }

  /// A reminder's button was tapped while the app is running.
  Future<void> _onReminderAction(String action, String payload) async {
    final result = await performReminderAction(ProviderScope.containerOf(context, listen: false), action, payload);
    if (result == null || !mounted) return;
    final t = ref.read(trProvider);
    // Inactive is the app showing behind the notification shade.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final onScreen = lifecycle == null || lifecycle == AppLifecycleState.resumed || lifecycle == AppLifecycleState.inactive;
    final rootContext = _rootKey.currentContext;
    if (!onScreen || rootContext == null || !rootContext.mounted) {
      await Notifications.confirm(result, t);
      return;
    }
    final payment = result.payment;
    toast(
      rootContext,
      result.message(t),
      action: payment == null
          ? null
          : SnackBarAction(
              label: t('Undo', 'Ibalik'),
              onPressed: () => ref.read(storeProvider.notifier).deletePayment(payment.id),
            ),
    );
  }

  Future<void> _reschedule() async {
    if (!Notifications.supported) return;
    if (ref.read(storeProvider).isEmpty) return;
    if (!ref.read(settingsProvider).askedNotifications) {
      ref.read(settingsProvider.notifier).update((s) => s.copyWith(askedNotifications: true));
      await Notifications.requestPermission();
      if (!mounted) return;
    }
    await Notifications.reschedule(ref.read(ledgerProvider), ref.read(settingsProvider), ref.read(snoozesProvider));
  }

  void _updateWidget() => HomeWidget.update(ref.read(prefsProvider), ref.read(storeProvider), ref.read(settingsProvider));

  @override
  Widget build(BuildContext context) {
    ref.listen(ledgerProvider, (_, _) {
      _reschedule();
      _updateWidget();
    });
    ref.listen(settingsProvider.select((s) => (s.filipino, s.widgetHidesAmounts)), (_, _) => _updateWidget());
    ref.listen(snoozesProvider, (_, _) => _reschedule());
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
