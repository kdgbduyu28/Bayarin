import '../models/models.dart';

/// Every payment as CSV, oldest first, for Sheets or Excel. Starts with a
/// byte-order mark so Excel reads names like "Parañaque Water" correctly.
String paymentsCsv(AppData data) {
  final kwh = {for (final s in data.statements) (s.billId, s.cycle): s.kwh};
  final rows = [
    ['Due date', 'Paid on', 'Bill', 'Category', 'Amount', 'kWh', 'Status', 'Paid with', 'Account no.', 'Note'],
    for (final p in [...data.payments]..sort((a, b) => a.cycle.compareTo(b.cycle)))
      if (data.bill(p.billId) case final b?)
        [
          isoDate(p.cycle),
          p.skipped ? '' : isoDate(p.paidOn),
          b.name,
          b.category.en,
          p.skipped ? '' : p.amount.toStringAsFixed(2),
          kwh[(b.id, p.cycle)]?.toString() ?? '',
          p.skipped ? 'Skipped' : (p.auto ? 'Auto-debit' : 'Paid'),
          p.method?.en ?? '',
          b.accountNo ?? '',
          p.note ?? '',
        ],
  ];
  return '\uFEFF${rows.map((r) => r.map(_field).join(',')).join('\r\n')}\r\n';
}

String _field(String s) => s.contains(RegExp(r'[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
