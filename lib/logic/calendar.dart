import '../models/models.dart';
import 'schedule.dart';

/// What falls on each day of one month: bills by their due date (the printed
/// one when a statement moved it) and renewals by expiry.
class MonthAgenda {
  const MonthAgenda({required this.bills, required this.renewals});
  final Map<int, List<Cycle>> bills;
  final Map<int, List<Renewal>> renewals;

  bool isEmptyOn(int day) => (bills[day]?.isEmpty ?? true) && (renewals[day]?.isEmpty ?? true);
}

MonthAgenda monthAgenda(Ledger ledger, int year, int month) {
  final start = DateTime(year, month, 1);
  final end = lastDayOfMonth(year, month);
  final bills = <int, List<Cycle>>{};
  for (final b in ledger.activeBills) {
    // A printed due date can drift a couple of weeks off the schedule.
    for (final c in ledger.cyclesBetween(b, start.subtract(const Duration(days: 20)), end.add(const Duration(days: 20)))) {
      if (c.due.isBefore(start) || c.due.isAfter(end)) continue;
      (bills[c.due.day] ??= []).add(c);
    }
  }
  final renewals = <int, List<Renewal>>{};
  for (final r in ledger.data.renewals) {
    if (r.expiresOn.year == year && r.expiresOn.month == month) (renewals[r.expiresOn.day] ??= []).add(r);
  }
  for (final list in bills.values) {
    list.sort((a, b) => a.bill.name.compareTo(b.bill.name));
  }
  return MonthAgenda(bills: bills, renewals: renewals);
}
