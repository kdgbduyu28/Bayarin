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
}
