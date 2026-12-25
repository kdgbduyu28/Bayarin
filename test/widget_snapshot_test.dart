import 'dart:convert';

import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/logic/widget_snapshot.dart';
import 'package:bayarin/models/models.dart';
import 'package:bayarin/state/sample_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 11, 10);

  Bill bill(String id, DateTime due, {double? amount = 1000, int every = 0, bool auto = false}) => Bill(
        id: id,
        name: id,
        category: BillCategory.other,
        firstDue: due,
        everyMonths: every,
        amount: amount,
        autoDebit: auto,
      );

  Payment paid(String id, DateTime cycle, double amount) =>
      Payment(id: 'p-$id-$cycle', billId: id, cycle: cycle, paidOn: cycle, amount: amount);

  Map<String, dynamic> snapshot(AppData data, {bool filipino = false, bool hide = false}) =>
      widgetSnapshot(data, today, filipino: filipino, hideAmounts: hide);

  Map<String, dynamic> dayOf(Map<String, dynamic> s, DateTime day) =>
      (s['days'] as Map<String, dynamic>)[isoDate(day)] as Map<String, dynamic>;

  List<Map<String, dynamic>> rows(Map<String, dynamic> day) => (day['rows'] as List).cast<Map<String, dynamic>>();

  test('Manila is a day ahead of UTC from 4pm', () {
    expect(manilaDate(DateTime.utc(2026, 11, 10, 15, 59)), DateTime(2026, 11, 10));
    expect(manilaDate(DateTime.utc(2026, 11, 10, 16)), DateTime(2026, 11, 11));
    expect(manilaDate(DateTime.utc(2026, 12, 31, 16)), DateTime(2027, 1, 1));
  });

  test('overdue and due within 7 days, soonest first, with the total', () {
    final day = dayOf(
        snapshot(AppData(bills: [
          bill('Later', DateTime(2026, 11, 18)),
          bill('Edge', DateTime(2026, 11, 17), amount: 1699.5),
          bill('Now', today, amount: 200),
          bill('Late', DateTime(2026, 11, 8), amount: 3000),
        ])),
        today);
    expect(rows(day).map((r) => (r['bill'], r['due'], r['late'], r['amount'])), [
      ('Late', '2 days late', true, '₱3,000.00'),
      ('Now', 'Due today', false, '₱200.00'),
      ('Edge', 'In 7 days', false, '₱1,699.50'),
    ]);
    expect(day['title'], 'Due this week');
    expect(day['headline'], '₱4,900');
    expect(day['detail'], '3 bills · 1 overdue');
    expect(day['say'], 'Bayarin. Due this week. ₱4,900. 3 bills, 1 overdue');
    expect(rows(day).first['say'], 'Late, 2 days late, ₱3,000.00');
  });

  test('estimates are marked, and unknown amounts are counted but not added', () {
    final data = AppData(bills: [
      bill('Meralco', DateTime(2026, 10, 12), amount: null, every: 1),
      bill('Water', DateTime(2026, 11, 13), amount: null),
    ], payments: [
      paid('Meralco', DateTime(2026, 10, 12), 3420),
    ]);
    final day = dayOf(snapshot(data), today);
    expect(rows(day).map((r) => r['amount']), ['~₱3,420', null]);
    expect(rows(day).first['say'], 'Meralco, In 2 days, about ₱3,420, estimate');
    expect(day['headline'], '~₱3,420');
    expect(day['detail'], '2 bills · 1 with no amount yet');

    // Once the real bill is in, it is no longer an estimate.
    final arrived = data.copyWith(statements: [
      Statement(id: 's', billId: 'Meralco', cycle: DateTime(2026, 11, 12), amount: 4210, dueDate: DateTime(2026, 11, 14)),
    ]);
    final row = rows(dayOf(snapshot(arrived), today)).last;
    expect((row['bill'], row['due'], row['amount']), ('Meralco', 'In 4 days', '₱4,210.00'));
  });

  test('all amounts unknown shows the number of bills instead of a total', () {
    final day = dayOf(snapshot(AppData(bills: [bill('Water', today, amount: null)])), today);
    expect((day['headline'], day['detail']), ('1 bill', '1 with no amount yet'));
  });

  test('all paid, and no bills yet', () {
    final done = AppData(bills: [bill('PLDT', today)], payments: [paid('PLDT', today, 1000)]);
    final day = dayOf(snapshot(done), today);
    expect((day['headline'], day['detail'], day['count']), ('All paid', 'Nothing due in the next 7 days', 0));
    expect(rows(day), isEmpty);
    expect(dayOf(snapshot(const AppData()), today)['headline'], 'No bills yet');
    // An archived bill is not one to pay.
    final archived = AppData(bills: [bill('Old', today).copyWith(archived: true)]);
    expect(dayOf(snapshot(archived), today)['headline'], 'No bills yet');
  });

  test('hiding amounts leaves none in the snapshot', () {
    final data = AppData(bills: [bill('PLDT', today, amount: 1699), bill('Water', today, amount: null)]);
    final s = snapshot(data, hide: true);
    expect(jsonEncode(s), isNot(contains('₱')));
    expect(jsonEncode(s), isNot(contains('1699')));
    final day = dayOf(s, today);
    expect((day['headline'], day['detail']), ('2 bills', ''));
    expect(day['say'], 'Bayarin. Due this week. 2 bills');
  });

  test('Filipino', () {
    final s = snapshot(AppData(bills: [bill('PLDT', DateTime(2026, 11, 9)), bill('Upa', DateTime(2026, 11, 11))]), filipino: true);
    final day = dayOf(s, today);
    expect(day['title'], 'Due ngayong linggo');
    expect(day['detail'], '2 bill · 1 lampas na');
    expect(rows(day).map((r) => r['due']), ['Lampas kahapon', 'Due bukas']);
    expect(s['more'], '+{n} pa');
    expect(dayOf(snapshot(const AppData(renewals: []), filipino: true), today)['headline'], 'Wala pang bill');
  });

  test('later days are worked out ahead', () {
    final s = snapshot(AppData(bills: [
      bill('PLDT', DateTime(2026, 11, 20)),
      bill('Netflix', DateTime(2026, 11, 12), auto: true, every: 1),
    ]));
    expect(s['days'] as Map, hasLength(widgetDays));
    List<Object?> on(int d) => [for (final r in rows(dayOf(s, DateTime(2026, 11, d)))) '${r['bill']}: ${r['due']}'];
    expect(on(12), ['Netflix: Due today · Auto-debit']);
    // Auto-debited, so gone rather than overdue.
    expect(on(13), ['PLDT: In 7 days']);
    expect(on(21), ['PLDT: 1 day late']);
    // The next cycle comes up in turn.
    expect([for (final r in rows(dayOf(s, DateTime(2026, 12, 5)))) r['bill']], ['PLDT', 'Netflix']);
  });

  test('rows are capped, the count is not', () {
    final day = dayOf(snapshot(AppData(bills: [for (var i = 0; i < 12; i++) bill('b$i', today)])), today);
    expect(rows(day), hasLength(8));
    expect(day['count'], 12);
    expect(day['headline'], '₱12,000');
  });

  test('agrees with the home screen lists', () {
    for (final date in [DateTime(2026, 10, 17), DateTime(2026, 11, 28), DateTime(2027, 2, 4)]) {
      var data = sampleData(date);
      data = data.copyWith(payments: [...data.payments, ...autoDebitPayments(data, date, () => 'auto')]);
      final open = Ledger(data, date).openCycles();
      final behind = {for (final c in open) if (c.due.isBefore(date)) c.bill.id};
      final expected = {
        for (final c in open)
          if (c.due.isBefore(date) || (!behind.contains(c.bill.id) && daysBetween(date, c.due) <= 7)) '${c.bill.id} ${c.due}',
      };
      final s = widgetSnapshot(data, date, filipino: false, hideAmounts: false);
      expect(dayOf(s, date)['count'], expected.length);
      expect({for (final r in rows(dayOf(s, date))) r['bill']}, {for (final e in expected) e.split(' ').first});
    }
  });
}
