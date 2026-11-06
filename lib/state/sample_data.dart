import '../logic/schedule.dart';
import '../models/models.dart';
import 'store.dart';

/// A believable household around [today], for trying the app out.
AppData sampleData(DateTime today) {
  DateTime day(int monthOffset, int d) {
    final first = DateTime(today.year, today.month + monthOffset, 1);
    final last = lastDayOfMonth(first.year, first.month).day;
    return DateTime(first.year, first.month, d > last ? last : d);
  }

  Bill b(String name, BillCategory c, int dueDay, {double? amount, int every = 1, bool auto = false, int start = -5, String? account}) =>
      Bill(
        id: newId(),
        name: name,
        category: c,
        amount: amount,
        firstDue: day(start, dueDay),
        everyMonths: every,
        autoDebit: auto,
        accountNo: account,
      );

  final meralco = b('Meralco', BillCategory.electricity, 27, account: '0123456789');
  final water = b('Maynilad', BillCategory.water, 2, start: -4);
  final pldt = b('PLDT Fiber', BillCategory.internet, 15, amount: 1699);
  final globe = b('Globe Postpaid', BillCategory.mobile, 8, amount: 999, auto: true);
  final rent = b('Upa sa apartment', BillCategory.rent, 5, amount: 12000);
  final card = b('BPI Credit Card', BillCategory.creditCard, 22);
  final sss = b('SSS (voluntary)', BillCategory.government, 30, amount: 1200);
  final netflix = b('Netflix', BillCategory.subscription, 12, amount: 549, auto: true);
  final insurance = b('Car insurance', BillCategory.insurance, 3, amount: 18500, every: 12, start: 1);
  final bills = [meralco, water, pldt, globe, rent, card, sss, netflix, insurance];

  const meralcoKwh = [212, 238, 281, 305, 264];
  const waterBills = [412.50, 438.00, 466.75, 451.20];
  const cardBills = [8420.15, 12760.40, 6935.00, 15210.85, 9877.30];

  final payments = <Payment>[];
  final statements = <Statement>[];
  void paid(Bill bill, DateTime cycle, double amount, {int late = -2}) => payments.add(Payment(
        id: newId(),
        billId: bill.id,
        cycle: cycle,
        paidOn: cycle.add(Duration(days: late)),
        amount: amount,
      ));

  for (var i = 0; i < 5; i++) {
    final m = i - 5;
    final cycle = day(m, 27);
    final kwh = meralcoKwh[i];
    final amount = (kwh * 14.6 + 120).roundToDouble() + 0.35;
    statements.add(Statement(id: newId(), billId: meralco.id, cycle: cycle, amount: amount, kwh: kwh));
    paid(meralco, cycle, amount);
    paid(card, day(m, 22), cardBills[i]);
    paid(pldt, day(m, 15), 1699);
    paid(rent, day(m, 5), 12000, late: 0);
    paid(sss, day(m, 30), 1200, late: -10);
  }
  for (var i = 0; i < 4; i++) {
    paid(water, day(i - 4, 2), waterBills[i]);
  }
  // This month: rent and water are paid; Meralco's bill has arrived.
  paid(rent, day(0, 5), 12000, late: 0);
  paid(water, day(0, 2), 472.30, late: 0);
  statements.add(Statement(
    id: newId(),
    billId: meralco.id,
    cycle: day(0, 27),
    amount: 3612.08,
    kwh: 245,
    dueDate: day(0, 27),
    scanned: true,
  ));

  final renewals = [
    Renewal(id: newId(), kind: RenewalKind.driversLicense, name: "Driver's license", expiresOn: day(1, 18), remindDaysBefore: 60),
    Renewal(
      id: newId(),
      kind: RenewalKind.carRegistration,
      name: 'Vios (NBC 1234)',
      plate: 'NBC 1234',
      expiresOn: DateTime(today.year + (today.month > 4 ? 1 : 0), 4, 7),
      remindDaysBefore: 30,
    ),
    Renewal(id: newId(), kind: RenewalKind.passport, name: 'Passport', expiresOn: DateTime(today.year + 3, 2, 14), remindDaysBefore: 270),
    Renewal(id: newId(), kind: RenewalKind.nbiClearance, name: 'NBI clearance', expiresOn: day(0, 1), remindDaysBefore: 30),
  ];

  // Auto-debit history gets filled in by the store on load.
  return AppData(bills: bills, payments: payments, statements: statements, renewals: renewals, sample: true);
}
