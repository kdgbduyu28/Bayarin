import '../models/models.dart';
import 'schedule.dart';

/// Whether to suggest a backup: the data only lives on this device, there is
/// enough of it to miss (sample data is not), and the last backup is over a month old (or there
/// never was one) with a few payments recorded since.
bool backupDue(AppData data, DateTime today, {DateTime? lastBackup, DateTime? snoozedUntil}) {
  if (data.isEmpty || data.sample) return false;
  if (snoozedUntil != null && today.isBefore(snoozedUntil)) return false;
  if (lastBackup != null && daysBetween(lastBackup, today) < 30) return false;
  final since = lastBackup ?? DateTime(0);
  return data.payments.where((p) => !p.auto && !p.paidOn.isBefore(since)).length >= 3;
}
