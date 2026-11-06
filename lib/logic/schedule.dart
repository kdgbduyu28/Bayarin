import 'dart:math';

import '../models/models.dart';

/// Whole days from [from] to [to], ignoring time of day and DST.
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

DateTime lastDayOfMonth(int year, int month) => DateTime(year, month + 1, 0);

/// The [n]th scheduled due date of [bill] (n = 0 is [Bill.firstDue]).
DateTime occurrence(Bill bill, int n) {
  final first = DateTime(bill.firstDue.year, bill.firstDue.month + bill.everyMonths * n, 1);
  final dim = lastDayOfMonth(first.year, first.month).day;
  return DateTime(first.year, first.month, min(bill.dueDay, dim));
}

/// Scheduled due dates of [bill] from the first one up to and including [until].
Iterable<DateTime> occurrencesUntil(Bill bill, DateTime until) sync* {
  for (var n = 0; n < 1200; n++) {
    final d = occurrence(bill, n);
    if (d.isAfter(until)) return;
    yield d;
    if (bill.everyMonths == 0) return;
  }
}

/// The scheduled cycle closest to [date], e.g. to file a scanned bill whose
/// printed due date is a few days off the schedule.
DateTime nearestCycle(Bill bill, DateTime date) {
  if (bill.everyMonths == 0) return occurrence(bill, 0);
  final months = (date.year - bill.firstDue.year) * 12 + date.month - bill.firstDue.month;
  final guess = max(0, (months / bill.everyMonths).round());
  var best = occurrence(bill, guess);
  for (final n in [guess - 1, guess + 1]) {
    if (n < 0) continue;
    final d = occurrence(bill, n);
    if (daysBetween(d, date).abs() < daysBetween(best, date).abs()) best = d;
  }
  return best;
}

/// One billing cycle of a bill, with whatever is known about it.
class Cycle {
  const Cycle({required this.bill, required this.cycle, this.statement, this.payment, this.estimate});

  final Bill bill;

  /// Scheduled date, the key that statements and payments attach to.
  final DateTime cycle;
  final Statement? statement;
  final Payment? payment;

  /// Average of recent payments, for bills whose amount varies.
  final double? estimate;

  DateTime get due => statement?.dueDate ?? cycle;
  bool get paid => payment != null;

  /// Best known amount owed: the statement, else the fixed amount, else the
  /// recent average. [isEstimate] says when it is only the average.
  double? get amount => statement?.amount ?? bill.amount ?? estimate;
  bool get isEstimate => statement == null && bill.amount == null && estimate != null;
}

class MonthSummary {
  const MonthSummary({required this.paid, required this.unpaid, required this.unknownCount});
  final double paid;
  final double unpaid;

  /// Unpaid cycles with no amount known yet.
  final int unknownCount;
  double get total => paid + unpaid;
}

/// Read-only view of [AppData] as of [today]: what is due, overdue and paid.
class Ledger {
  Ledger(this.data, DateTime today) : today = dateOnly(today) {
    for (final p in data.payments) {
      (_payments[p.billId] ??= {})[p.cycle] = p;
    }
    for (final s in data.statements) {
      (_statements[s.billId] ??= {})[s.cycle] = s;
    }
  }

  final AppData data;
  final DateTime today;
  final Map<String, Map<DateTime, Payment>> _payments = {};
  final Map<String, Map<DateTime, Statement>> _statements = {};

  List<Bill> get activeBills => data.bills.where((b) => !b.archived).toList();

  Payment? paymentFor(Bill b, DateTime cycle) => _payments[b.id]?[cycle];
  Statement? statementFor(Bill b, DateTime cycle) => _statements[b.id]?[cycle];

  List<Payment> paymentsOf(String billId) =>
      (_payments[billId]?.values.toList() ?? [])..sort((a, b) => b.cycle.compareTo(a.cycle));

  /// How this bill was paid last time, to suggest it again.
  PayMethod? lastMethod(Bill b) => paymentsOf(b.id).where((p) => p.method != null).firstOrNull?.method;

