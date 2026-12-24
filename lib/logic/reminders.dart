import 'dart:convert';

import '../models/models.dart';
import 'schedule.dart';

/// Which of a cycle's three reminders this is.
enum ReminderKind { headsUp, dueDay, unpaid }

/// The bill cycle a reminder is about, so its buttons know what to act on.
class ReminderTarget {
  const ReminderTarget(this.billId, this.cycle, this.kind);
  final String billId;

  /// Scheduled date, as in [Cycle.cycle].
  final DateTime cycle;
  final ReminderKind kind;

  int get id => _notificationId('bill|$billId|${isoDate(cycle)}|${kind.name}');

  bool sameCycle(ReminderTarget o) => o.billId == billId && o.cycle == cycle;

  Map<String, dynamic> toJson() => {'bill': billId, 'cycle': isoDate(cycle), 'kind': kind.name};

  factory ReminderTarget.fromJson(Map<String, dynamic> j) => ReminderTarget(
        j['bill'] as String,
        parseIsoDate(j['cycle'] as String),
        ReminderKind.values.byName(j['kind'] as String),
      );

  @override
  bool operator ==(Object other) => other is ReminderTarget && sameCycle(other) && other.kind == kind;

  @override
  int get hashCode => Object.hash(billId, cycle, kind);
}

/// Stable across launches, unlike [Object.hashCode], and always above 99 so it
/// never clashes with the fixed ids in Notifications.
int _notificationId(String key) {
  var h = 7;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return 100 + h % (0x7fffffff - 100);
}

int _renewalReminderId(Renewal r, int days) => _notificationId('renewal|${r.id}|$days');

/// "Remind me tomorrow" on one reminder: show it again on [day].
class Snooze {
  const Snooze(this.target, this.day);
  final ReminderTarget target;
  final DateTime day;

  Map<String, dynamic> toJson() => {...target.toJson(), 'day': isoDate(day)};

  factory Snooze.fromJson(Map<String, dynamic> j) => Snooze(ReminderTarget.fromJson(j), parseIsoDate(j['day'] as String));
}

/// What a notification carries: when it was meant to show, and what it is about.
class ReminderPayload {
  const ReminderPayload({required this.at, this.target, this.renewalId});
  final DateTime at;
  final ReminderTarget? target;
  final String? renewalId;

  String encode() => jsonEncode({
        'at': at.toIso8601String(),
        if (renewalId != null) 'renewal': renewalId,
        ...?target?.toJson(),
      });

