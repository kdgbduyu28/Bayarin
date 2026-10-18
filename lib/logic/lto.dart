import 'schedule.dart';

/// LTO renewal deadline for a plate in [year], from its plate-ending schedule:
/// the last digit picks the month (1 = January … 9 = September, 0 = October)
/// and the second-to-last digit picks the week (1–3 first week, 4–6 second,
/// 7–8 third, 9 and 0 last week). The deadline is the end of that week.
DateTime? ltoDeadline(String plate, int year) {
  final digits = plate.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  final last = int.parse(digits[digits.length - 1]);
  final month = last == 0 ? 10 : last;
  final monthEnd = lastDayOfMonth(year, month).day;
  if (digits.length < 2) return DateTime(year, month, monthEnd);
  final day = switch (int.parse(digits[digits.length - 2])) {
    1 || 2 || 3 => 7,
    4 || 5 || 6 => 14,
    7 || 8 => 21,
    _ => monthEnd,
  };
  return DateTime(year, month, day);
}

/// The next deadline on or after [today].
DateTime? nextLtoDeadline(String plate, DateTime today) {
  final thisYear = ltoDeadline(plate, today.year);
  if (thisYear == null) return null;
  return daysBetween(today, thisYear) >= 0 ? thisYear : ltoDeadline(plate, today.year + 1);
}
