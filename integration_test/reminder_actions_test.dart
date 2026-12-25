import 'dart:convert';

import 'package:bayarin/app.dart';
import 'package:bayarin/logic/reminders.dart';
import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/models/models.dart';
import 'package:bayarin/services/home_widget.dart';
import 'package:bayarin/services/notifications.dart';
import 'package:bayarin/services/reminder_actions.dart';
import 'package:bayarin/state/store.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs on a real Android, with the real notifications plugin and storage. The
/// one thing it does not do is press the button in the notification shade: it
/// calls the handler the plugin would call. The home-screen widget is drawn by
/// its real native code, but not placed on a launcher.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final today = dateOnly(DateTime.now());
  final due = DateTime(today.year, today.month, today.day + 5);
  final bill = Bill(id: 'pldt', name: 'PLDT', category: BillCategory.internet, firstDue: due, amount: 1000);
  final target = ReminderTarget(bill.id, due, ReminderKind.headsUp);
  final tap = NotificationResponse(
    notificationResponseType: NotificationResponseType.selectedNotificationAction,
    id: target.id,
    actionId: markPaidAction,
    payload: ReminderPayload(at: today, target: target).encode(),
  );

  late SharedPreferences prefs;

  setUp(() async {
    await initializeDateFormatting();
    prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString('bayarin.data.v1', jsonEncode(AppData(bills: [bill]).toJson()));
    // Already asked, so no permission dialog covers the app.
    await prefs.setString('bayarin.settings.v1', jsonEncode(const Settings(askedNotifications: true).toJson()));
    await Notifications.init();
  });

  List<Payment> savedPayments() =>
      AppData.fromJson(jsonDecode(prefs.getString('bayarin.data.v1')!) as Map<String, dynamic>).payments;

  Future<Set<DateTime>> pendingCycles() async => {
        for (final p in await Notifications.pending())
          if (ReminderPayload.tryParse(p.payload)?.target case final t?) t.cycle,
      };

  Future<void> waitFor(WidgetTester tester, Future<bool> Function() done, String what) async {
    for (var i = 0; i < 100; i++) {
      if (await done()) return;
      await tester.pump(const Duration(milliseconds: 100));
    }
    fail('Timed out waiting for $what');
  }

  testWidgets('Mark paid with the app closed', (tester) async {
    final ledger = Ledger(AppData(bills: [bill]), today);
    await Notifications.reschedule(ledger, const Settings(), const []);
    expect(await pendingCycles(), {due});

    onReminderAction(tap);

    // The reminders left are all for the next cycle.
    final next = occurrence(bill, 1);
    await waitFor(tester, () async {
      final cycles = await pendingCycles();
      return cycles.length == 1 && cycles.single == next;
    }, 'the reminders to move on to $next');
    // A second tap changes nothing.
    await handleReminderAction(tap);
    expect(await pendingCycles(), {next});
    expect(savedPayments(), hasLength(1));
    expect(savedPayments().single.cycle, due);
    expect(savedPayments().single.amount, 1000);
    expect(await HomeWidget.render(width: 320, height: 300), contains('All paid'));
  });

  testWidgets('the home-screen widget draws what was saved', (tester) async {
    Future<List<String>> draw(List<Bill> bills, {bool hide = false, int width = 320, int height = 300}) async {
      await HomeWidget.update(prefs, AppData(bills: bills), Settings(widgetHidesAmounts: hide));
      return HomeWidget.render(width: width, height: height);
    }

    // Nothing saved yet.
    expect(await HomeWidget.render(width: 320, height: 300), contains('Open Bayarin to see what is due'));

    expect(await draw([bill]), containsAll(['Due this week', '₱1,000', '1 bill', 'PLDT', '₱1,000.00']));
    final hidden = await draw([bill], hide: true);
    expect(hidden, contains('PLDT'));
    expect(hidden.join(), isNot(contains('₱')));

    // A small one puts the amount under the name; the smallest has only the total.
    expect(await draw([bill], width: 150, height: 220), contains(startsWith('₱1,000.00 · ')));
    expect(await draw([bill], width: 110, height: 110), contains('₱1,000'));

    final many = [
      for (var i = 0; i < 12; i++) Bill(id: 'b$i', name: 'Bill $i', category: BillCategory.other, firstDue: due, amount: 100),
    ];
    expect(await draw(many), contains(matches(r'^\+\d+ more$')));
  });

  testWidgets('Mark paid with the app open updates the screen, with Undo', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs)],
      child: const BayarinApp(),
    ));
    await waitFor(tester, () async => (await pendingCycles()).contains(due), 'the reminders to be scheduled');

    onReminderAction(tap);
    await waitFor(tester, () async => find.text('PLDT paid').evaluate().isNotEmpty, 'the confirmation');
    expect(savedPayments(), hasLength(1));

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Undo'));
    await waitFor(tester, () async => savedPayments().isEmpty, 'the payment to be undone');
    await waitFor(tester, () async => (await pendingCycles()).contains(due), 'its reminders to come back');
  });
}
