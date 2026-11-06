import '../models/models.dart';

/// Whether [b] matches a search: every word of [query] appears in its name,
/// category (English or Filipino), account number or notes, ignoring case;
/// account numbers also match without their spaces and dashes.
bool billMatches(Bill b, String query, {BillCategory? category}) {
  if (category != null && b.category != category) return false;
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final account = b.accountNo ?? '';
  final haystack = [
    b.name,
    b.category.en,
    b.category.fil,
    account,
    account.replaceAll(RegExp(r'[\s-]'), ''),
    ?b.notes,
  ].join(' ').toLowerCase();
  return words.every(haystack.contains);
}