  /// Null for anything unreadable, such as reminders from older versions.
  static ReminderPayload? tryParse(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return ReminderPayload(
        at: DateTime.parse(j['at'] as String),
        target: j['bill'] == null ? null : ReminderTarget.fromJson(j),
        renewalId: j['renewal'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// One local notification to schedule.
class Reminder {
  const Reminder(this.id, this.at, this.title, this.body, {this.target, this.renewalId, this.canMarkPaid = false});
  final int id;
  final DateTime at;
  final String title;
  final String body;

  /// Set for bills, null for renewals.
  final ReminderTarget? target;
  final String? renewalId;

  /// False while the amount is unknown or only an estimate: the app has to ask,
  /// so a guess is never saved as what was paid.
  final bool canMarkPaid;

  ReminderPayload get payload => ReminderPayload(at: at, target: target, renewalId: renewalId);

  @override
  String toString() => '$at $title: $body';
}

/// What a tap on a reminder's button came to.
enum ReminderOutcome {
  paid,
  snoozed,

  /// Paid, skipped or auto-debited since the reminder was scheduled.
  alreadyPaid,

  /// The bill was deleted or archived, or its schedule no longer has this cycle.
  gone,

  /// Nothing but a guess says how much was owed, so the app has to ask.
  needsAmount,
}

/// The cycle [target] points at, or why it can no longer be acted on.
({Cycle? cycle, ReminderOutcome? blocked}) resolveReminder(Ledger ledger, ReminderTarget target) {
  final b = ledger.data.bill(target.billId);
  if (b == null || b.archived) return (cycle: null, blocked: ReminderOutcome.gone);
  if (ledger.paymentFor(b, target.cycle) != null) return (cycle: null, blocked: ReminderOutcome.alreadyPaid);
  if (occurrencesUntil(b, target.cycle).lastOrNull != target.cycle) return (cycle: null, blocked: ReminderOutcome.gone);
  return (cycle: ledger.cycleOf(b, target.cycle), blocked: null);
}

/// Ids of every reminder that still makes sense, past or future. One on screen
/// that is not in here is about something already paid or removed.
Set<int> liveReminderIds(Ledger ledger) => {
      for (final c in ledger.openCycles())
        for (final k in ReminderKind.values) ReminderTarget(c.bill.id, c.cycle, k).id,
      for (final r in ledger.data.renewals)
        for (final days in {r.remindDaysBefore, 30, 7, 0}) _renewalReminderId(r, days),
    };

/// The text of a bill reminder shown on [day].
String _billBody(Cycle c, DateTime day, String Function(String en, String fil) t) {
  final amount = c.amount == null ? '' : ' (₱${c.amount!.toStringAsFixed(2)})';
  final auto = c.bill.autoDebit;
  final verb = auto ? t('will be auto-debited', 'ay ide-debit') : t('is due', 'ay due na');
  final days = daysBetween(day, c.due);
  if (days > 1) return t('$verb in $days days$amount', '$verb sa loob ng $days araw$amount');
  if (days == 1) return t('$verb tomorrow$amount', '$verb bukas$amount');
  if (days == 0) return t('$verb today$amount', '$verb ngayon$amount');
  final en = days == -1 ? 'yesterday' : '${-days} days ago';
  final fil = days == -1 ? 'kahapon' : '${-days} araw na ang nakalipas';
  return auto
      ? t('Auto-debit was $en$amount. Check that it went through.', 'Na-auto-debit dapat $fil$amount. Tingnan kung pumasok.')
      : t('Still unpaid? It was due $en$amount. Mark it paid in Bayarin.',
          'Hindi pa bayad? Due ito $fil$amount. Markahang bayad sa Bayarin.');
}

/// Every reminder after [now], soonest first: a heads-up [Bill.remindDaysBefore]
/// days ahead, one on the due date, and a "still unpaid" one the day after
/// (not for auto-debit). Renewals get theirs at 30 and 7 days and on the day.
/// [snoozes] add back the reminders put off with "Remind me tomorrow".
List<Reminder> reminderPlan(Ledger ledger,
    {required int hour, required bool filipino, required DateTime now, List<Snooze> snoozes = const []}) {
  String t(String en, String fil) => filipino ? fil : en;
  DateTime at(DateTime day) => DateTime(day.year, day.month, day.day, hour);
  final items = <Reminder>[];
  void addBill(Cycle c, ReminderKind kind, DateTime day) {
    final target = ReminderTarget(c.bill.id, c.cycle, kind);
    items.add(Reminder(target.id, at(day), c.bill.name, _billBody(c, day, t), target: target, canMarkPaid: c.amount != null && !c.isEstimate));
  }

  final open = ledger.openCycles();
  for (final b in ledger.activeBills) {
    // Only the upcoming cycle; overdue ones already show on the home screen.
    final next = open.where((c) => c.bill.id == b.id && !c.due.isBefore(ledger.today)).firstOrNull;
    if (next == null) continue;
    if (b.remindDaysBefore > 0) {
      addBill(next, ReminderKind.headsUp, next.due.subtract(Duration(days: b.remindDaysBefore)));
    }
    addBill(next, ReminderKind.dueDay, next.due);
    // Paying it reschedules everything, which drops this one.
    if (!b.autoDebit) addBill(next, ReminderKind.unpaid, next.due.add(const Duration(days: 1)));
  }

  for (final r in ledger.data.renewals) {
    for (final days in {r.remindDaysBefore, 30, 7, 0}) {
      if (days > r.remindDaysBefore) continue;
      items.add(Reminder(
        _renewalReminderId(r, days),
        at(r.expiresOn.subtract(Duration(days: days))),
        r.name,
        days == 0
            ? t('Expires today. Renew it now.', 'Mag-e-expire ngayon. I-renew na.')
            : t('Expires in $days days. Time to renew.', 'Mag-e-expire sa $days araw. Oras nang mag-renew.'),
        renewalId: r.id,
      ));
    }
  }

  items.removeWhere((i) => !i.at.isAfter(now));
  for (final s in snoozes) {
    final cycle = resolveReminder(ledger, s.target).cycle;
    if (cycle == null || !at(s.day).isAfter(now)) continue;
    // Moving the reminder hour later can plan the one put off again for today.
    items.removeWhere((i) => i.target == s.target && i.at.isBefore(at(s.day)));
    // The next regular reminder may land on the same day; one is enough.
    final covered = items.any((i) =>
        i.target != null && i.target!.sameCycle(s.target) && (i.target!.kind == s.target.kind || i.at == at(s.day)));
    if (!covered) addBill(cycle, s.target.kind, s.day);
  }
  return items..sort((a, b) => a.at.compareTo(b.at));
}
