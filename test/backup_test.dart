import 'package:bayarin/logic/backup.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 11, 2);
  final bill = Bill(id: 'b', name: 'PLDT', category: BillCategory.internet, firstDue: DateTime(2026, 1, 15), amount: 1699);
  Payment pay(int month, {bool auto = false}) =>
      Payment(id: '$month', billId: 'b', cycle: DateTime(2026, month, 15), paidOn: DateTime(2026, month, 14), amount: 1699, auto: auto);
  final data = AppData(bills: [bill], payments: [pay(7), pay(8), pay(9), pay(10)]);

  test('suggests a first backup once a few payments are recorded', () {
    expect(backupDue(data, today), isTrue);
    expect(backupDue(AppData(bills: [bill], payments: [pay(9), pay(10)]), today), isFalse);
    expect(backupDue(const AppData(), today), isFalse);
    expect(backupDue(AppData(bills: [bill], payments: [pay(8, auto: true), pay(9, auto: true), pay(10, auto: true)]), today), isFalse,
        reason: 'auto-debit payments can be worked out again');
  });

  test('waits a month after the last backup, and for payments since it', () {
    expect(backupDue(data, today, lastBackup: DateTime(2026, 10, 20)), isFalse);
    expect(backupDue(data, today, lastBackup: DateTime(2026, 9, 1)), isFalse, reason: 'only two payments since');
    expect(backupDue(data, today, lastBackup: DateTime(2026, 8, 1)), isTrue);
  });

  test('sample data is never worth a backup', () {
    final sample = AppData(bills: data.bills, payments: data.payments, sample: true);
    expect(backupDue(sample, today), isFalse);
    expect(AppData.fromJson(sample.toJson()).sample, isTrue);
    expect(sample.copyWith(payments: []).sample, isTrue);
    expect(data.toJson().containsKey('sample'), isFalse);
  });

  test('Later hides it until the snooze date', () {
    expect(backupDue(data, today, snoozedUntil: DateTime(2026, 11, 20)), isFalse);
    expect(backupDue(data, today, snoozedUntil: today), isTrue);
  });
}
