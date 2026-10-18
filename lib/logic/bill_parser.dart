import '../models/models.dart';

/// What could be read off a photographed bill. Any field may be missing; the
/// user reviews everything before it is saved.
class ScanResult {
  const ScanResult({
    this.biller,
    this.category,
    this.amount,
    this.dueDate,
    this.kwh,
    this.periodStart,
    this.periodEnd,
    this.accountNo,
  });

  final String? biller;
  final BillCategory? category;
  final double? amount;
  final DateTime? dueDate;
  final int? kwh;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final String? accountNo;

  bool get isEmpty => amount == null && dueDate == null && biller == null && kwh == null;
}

class _Biller {
  const _Biller(this.name, this.category, this.pattern);
  final String name;
  final BillCategory category;
  final String pattern;
}

const _billers = [
  _Biller('Meralco', BillCategory.electricity, r'meralco|manila electric'),
  _Biller('Visayan Electric', BillCategory.electricity, r'visayan electric|\bveco\b'),
  _Biller('Davao Light', BillCategory.electricity, r'davao light'),
  _Biller('Maynilad', BillCategory.water, r'maynilad'),
  _Biller('Manila Water', BillCategory.water, r'manila water'),
  _Biller('PLDT Home', BillCategory.internet, r'\bpldt\b'),
  _Biller('Converge', BillCategory.internet, r'converge'),
  _Biller('Sky Fiber', BillCategory.internet, r'sky ?fiber|sky ?cable'),
  _Biller('Globe', BillCategory.mobile, r'\bglobe\b'),
  _Biller('Smart', BillCategory.mobile, r'\bsmart (communications|postpaid|signature|infinity)'),
  _Biller('DITO', BillCategory.mobile, r'\bdito\b'),
  _Biller('SSS', BillCategory.government, r'social security system|\bsss\b'),
  _Biller('PhilHealth', BillCategory.government, r'philhealth'),
  _Biller('Pag-IBIG', BillCategory.government, r'pag-?ibig|\bhdmf\b'),
  _Biller('BDO Credit Card', BillCategory.creditCard, r'\bbdo\b|banco de oro'),
  _Biller('BPI Credit Card', BillCategory.creditCard, r'\bbpi\b|bank of the philippine islands'),
  _Biller('Metrobank Credit Card', BillCategory.creditCard, r'metrobank'),
  _Biller('Security Bank Credit Card', BillCategory.creditCard, r'security bank'),
  _Biller('RCBC Credit Card', BillCategory.creditCard, r'\brcbc\b'),
  _Biller('EastWest Credit Card', BillCategory.creditCard, r'eastwest'),
  _Biller('UnionBank Credit Card', BillCategory.creditCard, r'unionbank'),
];

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

const _mon = r'(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?';

final _money = RegExp(r'(?<![\d.,])(\d{1,3}(?:[,.] ?\d{3})*[.,]\d{2})(?!\d)');
final _dateMdy = RegExp('\\b$_mon\\s+(\\d{1,2}),?\\s+(\\d{4}|\\d{2})\\b', caseSensitive: false);
final _dateDmy = RegExp('\\b(\\d{1,2})[\\s-]+$_mon[\\s,-]+(\\d{4})\\b', caseSensitive: false);
final _dateDmyShort = RegExp('\\b(\\d{1,2})-$_mon-(\\d{2})\\b', caseSensitive: false);
final _dateSlash = RegExp(r'\b(\d{1,2})/(\d{1,2})/(\d{4}|\d{2})\b');
final _dateIso = RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b');
final _rangeNoYear = RegExp(
  '\\b$_mon\\s+(\\d{1,2})\\s*(?:-|–|to)\\s*$_mon\\s+(\\d{1,2}),?\\s+(\\d{4})\\b',
  caseSensitive: false,
);

/// Reads amount, due date, kWh, billing period, account number and biller out
/// of OCR text. Tuned for Meralco, with fallbacks for other PH billers.
ScanResult parseBillText(String text) {
  final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final lower = text.toLowerCase();

  _Biller? biller;
  for (final b in _billers) {
    if (RegExp(b.pattern).hasMatch(lower)) {
      biller = b;
      break;
    }
  }

  final period = _period(lines);
  return ScanResult(
    biller: biller?.name,
    category: biller?.category,
    amount: _amount(lines),
    dueDate: _dueDate(lines),
    kwh: _kwh(lines),
    periodStart: period?.$1,
    periodEnd: period?.$2,
    accountNo: _account(lines, isMeralco: biller?.name == 'Meralco'),
  );
}

double? parseMoney(String s) {
  final digits = s.replaceAll(RegExp(r'[^\d]'), '');
  if (digits.length < 3) return null;
  return double.tryParse('${digits.substring(0, digits.length - 2)}.${digits.substring(digits.length - 2)}');
}

