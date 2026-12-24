import 'package:bayarin/logic/reminders.dart';
import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 11, 2);
  final now = DateTime(2026, 11, 2, 8);

  Bill bill(String id, {bool auto = false, int remind = 3}) => Bill(
        id: id,
        name: id,
        category: BillCategory.other,
        firstDue: DateTime(2026, 10, 10),
        amount: 1000,
        autoDebit: auto,
        remindDaysBefore: remind,
      );

  test('a bill gets a heads-up, a due-day and a still-unpaid reminder', () {
    final data = AppData(bills: [bill('PLDT')], payments: [
      Payment(id: 'p', billId: 'PLDT', cycle: DateTime(2026, 10, 10), paidOn: DateTime(2026, 10, 9), amount: 1000),
    ]);
    final plan = reminderPlan(Ledger(data, today), hour: 9, filipino: false, now: now);
    expect(plan.map((r) => r.at), [DateTime(2026, 11, 7, 9), DateTime(2026, 11, 10, 9), DateTime(2026, 11, 11, 9)]);
    expect(plan.first.body, 'is due in 3 days (₱1000.00)');
    expect(plan.last.body, startsWith('Still unpaid?'));
  });

  test('auto-debit gets no still-unpaid reminder, and past times are dropped', () {
    final paid = AppData(bills: [bill('Globe', auto: true, remind: 0)], payments: [
      Payment(id: 'p', billId: 'Globe', cycle: DateTime(2026, 10, 10), paidOn: DateTime(2026, 10, 10), amount: 1000, auto: true),
    ]);
    final next = reminderPlan(Ledger(paid, today), hour: 9, filipino: true, now: now);
    expect(next.map((r) => r.body), ['ay ide-debit ngayon (₱1000.00)']);

    // Due yesterday: the due-day reminder is past, the still-unpaid one is not.
    final late = reminderPlan(Ledger(AppData(bills: [bill('PLDT')]), DateTime(2026, 10, 10)), hour: 9, filipino: false, now: DateTime(2026, 10, 10, 12));
    expect(late.map((r) => r.at), [DateTime(2026, 10, 11, 9)]);
  });

  test('renewals remind at their window, 30 and 7 days, and on the day', () {
    final data = AppData(renewals: [
      Renewal(id: 'r', kind: RenewalKind.passport, name: 'Passport', expiresOn: DateTime(2027, 3, 1), remindDaysBefore: 60),
    ]);
    final plan = reminderPlan(Ledger(data, today), hour: 8, filipino: false, now: now);
    expect(plan.map((r) => r.at), [
      DateTime(2026, 12, 31, 8),
      DateTime(2027, 1, 30, 8),
      DateTime(2027, 2, 22, 8),
      DateTime(2027, 3, 1, 8),
    ]);
  });

  group('reminder buttons', () {
    final cycle = DateTime(2026, 11, 10);
    ReminderTarget target(ReminderKind k, [String id = 'PLDT']) => ReminderTarget(id, cycle, k);
    Payment paid(DateTime c) => Payment(id: 'p$c', billId: 'PLDT', cycle: c, paidOn: c, amount: 1000);
    final october = paid(DateTime(2026, 10, 10));
    List<Reminder> planOn(DateTime now, AppData data, List<Snooze> snoozes, {int hour = 9, bool filipino = false}) =>
        reminderPlan(Ledger(data, now), hour: hour, filipino: filipino, now: now, snoozes: snoozes);

    test('bill reminders carry their cycle, and ids are stable and distinct', () {
      final data = AppData(bills: [bill('PLDT')], payments: [october]);
      final plan = planOn(now, data, const []);
      expect(plan.map((r) => r.target), [for (final k in ReminderKind.values) target(k)]);
      expect(plan.map((r) => r.id).toSet(), hasLength(3));
      expect(plan.every((r) => r.canMarkPaid && r.id >= 100), isTrue);
      expect(ReminderPayload.tryParse(plan.first.payload.encode())!.target, plan.first.target);
      expect(ReminderPayload.tryParse(plan.first.payload.encode())!.at, plan.first.at);
      expect(liveReminderIds(Ledger(data, today)), containsAll(plan.map((r) => r.id)));
      expect(ReminderPayload.tryParse(null), isNull);
      expect(ReminderPayload.tryParse('old'), isNull);
    });

    test('no Mark paid while the amount is unknown', () {
      final varies = bill('PLDT').copyWith(amount: () => null);
      expect(planOn(now, AppData(bills: [varies]), const []).any((r) => r.canMarkPaid), isFalse);
      // An average of past payments is still a guess.
      expect(planOn(now, AppData(bills: [varies], payments: [october]), const []).any((r) => r.canMarkPaid), isFalse);
    });

    test('a snoozed reminder comes back at the reminder hour with fresh text', () {
      final data = AppData(bills: [bill('PLDT')], payments: [october]);
      final snooze = [Snooze(target(ReminderKind.headsUp), DateTime(2026, 11, 8))];
      final plan = planOn(DateTime(2026, 11, 7, 10), data, snooze, hour: 18);
      expect(plan.map((r) => r.at), [DateTime(2026, 11, 8, 18), DateTime(2026, 11, 10, 18), DateTime(2026, 11, 11, 18)]);
      expect(plan.first.body, 'is due in 2 days (₱1000.00)');
      expect(plan.first.id, target(ReminderKind.headsUp).id);
    });

    test('a snoozed overdue reminder still comes back', () {
      final data = AppData(bills: [bill('PLDT')], payments: [october]);
      final plan = planOn(DateTime(2026, 11, 11, 10), data, [Snooze(target(ReminderKind.unpaid), DateTime(2026, 11, 12))]);
      expect(plan.first.at, DateTime(2026, 11, 12, 9));
      expect(plan.first.body, contains('due 2 days ago'));
    });

    test('a snooze is dropped once covered, paid, deleted or past', () {
      final data = AppData(bills: [bill('PLDT')], payments: [october]);
      final dayBefore = [Snooze(target(ReminderKind.headsUp), cycle)];
      expect(planOn(DateTime(2026, 11, 9, 10), data, dayBefore), hasLength(2));
      final snooze = [Snooze(target(ReminderKind.headsUp), DateTime(2026, 11, 8))];
      final at = DateTime(2026, 11, 7, 10);
      final afterPaying = planOn(at, AppData(bills: [bill('PLDT')], payments: [october, paid(cycle)]), snooze);
      expect(afterPaying.every((r) => r.target!.cycle == DateTime(2026, 12, 10)), isTrue);
      expect(planOn(at, const AppData(), snooze), isEmpty);
      expect(planOn(DateTime(2026, 11, 8, 10), data, snooze), hasLength(2));
    });

    test('resolveReminder says why a cycle can no longer be acted on', () {
      final t = target(ReminderKind.dueDay);
      ReminderOutcome? blocked(AppData d) => resolveReminder(Ledger(d, today), t).blocked;
      expect(blocked(AppData(bills: [bill('PLDT')])), isNull);
      expect(blocked(const AppData()), ReminderOutcome.gone);
      expect(blocked(AppData(bills: [bill('PLDT').copyWith(archived: true)])), ReminderOutcome.gone);
      expect(blocked(AppData(bills: [bill('PLDT').copyWith(firstDue: DateTime(2026, 10, 15))])), ReminderOutcome.gone);
      expect(blocked(AppData(bills: [bill('PLDT')], payments: [paid(cycle)])), ReminderOutcome.alreadyPaid);
    });
  });
}
