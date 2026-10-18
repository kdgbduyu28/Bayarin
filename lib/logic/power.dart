// Electricity bill estimates from the data Presyo publishes
// (presyo.pages.dev/data/power/...).

/// One month of Meralco's published typical residential bills.
class MeralcoMonth {
  const MeralcoMonth({required this.month, required this.points});

  /// "2026-09".
  final String month;

  /// (kWh, total bill in pesos), ascending by kWh.
  final List<(int, double)> points;

  factory MeralcoMonth.fromJson(Map<String, dynamic> j) {
    final pts = <(int, double)>[
      for (final p in (j['regular'] as List?) ?? const [])
        (((p as List)[0] as num).toInt(), (p[1] as num).toDouble()),
    ]
      ..removeWhere((p) => p.$1 <= 0)
      ..sort((a, b) => a.$1.compareTo(b.$1));
    return MeralcoMonth(month: j['month'] as String, points: pts);
  }

  /// Estimated bill for [kwh], interpolating between the published points.
  /// Below the first point the bill scales linearly from zero; above the last
  /// it continues at the last segment's rate.
  double estimate(num kwh) {
    if (points.isEmpty || kwh <= 0) return 0;
    final first = points.first;
    if (kwh <= first.$1) return first.$2 * kwh / first.$1;
    for (var i = 1; i < points.length; i++) {
      final (k1, b1) = points[i - 1];
      final (k2, b2) = points[i];
      if (kwh <= k2) return b1 + (b2 - b1) * (kwh - k1) / (k2 - k1);
    }
    if (points.length == 1) return first.$2 * kwh / first.$1;
    final (k1, b1) = points[points.length - 2];
    final (k2, b2) = points.last;
    return b2 + (b2 - b1) / (k2 - k1) * (kwh - k2);
  }

  /// Effective all-in rate per kWh at [kwh].
  double rateAt(num kwh) => kwh <= 0 ? 0 : estimate(kwh) / kwh;
}

/// The latest month in Presyo's meralco.json.
MeralcoMonth? latestMeralco(Map<String, dynamic> json) {
  final months = (json['months'] as List?) ?? const [];
  if (months.isEmpty) return null;
  final parsed = months.map((m) => MeralcoMonth.fromJson(Map<String, dynamic>.from(m as Map))).toList()
    ..sort((a, b) => a.month.compareTo(b.month));
  return parsed.last;
}

/// An electric utility's latest average residential rate per kWh.
class UtilityRate {
  const UtilityRate({required this.id, required this.name, required this.rate, required this.month});
  final String id;
  final String name;
  final double rate;
  final String month;
}

/// Utilities in one of Presyo's regional power files, with their most recent
/// non-empty rate.
List<UtilityRate> utilityRates(Map<String, dynamic> json) {
  final periods = ((json['periods'] as List?) ?? const []).cast<String>();
  final out = <UtilityRate>[];
  for (final u in (json['utilities'] as List?) ?? const []) {
    final m = Map<String, dynamic>.from(u as Map);
    final series = (m['s'] as List).map((v) => (v as num?)?.toDouble()).toList();
    for (var i = series.length - 1; i >= 0; i--) {
      if (series[i] != null) {
        out.add(UtilityRate(
          id: m['id'] as String,
          name: (m['name'] as String?) ?? m['id'] as String,
          rate: series[i]!,
          month: i < periods.length ? periods[i] : '',
        ));
        break;
      }
    }
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

/// PSGC region codes Presyo uses for its regional files.
const regions = <String, String>{
  '130000000': 'NCR (Metro Manila)',
  '140000000': 'CAR (Cordillera)',
  '010000000': 'Region I – Ilocos',
  '020000000': 'Region II – Cagayan Valley',
  '030000000': 'Region III – Central Luzon',
  '040000000': 'Region IV-A – CALABARZON',
  '170000000': 'MIMAROPA',
  '050000000': 'Region V – Bicol',
  '060000000': 'Region VI – Western Visayas',
  '070000000': 'Region VII – Central Visayas',
  '080000000': 'Region VIII – Eastern Visayas',
  '090000000': 'Region IX – Zamboanga Peninsula',
  '100000000': 'Region X – Northern Mindanao',
  '110000000': 'Region XI – Davao',
  '120000000': 'Region XII – SOCCSKSARGEN',
  '160000000': 'Caraga',
  '150000000': 'BARMM',
};
