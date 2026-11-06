import 'package:bayarin/logic/calendar.dart';
import 'package:bayarin/logic/schedule.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 11, 6);
  final meralco = Bill(id: 'm', name: 'Meralco', category: BillCategory.electricity, firstDue: DateTime(2026, 1, 27));
  final rent = Bill(id: 'r', name: 'Rent', category: BillCategory.rent, firstDue: DateTime(2026, 1, 31), amount: 12000);
  final old = Bill(id: 'o', name: 'Old gym', category: BillCategory.other, firstDue: DateTime(2026, 1, 5), amount: 1500, archived: true);

  test('bills land on their due day, moved by a printed due date', () {
    final data = AppData(
      bills: [meralco, rent, old],
      statements: [
        // October's Meralco bill printed a November 2 due date.
        Statement(id: 's', billId: 'm', cycle: DateTime(2026, 10, 27), amount: 3500, dueDate: DateTime(2026, 11, 2)),
      ],
      renewals: [
        Renewal(id: 'p', kind: RenewalKind.passport, name: 'Passport', expiresOn: DateTime(2026, 11, 20)),
        Renewal(id: 'l', kind: RenewalKind.driversLicense, name: 'License', expiresOn: DateTime(2027, 11, 20)),
      ],
    );
    final nov = monthAgenda(Ledger(data, today), 2026, 11);
    expect(nov.bills.keys.toSet(), {2, 27, 30});
    expect(nov.bills[2]!.single.cycle, DateTime(2026, 10, 27));
    expect(nov.bills[30]!.single.bill.name, 'Rent', reason: 'the 31st clamps to the 30th');
    expect(nov.renewals[20]!.single.name, 'Passport');
    expect(nov.isEmptyOn(5), isTrue, reason: 'archived bills are left out');

    final oct = monthAgenda(Ledger(data, today), 2026, 10);
    expect(oct.bills.containsKey(27), isFalse, reason: 'its due date moved to November');
    expect(oct.bills[31]!.single.bill.name, 'Rent');
  });
}
