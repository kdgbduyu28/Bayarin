import 'dart:convert';

import 'package:bayarin/app.dart';
import 'package:bayarin/models/models.dart';
import 'package:bayarin/services/home_widget.dart';
import 'package:bayarin/services/notifications.dart';
import 'package:bayarin/state/sample_data.dart';
import 'package:bayarin/state/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sample household is built around "today", so pin it: on a day after the 22nd the
/// credit card is overdue too and the Overdue section never clears.
class _FixedToday extends TodayNotifier {
  @override
  DateTime build() => DateTime(2026, 10, 17);
}

Future<ProviderContainer> pumpApp(WidgetTester tester, {Size size = const Size(400, 860)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), todayProvider.overrideWith(_FixedToday.new)]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const BayarinApp()));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUpAll(() async {
    Notifications.enabled = false;
    await initializeDateFormatting();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    router.go('/');
  });

  testWidgets('empty state offers sample data, which fills the home screen', (tester) async {
    final container = await pumpApp(tester);
    expect(find.text('Never miss a bill again'), findsOneWidget);

    await tester.tap(find.text('Try with sample data'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Bills this'), findsOneWidget);
    expect(find.text('PLDT Fiber'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(container.read(storeProvider).bills, hasLength(9));
  });

  testWidgets('marking a bill paid clears it from Overdue', (tester) async {
    final container = await pumpApp(tester);
    container.read(storeProvider.notifier).replaceAll(sampleData(container.read(todayProvider)));
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsOneWidget);

    final pldt = find.ancestor(of: find.text('PLDT Fiber'), matching: find.byType(Card)).first;
    await tester.tap(find.descendant(of: pldt, matching: find.byIcon(Icons.check_circle_outline)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark paid').last);
    await tester.pumpAndSettle();

    expect(find.text('Overdue'), findsNothing);
    expect(find.text('PLDT Fiber paid'), findsOneWidget);
  });

  testWidgets('a payment saved by a reminder button shows up in the open app', (tester) async {
    final container = await pumpApp(tester);
    final store = container.read(storeProvider.notifier);
    store.replaceAll(sampleData(container.read(todayProvider)));
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsOneWidget);

    // What the background isolate leaves on disk.
    final cycle = container.read(ledgerProvider).openCycles().firstWhere((c) => c.bill.name == 'PLDT Fiber');
    final data = container.read(storeProvider);
    final paid = data.copyWith(payments: [
      ...data.payments,
      Payment(id: 'bg', billId: cycle.bill.id, cycle: cycle.cycle, paidOn: DateTime(2026, 10, 17), amount: 1),
    ]);
    await container.read(prefsProvider).setString('bayarin.data.v1', jsonEncode(paid.toJson()));
    await store.reload();
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsNothing);
  });

  testWidgets('adding a bill from a preset', (tester) async {
    final container = await pumpApp(tester);
    container.read(storeProvider.notifier).replaceAll(sampleData(container.read(todayProvider)));
    await tester.pumpAndSettle();

    router.push('/bill/new');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Converge'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '1500');
    await tester.scrollUntilVisible(find.widgetWithText(FilledButton, 'Save'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final converge = container.read(storeProvider).bills.where((b) => b.name == 'Converge').toList();
    expect(converge, hasLength(1));
    expect(converge.single.amount, 1500);
    expect(find.text('Never miss a bill again'), findsNothing);
  });

  testWidgets('a monthly budget shows on the home card and turns into a warning when over', (tester) async {
    final container = await pumpApp(tester);
    container.read(storeProvider.notifier).replaceAll(sampleData(container.read(todayProvider)));
    container.read(settingsProvider.notifier).update((s) => s.copyWith(monthlyBudget: () => 100000));
    await tester.pumpAndSettle();
    expect(find.textContaining('under your ₱100,000 budget'), findsOneWidget);

    container.read(settingsProvider.notifier).update((s) => s.copyWith(monthlyBudget: () => 1000));
    await tester.pumpAndSettle();
    expect(find.textContaining('over your ₱1,000 budget'), findsOneWidget);

    container.read(settingsProvider.notifier).update((s) => s.copyWith(monthlyBudget: () => null));
    await tester.pumpAndSettle();
    expect(find.textContaining('budget'), findsNothing);
  });

  testWidgets('the home-screen widget snapshot follows the bills and the hide-amounts setting', (tester) async {
    final container = await pumpApp(tester);
    String snapshot() => container.read(prefsProvider).getString(HomeWidget.snapshotKey)!;
    expect(snapshot(), contains('No bills yet'));

    container.read(storeProvider.notifier).replaceAll(sampleData(DateTime.now()));
    await tester.pumpAndSettle();
    expect(snapshot(), contains('₱'));

    router.push('/settings');
    await tester.pumpAndSettle();
    final hide = find.text('Hide amounts on the widget');
    await tester.scrollUntilVisible(hide, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(hide);
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).widgetHidesAmounts, isTrue);
    expect(Settings.fromJson(container.read(settingsProvider).toJson()).widgetHidesAmounts, isTrue);
    expect(snapshot(), isNot(contains('₱')));
  });

  testWidgets('Filipino and the wide layout', (tester) async {
    final container = await pumpApp(tester, size: const Size(1200, 800));
    container.read(storeProvider.notifier).replaceAll(sampleData(container.read(todayProvider)));
    container.read(settingsProvider.notifier).update((s) => s.copyWith(filipino: true));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Lampas na sa due'), findsOneWidget);
    expect(find.text('Kasaysayan'), findsOneWidget);
  });
}
