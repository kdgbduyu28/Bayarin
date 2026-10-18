import 'package:intl/intl.dart';

import '../logic/schedule.dart';
import '../state/store.dart';

final _peso = NumberFormat('#,##0.00');
final _pesoWhole = NumberFormat('#,##0');

String peso(double v) => '₱${_peso.format(v)}';

/// Drops the centavos, for totals and chart labels.
String pesoShort(double v) => '₱${_pesoWhole.format(v.round())}';

String _locale(Tr t) => t.filipino ? 'fil' : 'en';

String shortDate(DateTime d, Tr t, {DateTime? today}) {
  final sameYear = today == null || d.year == today.year;
  return DateFormat(sameYear ? 'MMM d' : 'MMM d, y', _locale(t)).format(d);
}

String longDate(DateTime d, Tr t) => DateFormat('EEE, MMM d, y', _locale(t)).format(d);

String monthName(DateTime d, Tr t, {bool short = false}) => DateFormat(short ? 'MMM' : 'MMMM y', _locale(t)).format(d);

/// "Due today", "In 3 days", "2 days late", "Due Nov 20".
String dueLabel(DateTime due, DateTime today, Tr t) {
  final d = daysBetween(today, due);
  if (d < -1) return t('${-d} days late', '${-d} araw nang lampas');
  if (d == -1) return t('1 day late', 'Lampas kahapon');
  if (d == 0) return t('Due today', 'Due ngayon');
  if (d == 1) return t('Due tomorrow', 'Due bukas');
  if (d < 14) return t('In $d days', 'Sa loob ng $d araw');
  return t('Due ${shortDate(due, t, today: today)}', 'Due sa ${shortDate(due, t, today: today)}');
}

/// "Expired 3 days ago", "Expires in 45 days", "Expires Mar 1, 2027".
String expiryLabel(DateTime expires, DateTime today, Tr t) {
  final d = daysBetween(today, expires);
  if (d < 0) return t('Expired ${-d} days ago', 'Expired na, ${-d} araw na');
  if (d == 0) return t('Expires today', 'Mag-e-expire ngayon');
  if (d <= 120) return t('Expires in $d days', 'Mag-e-expire sa $d araw');
  return t('Expires ${shortDate(expires, t, today: today)}', 'Expiry: ${shortDate(expires, t, today: today)}');
}

String everyLabel(int months, Tr t) => switch (months) {
      0 => t('One time', 'Isang beses'),
      1 => t('Monthly', 'Buwan-buwan'),
      2 => t('Every 2 months', 'Kada 2 buwan'),
      3 => t('Quarterly', 'Kada 3 buwan'),
      6 => t('Twice a year', 'Dalawang beses kada taon'),
      12 => t('Yearly', 'Taon-taon'),
      _ => t('Every $months months', 'Kada $months buwan'),
    };
