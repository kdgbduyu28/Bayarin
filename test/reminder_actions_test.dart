import 'dart:convert';

import 'package:bayarin/logic/reminders.dart';
import 'package:bayarin/logic/widget_snapshot.dart';
import 'package:bayarin/models/models.dart';
import 'package:bayarin/services/home_widget.dart';
import 'package:bayarin/services/notifications.dart';
import 'package:bayarin/services/reminder_actions.dart';
import 'package:bayarin/state/store.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _dataKey = 'bayarin.data.v1';
final _today = DateTime(2026, 11, 10);
final _cycle = DateTime(2026, 11, 10);

class _FixedToday extends TodayNotifier {
  @override
  DateTime build() => _today;

  @override
  void refresh() {}
}

Bill _bill({double? amount = 1000, int every = 1}) => Bill(
      id: 'pldt',
      name: 'PLDT',
      category: BillCategory.internet,
      firstDue: _cycle,
      everyMonths: every,
      amount: amount,
    );

String _payload([ReminderKind kind = ReminderKind.dueDay]) =>
    ReminderPayload(at: DateTime(2026, 11, 10, 9), target: ReminderTarget('pldt', _cycle, kind)).encode();

Future<ProviderContainer> _open(AppData data) async {
  SharedPreferences.setMockInitialValues({_dataKey: jsonEncode(data.toJson())});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
      overrides: [prefsProvider.overrideWithValue(prefs), todayProvider.overrideWith(_FixedToday.new)]);
  addTearDown(container.dispose);
  return container;
}

