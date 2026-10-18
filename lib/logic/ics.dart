import '../models/models.dart';

/// Builds iCalendar (.ics) files so phone calendars can send the reminders the
/// web app cannot. Bills become recurring all-day events, renewals single ones.
class IcsBuilder {
  IcsBuilder({required this.reminderHour, DateTime? now}) : _stamp = _utcStamp(now ?? DateTime.now());

  /// Hour of day (0–23) the alarms go off.
  final int reminderHour;
  final String _stamp;
  final _events = <List<String>>[];

  void addBill(Bill b, {String? amountText}) {
    final rrule = switch (b.everyMonths) {
      0 => null,
      _ => 'RRULE:FREQ=MONTHLY;INTERVAL=${b.everyMonths};${_byMonthDay(b.dueDay)}',
    };
    _events.add([
      'UID:bill-${b.id}@bayarin',
      'DTSTAMP:$_stamp',
      'DTSTART;VALUE=DATE:${_date(b.firstDue)}',
      'DTEND;VALUE=DATE:${_date(b.firstDue.add(const Duration(days: 1)))}',
      ?rrule,
      'SUMMARY:${_esc('Bayad: ${b.name}${amountText == null ? '' : ' ($amountText)'}')}',
      if (b.autoDebit) 'DESCRIPTION:${_esc('Auto-debit. Check that the account has enough funds.')}',
      'TRANSP:TRANSPARENT',
      ..._alarm(b.remindDaysBefore, 'Due soon: ${b.name}'),
      if (b.remindDaysBefore > 0) ..._alarm(0, 'Due today: ${b.name}'),
    ]);
  }

  void addRenewal(Renewal r) {
    _events.add([
      'UID:renewal-${r.id}-${_date(r.expiresOn)}@bayarin',
      'DTSTAMP:$_stamp',
      'DTSTART;VALUE=DATE:${_date(r.expiresOn)}',
      'DTEND;VALUE=DATE:${_date(r.expiresOn.add(const Duration(days: 1)))}',
      'SUMMARY:${_esc('Expires: ${r.name}')}',
      'TRANSP:TRANSPARENT',
      ..._alarm(r.remindDaysBefore, 'Renew soon: ${r.name}'),
      if (r.remindDaysBefore > 7) ..._alarm(7, 'One week left: ${r.name}'),
    ]);
  }

  String build() {
    final lines = [
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Bayarin//Bills//EN',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'X-WR-CALNAME:Bayarin',
      for (final e in _events) ...['BEGIN:VEVENT', ...e, 'END:VEVENT'],
      'END:VCALENDAR',
    ];
    return '${lines.map(_fold).join('\r\n')}\r\n';
  }

  /// An alarm [daysBefore] the (midnight) start of an all-day event, at
  /// [reminderHour] local time.
  List<String> _alarm(int daysBefore, String text) {
    final hours = daysBefore * 24 - reminderHour;
    final trigger = hours > 0 ? '-PT${hours}H' : 'PT${-hours}H';
    return ['BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:${_esc(text)}', 'TRIGGER:$trigger', 'END:VALARM'];
  }

  /// Days 29–31 do not exist in every month; pick the last day that does.
  static String _byMonthDay(int day) =>
      day <= 28 ? 'BYMONTHDAY=$day' : 'BYMONTHDAY=${[for (var d = 28; d <= day; d++) d].join(',')};BYSETPOS=-1';

  static String _date(DateTime d) => isoDate(d).replaceAll('-', '');

  static String _utcStamp(DateTime d) {
    final u = d.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  static String _esc(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\n', r'\n');

  /// RFC 5545 lines are at most 75 octets; longer ones continue after CRLF + space.
  static String _fold(String line) {
    if (line.length <= 75) return line;
    final parts = <String>[];
    var rest = line;
    while (rest.length > 75) {
      parts.add(rest.substring(0, 75));
      rest = rest.substring(75);
    }
    parts.add(rest);
    return parts.join('\r\n ');
  }
}
