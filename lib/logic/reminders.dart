import 'schedule.dart';

/// One local notification to schedule.
class Reminder {
  const Reminder(this.at, this.title, this.body);
  final DateTime at;
  final String title;
  final String body;

  @override
  String toString() => '$at $title: $body';
}

/// Every reminder after [now], soonest first: a heads-up [Bill.remindDaysBefore]
/// days ahead, one on the due date, and a "still unpaid" one the day after
/// (not for auto-debit). Renewals get theirs at 30 and 7 days and on the day.
List<Reminder> reminderPlan(Ledger ledger, {required int hour, required bool filipino, required DateTime now}) {
  String t(String en, String fil) => filipino ? fil : en;
  DateTime at(DateTime day) => DateTime(day.year, day.month, day.day, hour);
  final items = <Reminder>[];

  final open = ledger.openCycles();
  for (final b in ledger.activeBills) {
    // Only the upcoming cycle; overdue ones already show on the home screen.
    final next = open.where((c) => c.bill.id == b.id && !c.due.isBefore(ledger.today)).firstOrNull;
    if (next == null) continue;
    final amount = next.amount == null ? '' : ' (₱${next.amount!.toStringAsFixed(2)})';
    final verb = b.autoDebit ? t('will be auto-debited', 'ay ide-debit') : t('is due', 'ay due na');
    if (b.remindDaysBefore > 0) {
      items.add(Reminder(
        at(next.due.subtract(Duration(days: b.remindDaysBefore))),
        b.name,
        t('$verb in ${b.remindDaysBefore} days$amount', '$verb sa loob ng ${b.remindDaysBefore} araw$amount'),
      ));
    }
    items.add(Reminder(at(next.due), b.name, t('$verb today$amount', '$verb ngayon$amount')));
    // Paying it reschedules everything, which drops this one.
    if (!b.autoDebit) {
      items.add(Reminder(
        at(next.due.add(const Duration(days: 1))),
        b.name,
        t('Still unpaid? It was due yesterday$amount. Mark it paid in Bayarin.',
            'Hindi pa bayad? Due ito kahapon$amount. Markahang bayad sa Bayarin.'),
      ));
    }
  }

  for (final r in ledger.data.renewals) {
    for (final days in {r.remindDaysBefore, 30, 7, 0}) {
      if (days > r.remindDaysBefore) continue;
      items.add(Reminder(
        at(r.expiresOn.subtract(Duration(days: days))),
        r.name,
        days == 0
            ? t('Expires today. Renew it now.', 'Mag-e-expire ngayon. I-renew na.')
            : t('Expires in $days days. Time to renew.', 'Mag-e-expire sa $days araw. Oras nang mag-renew.'),
      ));
    }
  }

  return items.where((i) => i.at.isAfter(now)).toList()..sort((a, b) => a.at.compareTo(b.at));
}
