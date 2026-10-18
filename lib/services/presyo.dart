import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../logic/power.dart';
import '../state/store.dart';

/// Electricity rates come from Presyo (presyo.pages.dev), the price monitor
/// that parses Meralco's monthly bill tables and DOE's utility rates.
const presyoBase = 'https://presyo.pages.dev/data';

/// Fetches a Presyo JSON file, falling back to the last copy saved on the
/// device when offline.
Future<Map<String, dynamic>> _load(Ref ref, String path) async {
  final prefs = ref.read(prefsProvider);
  final key = 'bayarin.presyo.$path';
  try {
    final r = await http.get(Uri.parse('$presyoBase/$path')).timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    await prefs.setString(key, r.body);
    return jsonDecode(r.body) as Map<String, dynamic>;
  } catch (_) {
    final saved = prefs.getString(key);
    if (saved != null) return jsonDecode(saved) as Map<String, dynamic>;
    rethrow;
  }
}

final meralcoProvider = FutureProvider<MeralcoMonth?>((ref) async => latestMeralco(await _load(ref, 'power/meralco.json')));

final utilityRatesProvider = FutureProvider.family<List<UtilityRate>, String>(
  (ref, region) async => utilityRates(await _load(ref, 'power/$region.json')),
);
