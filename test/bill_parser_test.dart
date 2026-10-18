import 'package:bayarin/logic/bill_parser.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

// OCR output is line-by-line text in reading order, with the odd misread.
// These samples imitate a photographed bill; they are not real bills.
const meralco = '''
MERALCO
Manila Electric Company
JUAN DELA CRUZ
123 Mabini St., Brgy. San Isidro, Quezon City
Customer Account Number
0123456789
Billing Period Sep 12 - Oct 11, 2026
Bill Date Oct 13, 2026
Rate: 14.7424 / kWh
Your total consumption this month is 245 kWh
Previous Balance 2,105.40
Amount of Last Payment 2,105.40
Total Current Charges 3,612.08
Total Amount Due
PHP 3,612.08
Please pay on or before
Oct 27, 2026
Disconnection date Nov 3, 2026
''';

const maynilad = '''
Maynilad Water Services, Inc.
Statement of Account
Contract Account No.: 52 1234 5678
Period covered: 08/20/2026 - 09/19/2026
Current Charges P 486.50
Due Date: 10/02/2026
''';

const creditCard = '''
BDO Unibank
Credit Card Statement of Account
Statement Date 15-Oct-26
Payment Due Date 04 Nov 2026
Previous Balance 12,345.67
Total Amount Due 18.402.15
Minimum Amount Due 850.00
''';

void main() {
  test('reads a Meralco bill', () {
    final r = parseBillText(meralco);
    expect(r.biller, 'Meralco');
    expect(r.category, BillCategory.electricity);
    expect(r.amount, 3612.08);
    expect(r.dueDate, DateTime(2026, 10, 27));
    expect(r.kwh, 245);
    expect(r.periodStart, DateTime(2026, 9, 12));
    expect(r.periodEnd, DateTime(2026, 10, 11));
    expect(r.accountNo, '0123456789');
  });

  test('reads a water bill with slash dates', () {
    final r = parseBillText(maynilad);
    expect(r.biller, 'Maynilad');
    expect(r.category, BillCategory.water);
    expect(r.amount, 486.50);
    expect(r.dueDate, DateTime(2026, 10, 2));
    expect(r.periodStart, DateTime(2026, 8, 20));
    expect(r.periodEnd, DateTime(2026, 9, 19));
    expect(r.accountNo, '5212345678');
    expect(r.kwh, isNull);
  });

  test('reads a credit card statement, including a comma misread as a dot', () {
    final r = parseBillText(creditCard);
    expect(r.biller, 'BDO Credit Card');
    expect(r.amount, 18402.15);
    expect(r.dueDate, DateTime(2026, 11, 4));
  });

  test('a billing period that crosses the new year', () {
    final r = parseBillText('Billing Period: Dec 12 - Jan 11, 2027');
    expect(r.periodStart, DateTime(2026, 12, 12));
    expect(r.periodEnd, DateTime(2027, 1, 11));
  });

  test('falls back to the largest amount when nothing is labelled', () {
    final r = parseBillText('Converge ICT\n1,299.00\n15.00\n1,314.00');
    expect(r.biller, 'Converge');
    expect(r.amount, 1314.00);
  });

  test('empty text', () {
    expect(parseBillText('').isEmpty, isTrue);
  });

  test('datesIn handles common formats', () {
    expect(datesIn('Oct 5, 2026'), [DateTime(2026, 10, 5)]);
    expect(datesIn('5 October 2026'), [DateTime(2026, 10, 5)]);
    expect(datesIn('2026-10-05'), [DateTime(2026, 10, 5)]);
    expect(datesIn('25/10/2026'), [DateTime(2026, 10, 25)]);
    expect(datesIn('Feb 30, 2026'), isEmpty);
  });

  test('textFromBoxes pairs labels with values on a tilted photo', () {
    // Page rotated so the right side sits higher: slope -0.045 (about 2.5°).
    const tilt = -0.045;
    TextBox box(double x, double y, String text, {double w = 300}) =>
        (left: x, top: y + tilt * x, width: w, height: 30, text: text, slope: tilt);
    final boxes = [
      box(60, 400, 'Customer Account Number', w: 360),
      box(1060, 400, '0123456789', w: 160),
      box(60, 458, 'Billing Period'),
      box(900, 458, 'Sep 12 - Oct 11, 2026'),
      box(60, 700, 'Total Amount Due'),
      box(900, 690, 'PHP 3,612.08', w: 320),
      box(60, 800, 'Please pay on or before', w: 340),
      box(1000, 800, 'Oct 27, 2026', w: 200),
    ];
    final rows = textFromBoxes(boxes).split('\n');
    expect(rows, [
      'Customer Account Number  0123456789',
      'Billing Period  Sep 12 - Oct 11, 2026',
      'Total Amount Due  PHP 3,612.08',
      'Please pay on or before  Oct 27, 2026',
    ]);
    final r = parseBillText(rows.join('\n'));
    expect(r.amount, 3612.08);
    expect(r.dueDate, DateTime(2026, 10, 27));
    expect(r.accountNo, '0123456789');
  });
}