  /// Average of the last three real payments, rounded to the peso.
  double? estimateFor(Bill b) {
    final recent = paymentsOf(b.id).where((p) => !p.skipped && p.amount > 0).take(3).toList();
    if (recent.isEmpty) return null;
    return (recent.fold<double>(0, (s, p) => s + p.amount) / recent.length).roundToDouble();
  }

  Cycle cycleOf(Bill b, DateTime cycle) => Cycle(
        bill: b,
        cycle: cycle,
        statement: statementFor(b, cycle),
        payment: paymentFor(b, cycle),
        estimate: b.amount == null ? estimateFor(b) : null,
      );

  /// The first cycle not yet paid, or null when a one-time bill is settled.
  Cycle? nextOpen(Bill b) {
    for (var n = 0; n < 1200; n++) {
      final d = occurrence(b, n);
      if (paymentFor(b, d) == null) return cycleOf(b, d);
      if (b.everyMonths == 0) return null;
    }
    return null;
  }

  /// Every unpaid cycle that is already due, plus the next upcoming one, for
  /// each active bill, soonest first.
  List<Cycle> openCycles() {
    final out = <Cycle>[];
    for (final b in activeBills) {
      for (var n = 0; n < 1200; n++) {
        final d = occurrence(b, n);
        final c = cycleOf(b, d);
        if (!c.paid) {
          out.add(c);
          if (!c.due.isBefore(today)) break;
        }
        if (b.everyMonths == 0) break;
      }
    }
    out.sort((a, b) => a.due.compareTo(b.due));
    return out;
  }

  /// Cycles of [b] scheduled within [from]..[to].
  List<Cycle> cyclesBetween(Bill b, DateTime from, DateTime to) => [
        for (final d in occurrencesUntil(b, to))
          if (!d.isBefore(from)) cycleOf(b, d),
      ];

  MonthSummary month(int year, int month) {
    final start = DateTime(year, month, 1);
    final end = lastDayOfMonth(year, month);
    var paid = 0.0, unpaid = 0.0, unknown = 0;
    for (final p in data.payments) {
      if (!p.skipped && !p.cycle.isBefore(start) && !p.cycle.isAfter(end)) paid += p.amount;
    }
    for (final b in activeBills) {
      for (final c in cyclesBetween(b, start, end)) {
        if (c.paid) continue;
        final a = c.amount;
        if (a == null) {
          unknown++;
        } else {
          unpaid += a;
        }
      }
    }
    return MonthSummary(paid: paid, unpaid: unpaid, unknownCount: unknown);
  }

  /// Paid totals for the [count] months ending with [today]'s month, oldest first.
  List<({DateTime month, double total})> monthlyTotals(int count) {
    final out = <({DateTime month, double total})>[];
    for (var i = count - 1; i >= 0; i--) {
      final m = DateTime(today.year, today.month - i, 1);
      final end = lastDayOfMonth(m.year, m.month);
      final total = data.payments
          .where((p) => !p.skipped && !p.cycle.isBefore(m) && !p.cycle.isAfter(end))
          .fold<double>(0, (s, p) => s + p.amount);
      out.add((month: m, total: total));
    }
    return out;
  }

  /// Renewals that are expired or inside their reminder window, soonest first.
  List<Renewal> renewalsDue() {
    final out = data.renewals.where((r) => daysBetween(today, r.expiresOn) <= r.remindDaysBefore).toList()
      ..sort((a, b) => a.expiresOn.compareTo(b.expiresOn));
    return out;
  }
}

/// Payments to record for auto-debit bills whose due date has passed. The
/// amount is the statement, fixed amount or recent average (0 if unknown).
List<Payment> autoDebitPayments(AppData data, DateTime today, String Function() newId) {
  final ledger = Ledger(data, today);
  final out = <Payment>[];
  for (final b in ledger.activeBills.where((b) => b.autoDebit)) {
    for (final c in ledger.openCycles().where((c) => c.bill.id == b.id && c.due.isBefore(ledger.today))) {
      out.add(Payment(
        id: newId(),
        billId: b.id,
        cycle: c.cycle,
        paidOn: c.due,
        amount: c.amount ?? 0,
        auto: true,
        method: ledger.lastMethod(b),
      ));
    }
  }
  return out;
}
