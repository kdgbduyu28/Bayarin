import 'package:bayarin/logic/insights.dart';
import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

final meralco = Bill(id: 'm', name: 'Meralco', category: BillCategory.electricity, firstDue: DateTime(2026, 1, 27));

Payment pay(DateTime cycle, double amount, {bool skipped = false}) =>
    Payment(id: '$cycle', billId: 'm', cycle: cycle, paidOn: cycle, amount: amount, skipped: skipped);

Statement stmt(DateTime cycle, double amount, int kwh) =>
    Statement(id: 's$cycle', billId: 'm', cycle: cycle, amount: amount, kwh: kwh);

void main() {
  final today = DateTime(2026, 6, 1);

  test('a paid bill well above its last three is called out, with kWh', () {
    final data = AppData(bills: [
      meralco
    ], payments: [
      pay(DateTime(2026, 1, 27), 9000), // older than the last three, ignored
      pay(DateTime(2026, 2, 27), 3000),
      pay(DateTime(2026, 3, 27), 3400),
      pay(DateTime(2026, 4, 27), 3200),
      pay(DateTime(2026, 5, 27), 4160),
    ], statements: [
      stmt(DateTime(2026, 2, 27), 3000, 200),
      stmt(DateTime(2026, 3, 27), 3400, 220),
      stmt(DateTime(2026, 4, 27), 3200, 210),
      stmt(DateTime(2026, 5, 27), 4160, 273),
    ]);
    final changes = billChanges(Ledger(data, today), 2026, 5);
    expect(changes, hasLength(1));
    final c = changes.single;
    expect(c.usual, 3200);
    expect(c.ratio, closeTo(0.30, 0.001));
    expect(c.kwh, 273);
    expect(c.kwhRatio, closeTo(0.30, 0.001));
  });

  test('an unpaid statement counts, and drops show as negative', () {
    final data = AppData(bills: [
      meralco
    ], payments: [
      pay(DateTime(2026, 3, 27), 4000),
      pay(DateTime(2026, 4, 27), 4000),
    ], statements: [
      stmt(DateTime(2026, 5, 27), 3000, 200),
    ]);
    final c = billChanges(Ledger(data, today), 2026, 5).single;
    expect(c.ratio, closeTo(-0.25, 0.001));
    expect(c.usualKwh, isNull);
  });

  test('small changes, skipped cycles and thin history are left out', () {
    AppData with5(double may, {bool skipMay = false}) => AppData(bills: [
          meralco
        ], payments: [
          pay(DateTime(2026, 3, 27), 3000),
          pay(DateTime(2026, 4, 27), 3000),
          pay(DateTime(2026, 5, 27), may, skipped: skipMay),
        ]);
    expect(billChanges(Ledger(with5(3300), today), 2026, 5), isEmpty, reason: '10% is normal');
    expect(billChanges(Ledger(with5(0, skipMay: true), today), 2026, 5), isEmpty);
    expect(billChanges(Ledger(with5(5000), today), 2026, 4), isEmpty, reason: 'one earlier bill is not a pattern');
    // 50% of a tiny bill is still only ₱50.
    final tiny = AppData(bills: [meralco], payments: [pay(DateTime(2026, 3, 27), 100), pay(DateTime(2026, 4, 27), 100), pay(DateTime(2026, 5, 27), 150)]);
    expect(billChanges(Ledger(tiny, today), 2026, 5), isEmpty);
  });

  test('paidWith totals by method, auto-debit and not recorded, biggest first', () {
    final payments = [
      Payment(id: '1', billId: 'm', cycle: DateTime(2026, 5, 1), paidOn: DateTime(2026, 5, 1), amount: 3000, method: PayMethod.gcash),
      Payment(id: '2', billId: 'm', cycle: DateTime(2026, 5, 2), paidOn: DateTime(2026, 5, 2), amount: 1500, method: PayMethod.gcash),
      Payment(id: '3', billId: 'n', cycle: DateTime(2026, 5, 3), paidOn: DateTime(2026, 5, 3), amount: 549, auto: true),
      Payment(id: '4', billId: 'n', cycle: DateTime(2026, 5, 4), paidOn: DateTime(2026, 5, 4), amount: 999, auto: true, method: PayMethod.card),
      Payment(id: '5', billId: 'r', cycle: DateTime(2026, 5, 5), paidOn: DateTime(2026, 5, 5), amount: 12000),
      Payment(id: '6', billId: 'r', cycle: DateTime(2026, 5, 6), paidOn: DateTime(2026, 5, 6), amount: 0, skipped: true, method: PayMethod.cash),
    ];
    expect(paidWith(payments), [
      (method: null, auto: false, total: 12000.0),
      (method: PayMethod.gcash, auto: false, total: 4500.0),
      (method: PayMethod.card, auto: false, total: 999.0),
      (method: null, auto: true, total: 549.0),
    ]);
  });

  test('yearReview totals a year per bill against the year before', () {
    final rent = Bill(id: 'r', name: 'Rent', category: BillCategory.rent, firstDue: DateTime(2025, 1, 5), amount: 12000);
    Payment p(String bill, int y, int m, double a, {bool skipped = false}) =>
        Payment(id: '$bill$y$m', billId: bill, cycle: DateTime(y, m, 5), paidOn: DateTime(y, m, 5), amount: a, skipped: skipped);
    final data = AppData(bills: [meralco, rent], payments: [
      p('r', 2025, 11, 10000),
      p('r', 2025, 12, 10000),
      p('r', 2026, 1, 12000),
      p('r', 2026, 2, 12000),
      p('m', 2026, 1, 3000),
      p('m', 2026, 2, 0, skipped: true),
      p('gone', 2026, 3, 500),
    ]);
    final y = yearReview(data, 2026);
    expect(y.total, 27500);
    expect(y.previous, 20000);
    expect(y.change, closeTo(0.375, 0.0001));
    expect(y.months, 3);
    expect(y.lines.map((l) => (l.bill?.name, l.total)), [('Rent', 24000.0), ('Meralco', 3000.0), (null, 500.0)]);
    expect(y.lines.first.change, closeTo(0.2, 0.0001));
    expect(y.lines[1].previous, isNull);
    expect(yearReview(data, 2025).previous, isNull);
  });
}
