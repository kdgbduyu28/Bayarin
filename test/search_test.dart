import 'package:bayarin/logic/search.dart';
import 'package:bayarin/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final meralco = Bill(
    id: 'm',
    name: 'Meralco bahay',
    category: BillCategory.electricity,
    firstDue: DateTime(2026, 1, 27),
    accountNo: '0123-456 789',
    notes: 'Under Lola',
  );

  test('matches name, category in either language, account number and notes', () {
    expect(billMatches(meralco, ''), isTrue);
    expect(billMatches(meralco, 'MERALCO'), isTrue);
    expect(billMatches(meralco, 'kuryente'), isTrue);
    expect(billMatches(meralco, 'electricity'), isTrue);
    expect(billMatches(meralco, '0123456789'), isTrue);
    expect(billMatches(meralco, '456 789'), isTrue);
    expect(billMatches(meralco, 'lola bahay'), isTrue);
    expect(billMatches(meralco, 'meralco tubig'), isFalse, reason: 'every word must match');
  });

  test('a category filter narrows further', () {
    expect(billMatches(meralco, '', category: BillCategory.electricity), isTrue);
    expect(billMatches(meralco, 'meralco', category: BillCategory.water), isFalse);
  });
}