AppData _saved(SharedPreferences prefs) =>
    AppData.fromJson(jsonDecode(prefs.getString(_dataKey)!) as Map<String, dynamic>);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => Notifications.enabled = false);

  test('Mark paid records the payment and a recurring bill rolls to the next due date', () async {
    final c = await _open(AppData(bills: [_bill()], payments: [
      Payment(
          id: 'old', billId: 'pldt', cycle: DateTime(2026, 10, 10), paidOn: DateTime(2026, 10, 9), amount: 900, method: PayMethod.gcash),
    ]));
    final result = await performReminderAction(c, markPaidAction, _payload());

    expect(result!.outcome, ReminderOutcome.paid);
    final paid = _saved(c.read(prefsProvider)).payments.last;
    expect((paid.cycle, paid.paidOn, paid.amount, paid.method), (_cycle, _today, 1000, PayMethod.gcash));
    final ledger = c.read(ledgerProvider);
    expect(ledger.nextOpen(ledger.data.bills.single)!.cycle, DateTime(2026, 12, 10));
    final plan = reminderPlan(ledger, hour: 9, filipino: false, now: DateTime(2026, 11, 10, 10));
    expect(plan.map((r) => r.target!.cycle).toSet(), {DateTime(2026, 12, 10)});

    // The in-app Undo.
    c.read(storeProvider.notifier).deletePayment(result.payment!.id);
    expect(c.read(ledgerProvider).nextOpen(_bill())!.cycle, _cycle);
  });

  test('a one-time bill is settled', () async {
    final c = await _open(AppData(bills: [_bill(every: 0)]));
    await performReminderAction(c, markPaidAction, _payload());
    expect(c.read(ledgerProvider).nextOpen(_bill(every: 0)), isNull);
  });

  test('a double tap pays once', () async {
    final c = await _open(AppData(bills: [_bill()]));
    final results = await Future.wait([
      performReminderAction(c, markPaidAction, _payload()),
      performReminderAction(c, markPaidAction, _payload()),
    ]);
    expect(results.map((r) => r!.outcome), [ReminderOutcome.paid, ReminderOutcome.alreadyPaid]);
    expect(_saved(c.read(prefsProvider)).payments, hasLength(1));
  });

  test('deleted, rescheduled and already paid bills are left alone', () async {
    final moved = _bill().copyWith(firstDue: DateTime(2026, 11, 15));
    final skipped = Payment(id: 's', billId: 'pldt', cycle: _cycle, paidOn: _today, amount: 0, skipped: true);
    for (final (data, outcome) in [
      (const AppData(), ReminderOutcome.gone),
      (AppData(bills: [moved]), ReminderOutcome.gone),
      (AppData(bills: [_bill()], payments: [skipped]), ReminderOutcome.alreadyPaid),
    ]) {
      final c = await _open(data);
      final before = c.read(prefsProvider).getString(_dataKey);
      for (final action in [markPaidAction, snoozeAction]) {
        expect((await performReminderAction(c, action, _payload()))!.outcome, outcome);
      }
      expect(c.read(prefsProvider).getString(_dataKey), before);
      expect(c.read(snoozesProvider), isEmpty);
    }
  });

  test('the amount comes from the bill as it is now, and an unknown one is not guessed', () async {
    final edited = await _open(AppData(bills: [_bill(amount: 1200)]));
    expect((await performReminderAction(edited, markPaidAction, _payload()))!.payment!.amount, 1200);

    final unknown = await _open(AppData(bills: [_bill(amount: null)]));
    expect((await performReminderAction(unknown, markPaidAction, _payload()))!.outcome, ReminderOutcome.needsAmount);
    expect(unknown.read(storeProvider).payments, isEmpty);

    // An average of past payments is still a guess, so it is never recorded as paid.
    final guessed = await _open(AppData(bills: [_bill(amount: null)], payments: [
      Payment(
          id: 'old', billId: 'pldt', cycle: DateTime(2026, 10, 10), paidOn: DateTime(2026, 10, 9), amount: 900, method: PayMethod.gcash),
    ]));
    expect((await performReminderAction(guessed, markPaidAction, _payload()))!.outcome, ReminderOutcome.needsAmount);
    expect(guessed.read(storeProvider).payments, hasLength(1));
  });

  test('Remind me tomorrow moves only that reminder, once', () async {
    final c = await _open(AppData(bills: [_bill()]));
    for (var i = 0; i < 2; i++) {
      final r = await performReminderAction(c, snoozeAction, _payload(ReminderKind.headsUp));
      expect(r!.outcome, ReminderOutcome.snoozed);
    }
    final snooze = c.read(snoozesProvider).single;
    expect((snooze.target.kind, snooze.day), (ReminderKind.headsUp, DateTime(2026, 11, 11)));
    expect(c.read(storeProvider).payments, isEmpty);
  });

  test('confirmations never say the amount', () async {
    final c = await _open(AppData(bills: [_bill()]));
    final result = await performReminderAction(c, markPaidAction, _payload());
    expect(result!.message(const Tr(false)), 'PLDT paid');
    expect(result.message(const Tr(true)), 'Bayad na ang PLDT');
  });

  test('unreadable payloads and unknown buttons do nothing', () async {
    final c = await _open(AppData(bills: [_bill()]));
    expect(await performReminderAction(c, markPaidAction, 'junk'), isNull);
    expect(await performReminderAction(c, 'other', _payload()), isNull);
    expect(c.read(storeProvider).payments, isEmpty);
  });

  test('the notification handler works with no app running', () async {
    final today = dateOnly(DateTime.now());
    final bill = _bill().copyWith(firstDue: today);
    SharedPreferences.setMockInitialValues({_dataKey: jsonEncode(AppData(bills: [bill]).toJson())});
    final payload = ReminderPayload(at: today, target: ReminderTarget('pldt', today, ReminderKind.dueDay)).encode();
    final response = NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotificationAction,
      actionId: markPaidAction,
      payload: payload,
    );
    await handleReminderAction(response);
    await handleReminderAction(response);
    final prefs = await SharedPreferences.getInstance();
    expect(_saved(prefs).payments.single.cycle, today);
    // The home-screen widget hears about it too.
    final widget = jsonDecode(prefs.getString(HomeWidget.snapshotKey)!) as Map<String, dynamic>;
    expect(((widget['days'] as Map)[isoDate(manilaDate(DateTime.now()))] as Map)['headline'], 'All paid');
  });
}
