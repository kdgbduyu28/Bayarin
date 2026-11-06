import 'package:bayarin/logic/csv.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('payments become CSV rows, oldest first, with kWh and quoting', () {
    final meralco = Bill(id: 'm', name: 'Meralco, bahay', category: BillCategory.electricity, firstDue: DateTime(2026, 1, 27), accountNo: '0123');
    final netflix = Bill(id: 'n', name: 'Netflix', category: BillCategory.subscription, firstDue: DateTime(2026, 1, 12), amount: 549);
    final data = AppData(
      bills: [meralco, netflix],
      payments: [
        Payment(id: '2', billId: 'm', cycle: DateTime(2026, 2, 27), paidOn: DateTime(2026, 2, 25), amount: 3612.5, note: 'via "GCash"', method: PayMethod.gcash),
        Payment(id: '1', billId: 'n', cycle: DateTime(2026, 1, 12), paidOn: DateTime(2026, 1, 12), amount: 549, auto: true),
        Payment(id: '3', billId: 'n', cycle: DateTime(2026, 2, 12), paidOn: DateTime(2026, 2, 1), amount: 0, skipped: true),
        Payment(id: '4', billId: 'gone', cycle: DateTime(2026, 2, 1), paidOn: DateTime(2026, 2, 1), amount: 10),
      ],
      statements: [Statement(id: 's', billId: 'm', cycle: DateTime(2026, 2, 27), amount: 3612.5, kwh: 245)],
    );
    final lines = paymentsCsv(data).split('\r\n');
    expect(lines.first, '\uFEFFDue date,Paid on,Bill,Category,Amount,kWh,Status,Paid with,Account no.,Note');
    expect(lines.sublist(1), [
      '2026-01-12,2026-01-12,Netflix,Subscription,549.00,,Auto-debit,,,',
      '2026-02-12,,Netflix,Subscription,,,Skipped,,,',
      '2026-02-27,2026-02-25,"Meralco, bahay",Electricity,3612.50,245,Paid,GCash,0123,"via ""GCash"""',
      '',
    ]);
  });
}
