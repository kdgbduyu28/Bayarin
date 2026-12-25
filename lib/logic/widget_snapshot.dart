import '../models/models.dart';
import '../state/store.dart';
import '../ui/format.dart';
import 'schedule.dart';

/// How far ahead the snapshot is worked out. The phone picks the day it is, so
/// the widget turns over at midnight without starting the app.
const widgetDays = 30;

/// More rows than any home screen has room for; the rest are "+N more".
const _maxRows = 8;

/// Today in the Philippines, whatever the phone's time zone. There is no
/// daylight saving there, so it is always UTC+8.
DateTime manilaDate(DateTime now) => dateOnly(now.toUtc().add(const Duration(hours: 8)));

/// What the Android home-screen widget shows on [today] and each day after it,
/// already worded, so the native side only draws. With [hideAmounts] no amount
/// is in it at all.
Map<String, dynamic> widgetSnapshot(AppData data, DateTime today,
    {required bool filipino, required bool hideAmounts, int days = widgetDays}) {
  final t = Tr(filipino);
  final last = DateTime(today.year, today.month, today.day + days - 1);
  final ledger = Ledger(data, last);
  final unpaid = [for (final b in ledger.activeBills) _unpaidThrough(ledger, b)];
  return {
    'more': t('+{n} more', '+{n} pa'),
    'stale': t('Open Bayarin to see what is due', 'Buksan ang Bayarin para makita ang mga due'),
    'days': {
      for (var i = 0; i < days; i++)
        if (DateTime(today.year, today.month, today.day + i) case final day)
          isoDate(day): _day([for (final cycles in unpaid) ..._dueOn(cycles, day)], day, t,
              hideAmounts: hideAmounts, noBills: unpaid.isEmpty),
    },
  };
}

/// The unpaid cycles of [b] that can show on any day up to the ledger's date.
List<Cycle> _unpaidThrough(Ledger ledger, Bill b) {
  final out = <Cycle>[];
  for (var n = 0; n < 1200; n++) {
    final d = occurrence(b, n);
    if (ledger.paymentFor(b, d) == null) {
      final c = ledger.cycleOf(b, d);
      out.add(c);
      if (!c.due.isBefore(ledger.today)) break;
    }
    if (b.everyMonths == 0) break;
  }
  return out;
}

/// The same bills as Overdue and Next 7 days on the home screen: every overdue
/// cycle, or else the next one if it is near. Auto-debit bills count as paid
/// once their due date passes.
List<Cycle> _dueOn(List<Cycle> cycles, DateTime day) {
  final overdue = [
    for (final c in cycles)
      if (!c.bill.autoDebit && c.due.isBefore(day)) c,
  ];
  if (overdue.isNotEmpty) return overdue;
  final next = cycles.where((c) => !c.due.isBefore(day)).firstOrNull;
  return next != null && daysBetween(day, next.due) <= 7 ? [next] : const [];
}

Map<String, dynamic> _day(List<Cycle> due, DateTime day, Tr t, {required bool hideAmounts, required bool noBills}) {
  final title = t('Due this week', 'Due ngayong linggo');
  if (due.isEmpty) {
    final headline = noBills ? t('No bills yet', 'Wala pang bill') : t('All paid', 'Bayad na lahat');
    final detail = noBills
        ? t('Open Bayarin to add one', 'Buksan ang Bayarin para magdagdag')
        : t('Nothing due in the next 7 days', 'Walang due sa susunod na 7 araw');
    return {
      'title': title,
      'headline': headline,
      'detail': detail,
      'say': 'Bayarin. $headline. $detail.',
      'count': 0,
      'rows': const <Object>[],
    };
  }

  due.sort((a, b) => a.due.compareTo(b.due));
  final known = due.where((c) => c.amount != null).toList();
  final total = pesoShort(known.fold<double>(0, (s, c) => s + c.amount!));
  final estimated = known.any((c) => c.isEstimate);
  final count = t('${due.length} ${due.length == 1 ? 'bill' : 'bills'}', '${due.length} bill');
  final overdue = due.where((c) => c.due.isBefore(day)).length;
  final unknown = due.length - known.length;
  final showTotal = !hideAmounts && known.isNotEmpty;
  final detail = [
    if (showTotal) count,
    if (overdue > 0) t('$overdue overdue', '$overdue lampas na'),
    if (!hideAmounts && unknown > 0) t('$unknown with no amount yet', '$unknown wala pang halaga'),
  ].join(' · ');
  final spoken = showTotal ? (estimated ? _aboutAmount(total, t) : total) : count;
  return {
    'title': title,
    'headline': showTotal ? '${estimated ? '~' : ''}$total' : count,
    'detail': detail,
    'say': ['Bayarin', title, spoken, if (detail.isNotEmpty) detail.replaceAll(' · ', ', ')].join('. '),
    'count': due.length,
    'rows': [for (final c in due.take(_maxRows)) _row(c, day, t, hideAmounts: hideAmounts)],
  };
}

Map<String, dynamic> _row(Cycle c, DateTime day, Tr t, {required bool hideAmounts}) {
  final label = [dueLabel(c.due, day, t), if (c.bill.autoDebit) 'Auto-debit'].join(' · ');
  final amount = hideAmounts ? null : c.amount;
  return {
    'bill': c.bill.id,
    'name': c.bill.name,
    'due': label,
    'late': c.due.isBefore(day),
    // As on the bill tiles in the app.
    if (amount != null) 'amount': c.isEstimate ? '~${pesoShort(amount)}' : peso(amount),
    'say': [
      c.bill.name,
      label.replaceAll(' · ', ', '),
      if (amount != null) c.isEstimate ? _aboutAmount(pesoShort(amount), t) : peso(amount),
    ].join(', '),
  };
}

/// An estimate for screen readers, which do not make sense of "~".
String _aboutAmount(String amount, Tr t) => t('about $amount, estimate', 'mga $amount, tantiya');