List<double> _moneyIn(String s) => _money.allMatches(s).map((m) => parseMoney(m.group(1)!)).whereType<double>().toList();

/// Lines matching [label], skipping ones about earlier bills, with the text
/// after the label on that line plus the next few lines.
Iterable<(String, List<String>)> _labelled(List<String> lines, RegExp label, {RegExp? skip}) sync* {
  for (var i = 0; i < lines.length; i++) {
    final m = label.firstMatch(lines[i]);
    if (m == null || (skip?.hasMatch(lines[i]) ?? false)) continue;
    yield (lines[i].substring(m.end), lines.sublist(i + 1, (i + 4).clamp(0, lines.length)));
  }
}

final _earlier = RegExp(r'previous|last (month|payment|bill)|prior|before|unpaid balance', caseSensitive: false);

double? _amount(List<String> lines) {
  final labels = [
    RegExp(r'total\s+amount\s+due', caseSensitive: false),
    RegExp(r'amount\s+due|total\s+due|amount\s+payable|please\s+pay|total\s+amount\s+to\s+pay', caseSensitive: false),
    RegExp(r'total\s+current\s+(charges|bill|amount)|current\s+charges', caseSensitive: false),
    RegExp(r'\btotal\b', caseSensitive: false),
  ];
  for (final label in labels) {
    for (final (rest, next) in _labelled(lines, label, skip: _earlier)) {
      final same = _moneyIn(rest);
      if (same.isNotEmpty) return same.first;
      for (final l in next) {
        final m = _moneyIn(l);
        if (m.isNotEmpty) return m.first;
      }
    }
  }
  final all = lines.expand(_moneyIn).where((v) => v < 1000000).toList();
  return all.isEmpty ? null : all.reduce((a, b) => a > b ? a : b);
}

