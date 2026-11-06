import '../models/models.dart';
import 'schedule.dart';

/// A bill whose amount for one cycle is well off its recent average.
class BillChange {
  const BillChange({
    required this.bill,
    required this.cycle,
    required this.amount,
    required this.usual,
    this.kwh,
    this.usualKwh,
  });

  final Bill bill;
  final DateTime cycle;
  final double amount;

  /// Average of the up to three payments before [cycle].
  final double usual;
  final int? kwh;
  final double? usualKwh;

  /// 0.23 for 23% above usual, -0.15 for 15% below.
  double get ratio => amount / usual - 1;
  double? get kwhRatio => kwh == null || usualKwh == null || usualKwh == 0 ? null : kwh! / usualKwh! - 1;
}

/// Bills in [year]/[month] that came in at least [minRatio] and [minPesos]
/// away from their usual amount, biggest change first. A cycle counts with
/// its payment, or its statement while still unpaid.
List<BillChange> billChanges(Ledger ledger, int year, int month, {double minRatio = 0.15, double minPesos = 100}) {
  final start = DateTime(year, month, 1);
  final end = lastDayOfMonth(year, month);
  final out = <BillChange>[];
  for (final b in ledger.data.bills) {
    for (final c in ledger.cyclesBetween(b, start, end)) {
      final amount = c.payment != null ? (c.payment!.skipped ? null : c.payment!.amount) : c.statement?.amount;
      if (amount == null || amount <= 0) continue;
      final earlier =
          ledger.paymentsOf(b.id).where((p) => p.cycle.isBefore(c.cycle) && !p.skipped && p.amount > 0).take(3).toList();
      // One earlier bill is not a pattern.
      if (earlier.length < 2) continue;
      final usual = earlier.fold<double>(0, (s, p) => s + p.amount) / earlier.length;
      if ((amount - usual).abs() < minPesos || (amount / usual - 1).abs() < minRatio) continue;
      final kwhs = [
        for (final p in earlier)
          if (ledger.statementFor(b, p.cycle)?.kwh case final k?) k,
      ];
      out.add(BillChange(
        bill: b,
        cycle: c.cycle,
        amount: amount,
        usual: usual,
        kwh: c.statement?.kwh,
        usualKwh: kwhs.isEmpty ? null : kwhs.reduce((a, b) => a + b) / kwhs.length,
      ));
    }
  }
  out.sort((a, b) => b.ratio.abs().compareTo(a.ratio.abs()));
  return out;
}

/// Totals by how the payments were paid, biggest first. [auto] marks
/// auto-debits that have no method of their own; method null and auto false
/// is "not recorded".
List<({PayMethod? method, bool auto, double total})> paidWith(Iterable<Payment> payments) {
  final totals = <(PayMethod?, bool), double>{};
  for (final p in payments) {
    if (p.skipped) continue;
    final key = (p.method, p.auto && p.method == null);
    totals[key] = (totals[key] ?? 0) + p.amount;
  }
  return [for (final e in totals.entries) (method: e.key.$1, auto: e.key.$2, total: e.value)]
    ..sort((a, b) => b.total.compareTo(a.total));
}

/// One bill's spending over a year, next to the year before.
class YearLine {
  const YearLine({required this.billId, required this.bill, required this.total, required this.previous});
  final String billId;

  /// Null when the bill has since been deleted.
  final Bill? bill;
  final double total;

  /// Last year's total, or null when nothing was paid then.
  final double? previous;

  double? get change => previous == null ? null : total / previous! - 1;
}

class YearReview {
  const YearReview({required this.year, required this.total, required this.previous, required this.lines, required this.months});
  final int year;
  final double total;
  final double? previous;

  /// Biggest first.
  final List<YearLine> lines;

  /// Months of [year] with any payment.
  final int months;

  double? get change => previous == null ? null : total / previous! - 1;
  double get monthlyAverage => months == 0 ? 0 : total / months;
}

/// Totals for [year] by payment cycle, per bill and overall, against the year
/// before.
YearReview yearReview(AppData data, int year) {
  final now = <String, double>{};
  final before = <String, double>{};
  final months = <int>{};
  for (final p in data.payments) {
    if (p.skipped || p.amount <= 0) continue;
    if (p.cycle.year == year) {
      now[p.billId] = (now[p.billId] ?? 0) + p.amount;
      months.add(p.cycle.month);
    } else if (p.cycle.year == year - 1) {
      before[p.billId] = (before[p.billId] ?? 0) + p.amount;
    }
  }
  final lines = [
    for (final e in now.entries) YearLine(billId: e.key, bill: data.bill(e.key), total: e.value, previous: before[e.key]),
  ]..sort((a, b) => b.total.compareTo(a.total));
  final prevTotal = before.values.fold<double>(0, (s, v) => s + v);
  return YearReview(
    year: year,
    total: now.values.fold<double>(0, (s, v) => s + v),
    previous: prevTotal == 0 ? null : prevTotal,
    lines: lines,
    months: months.length,
  );
}
