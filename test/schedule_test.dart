import 'package:bayarin/logic/ics.dart';
import 'package:bayarin/logic/lto.dart';
import 'package:bayarin/logic/power.dart';
import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

Bill bill({String id = 'b', DateTime? first, int every = 1, double? amount = 1000, bool auto = false}) => Bill(
      id: id,
      name: 'Test',
      category: BillCategory.other,
      firstDue: first ?? DateTime(2026, 1, 31),
      everyMonths: every,
      amount: amount,
      autoDebit: auto,
    );

Payment pay(String billId, DateTime cycle, double amount) =>
    Payment(id: '$billId$cycle', billId: billId, cycle: cycle, paidOn: cycle, amount: amount);

void main() {
  group('occurrence', () {
    test('clamps the 31st to short months', () {
      final b = bill();
      expect(occurrence(b, 1), DateTime(2026, 2, 28));
      expect(occurrence(b, 2), DateTime(2026, 3, 31));
      expect(occurrence(b, 3), DateTime(2026, 4, 30));
    });

    test('quarterly across the year end', () {
      final b = bill(first: DateTime(2026, 11, 15), every: 3);
      expect(occurrence(b, 1), DateTime(2027, 2, 15));
    });

    test('nearestCycle files a late printed due date under its cycle', () {
      final b = bill(first: DateTime(2026, 1, 25));
      expect(nearestCycle(b, DateTime(2026, 10, 27)), DateTime(2026, 10, 25));
      expect(nearestCycle(b, DateTime(2026, 11, 2)), DateTime(2026, 10, 25));
    });
  });

  group('Ledger', () {
    final today = DateTime(2026, 10, 17);

    test('lists every overdue cycle plus the next one', () {
      final b = bill(first: DateTime(2026, 8, 10));
      final data = AppData(bills: [b], payments: [pay('b', DateTime(2026, 8, 10), 1000)]);
      final open = Ledger(data, today).openCycles().map((c) => c.cycle).toList();
      expect(open, [DateTime(2026, 9, 10), DateTime(2026, 10, 10), DateTime(2026, 11, 10)]);
    });

    test('a paid one-time bill has nothing open', () {
      final b = bill(first: DateTime(2026, 10, 1), every: 0);
      final data = AppData(bills: [b], payments: [pay('b', DateTime(2026, 10, 1), 1000)]);
      expect(Ledger(data, today).openCycles(), isEmpty);
      expect(Ledger(data, today).nextOpen(b), isNull);
    });

    test('a variable bill uses its statement, else the recent average', () {
      final b = bill(first: DateTime(2026, 7, 20), amount: null);
      final data = AppData(
        bills: [b],
        payments: [
          pay('b', DateTime(2026, 7, 20), 2000),
          pay('b', DateTime(2026, 8, 20), 2500),
          pay('b', DateTime(2026, 9, 20), 3000),
        ],
        statements: [
          Statement(id: 's', billId: 'b', cycle: DateTime(2026, 11, 20), amount: 3100, dueDate: DateTime(2026, 11, 23)),
        ],
      );
      final l = Ledger(data, today);
      final oct = l.cycleOf(b, DateTime(2026, 10, 20));
      expect(oct.amount, 2500);
      expect(oct.isEstimate, isTrue);
      final nov = l.cycleOf(b, DateTime(2026, 11, 20));
      expect(nov.amount, 3100);
      expect(nov.due, DateTime(2026, 11, 23));
      expect(nov.isEstimate, isFalse);
    });

    test('month summary splits paid and unpaid', () {
      final a = bill(id: 'a', first: DateTime(2026, 10, 5), amount: 500);
      final b = bill(id: 'b', first: DateTime(2026, 10, 25), amount: 1200);
      final c = bill(id: 'c', first: DateTime(2026, 10, 28), amount: null);
      final data = AppData(bills: [a, b, c], payments: [pay('a', DateTime(2026, 10, 5), 500)]);
      final s = Ledger(data, today).month(2026, 10);
      expect(s.paid, 500);
      expect(s.unpaid, 1200);
      expect(s.unknownCount, 1);
    });

    test('auto-debit bills get recorded once due', () {
      final b = bill(first: DateTime(2026, 9, 15), auto: true, amount: 799);
      var n = 0;
      final p = autoDebitPayments(AppData(bills: [b]), today, () => '${n++}');
      expect(p.map((x) => x.cycle), [DateTime(2026, 9, 15), DateTime(2026, 10, 15)]);
      expect(p.every((x) => x.auto && x.amount == 799), isTrue);
    });
  });

  group('LTO schedule', () {
    test('last digit is the month, second to last the week', () {
      expect(ltoDeadline('ABC 1234', 2026), DateTime(2026, 4, 7));
      expect(ltoDeadline('NBC 1210', 2026), DateTime(2026, 10, 7));
      expect(ltoDeadline('XYZ 905', 2026), DateTime(2026, 5, 31));
      expect(ltoDeadline('NO PLATE', 2026), isNull);
    });

    test('next deadline rolls to next year once passed', () {
      expect(nextLtoDeadline('ABC 1234', DateTime(2026, 10, 17)), DateTime(2027, 4, 7));
    });
  });

  group('Meralco estimate', () {
    final m = MeralcoMonth.fromJson({
      'month': '2026-09',
      'regular': [
        [100, 1486.29],
        [200, 2948.48],
        [300, 4400.0],
      ],
    });

    test('interpolates between published points', () {
      expect(m.estimate(150), closeTo(2217.385, 0.01));
      expect(m.estimate(200), closeTo(2948.48, 0.001));
    });

    test('extends past both ends', () {
      expect(m.estimate(50), closeTo(743.145, 0.01));
      expect(m.estimate(400), closeTo(4400 + 1451.52, 0.01));
    });
  });

  test('ics bill repeats and handles the 31st', () {
    final ics = IcsBuilder(reminderHour: 9, now: DateTime.utc(2026, 10, 17))
      ..addBill(bill())
      ..addRenewal(Renewal(id: 'r', kind: RenewalKind.passport, name: 'Passport', expiresOn: DateTime(2027, 3, 1)));
    final out = ics.build();
    expect(out, contains('RRULE:FREQ=MONTHLY;INTERVAL=1;BYMONTHDAY=28,29,30,31;BYSETPOS=-1'));
    expect(out, contains('DTSTART;VALUE=DATE:20260131'));
    expect(out, contains('TRIGGER:-PT63H')); // 3 days before, 9 AM
    expect(out, contains('TRIGGER:PT9H')); // due day, 9 AM
    expect(out, contains('SUMMARY:Expires: Passport'));
    expect(out.split('\r\n').every((l) => l.length <= 75), isTrue);
  });
}