/// Every date in [s], in order.
List<DateTime> datesIn(String s) {
  final found = <(int, int, DateTime)>[];
  void add(Match at, int y, int m, int d) {
    if (y < 100) y += 2000;
    if (m < 1 || m > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return;
    final dt = DateTime(y, m, d);
    if (dt.month != m) return;
    // A stricter pattern already claimed this stretch of text.
    if (found.any((f) => at.start < f.$2 && f.$1 < at.end)) return;
    found.add((at.start, at.end, dt));
  }

  int month(String name) => _months[name.toLowerCase().substring(0, 3)]!;

  for (final m in _dateIso.allMatches(s)) {
    add(m, int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  }
  for (final m in _dateMdy.allMatches(s)) {
    add(m, int.parse(m.group(3)!), month(m.group(1)!), int.parse(m.group(2)!));
  }
  for (final re in [_dateDmy, _dateDmyShort]) {
    for (final m in re.allMatches(s)) {
      add(m, int.parse(m.group(3)!), month(m.group(2)!), int.parse(m.group(1)!));
    }
  }
  for (final m in _dateSlash.allMatches(s)) {
    final a = int.parse(m.group(1)!), b = int.parse(m.group(2)!);
    // Philippine bills print MM/DD/YYYY; only a first part over 12 means DD/MM.
    final (mo, d) = a > 12 ? (b, a) : (a, b);
    add(m, int.parse(m.group(3)!), mo, d);
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return found.map((f) => f.$3).toList();
}

DateTime? _dueDate(List<String> lines) {
  final label = RegExp(
    r'due\s*date|pay\s*by|payment\s+due|pay\s+on\s+or\s+before|due\s+on|payment\s+deadline',
    caseSensitive: false,
  );
  final skip = RegExp(r'disconnect|previous|last', caseSensitive: false);
  for (final (rest, next) in _labelled(lines, label, skip: skip)) {
    final same = datesIn(rest);
    if (same.isNotEmpty) return same.first;
    for (final l in next) {
      final d = datesIn(l);
      if (d.isNotEmpty) return d.first;
    }
  }
  return null;
}

(DateTime, DateTime)? _period(List<String> lines) {
  final label = RegExp(r'billing\s+period|period\s+covered|service\s+period|billing\s+cycle|period\s*:', caseSensitive: false);
  for (final (rest, next) in _labelled(lines, label)) {
    final window = [rest, ...next.take(2)].join(' ');
    final r = _rangeNoYear.firstMatch(window);
    if (r != null) {
      final y = int.parse(r.group(5)!);
      final m1 = _months[r.group(1)!.toLowerCase().substring(0, 3)]!;
      final m2 = _months[r.group(3)!.toLowerCase().substring(0, 3)]!;
      final end = DateTime(y, m2, int.parse(r.group(4)!));
      // "Dec 12 - Jan 11, 2027": the start is in the year before.
      final start = DateTime(m1 > m2 ? y - 1 : y, m1, int.parse(r.group(2)!));
      return (start, end);
    }
    final d = datesIn(window);
    if (d.length >= 2 && d[1].isAfter(d[0])) return (d[0], d[1]);
  }
  return null;
}

final _kwhBefore = RegExp(r'(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d{1,5})\s*kwh\b', caseSensitive: false);
final _kwhAfter = RegExp(r'kwh\b\D{0,16}?(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d{1,5})(?![\d.,]\d)', caseSensitive: false);
final _usage = RegExp(r'consumption|total|used|usage|energy', caseSensitive: false);
final _rate = RegExp(r'/\s*kwh|per\s+kwh|rate', caseSensitive: false);

int? _kwh(List<String> lines) {
  int? parse(String s) => int.tryParse(s.replaceAll(',', ''));
  final usageLines = lines.where((l) => _usage.hasMatch(l) && !_rate.hasMatch(l)).toList();
  for (final l in usageLines) {
    final m = _kwhBefore.firstMatch(l) ?? _kwhAfter.firstMatch(l);
    if (m != null) return parse(m.group(1)!);
  }
  for (final l in lines.where((l) => !_rate.hasMatch(l))) {
    final m = _kwhBefore.firstMatch(l);
    if (m != null) return parse(m.group(1)!);
  }
  return null;
}

String? _account(List<String> lines, {required bool isMeralco}) {
  final label = RegExp(
    r'(customer\s+account|contract\s+account|account|acct|\bcan\b)\s*(no\.?|number|#)?\s*:?',
    caseSensitive: false,
  );
  final number = RegExp(r'(?<!\d)(\d[\d -]{4,20}\d)(?!\d)');
  String? digitsOf(String s) {
    for (final m in number.allMatches(s)) {
      final d = m.group(1)!.replaceAll(RegExp(r'[ -]'), '');
      if (d.length >= 6 && d.length <= 16) return d;
    }
    return null;
  }

  for (final (rest, next) in _labelled(lines, label)) {
    final found = digitsOf(rest) ?? (next.isEmpty ? null : digitsOf(next.first));
    if (found != null) return found;
  }
  if (isMeralco) {
    // Meralco's Customer Account Number (CAN) is 10 digits.
    for (final l in lines) {
      final m = RegExp(r'(?<!\d)\d{10}(?!\d)').firstMatch(l);
      if (m != null) return m.group(0);
    }
  }
  return null;
}

/// A line of OCR text and where it sits on the photo. [slope] is the tilt of
/// its baseline (dy/dx), from the line's corner points.
typedef TextBox = ({double left, double top, double width, double height, String text, double slope});

/// Rebuilds rows from OCR lines by position. Bills put labels and amounts in
/// separate columns, which OCR reads as separate blocks; joining lines that
/// share a row puts "Total Amount Due" and its amount back on one line.
///
/// Photos are rarely straight: across a page, a 2–3° tilt moves the right
/// column a whole row up or down. Rows are therefore found along the page's
/// tilt (the median of the lines' slopes), not the photo's horizontal.
String textFromBoxes(List<TextBox> boxes) {
  if (boxes.isEmpty) return '';
  final slopes = boxes.where((b) => b.width > 3 * b.height).map((b) => b.slope).toList()..sort();
  final tilt = slopes.isEmpty ? 0.0 : slopes[slopes.length ~/ 2];
  double rowY(TextBox b) => b.top + b.height / 2 - tilt * (b.left + b.width / 2);
  double rowX(TextBox b) => b.left + tilt * (b.top + b.height / 2);

  final sorted = [...boxes]..sort((a, b) => rowY(a).compareTo(rowY(b)));
  final rows = <List<TextBox>>[];
  for (final b in sorted) {
    final row = rows.where((r) {
      final first = r.first;
      return (rowY(b) - rowY(first)).abs() < 0.5 * (b.height < first.height ? b.height : first.height);
    }).firstOrNull;
    if (row == null) {
      rows.add([b]);
    } else {
      row.add(b);
    }
  }
  return rows.map((r) => (r..sort((a, b) => rowX(a).compareTo(rowX(b)))).map((b) => b.text).join('  ')).join('\n');
}

/// Combines two reads of the same bill, preferring [a] field by field.
ScanResult mergeScans(ScanResult a, ScanResult b) => ScanResult(
      biller: a.biller ?? b.biller,
      category: a.category ?? b.category,
      amount: a.amount ?? b.amount,
      dueDate: a.dueDate ?? b.dueDate,
      kwh: a.kwh ?? b.kwh,
      periodStart: a.periodStart ?? b.periodStart,
      periodEnd: a.periodEnd ?? b.periodEnd,
      accountNo: a.accountNo ?? b.accountNo,
    );
