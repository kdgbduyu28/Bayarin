import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/insights.dart';
import '../models/models.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

/// A year's bills: the total, the biggest ones, and the change from the year
/// before.
class YearScreen extends ConsumerStatefulWidget {
  const YearScreen({super.key});

  @override
  ConsumerState<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends ConsumerState<YearScreen> {
  int? _year;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final data = ref.watch(storeProvider);
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context);
    final years = {for (final p in data.payments) if (!p.skipped) p.cycle.year};
    final first = years.isEmpty ? today.year : years.reduce((a, b) => a < b ? a : b);
    final year = _year ?? today.year;
    final review = yearReview(data, year);

    return Scaffold(
      appBar: AppBar(leading: homeLeading(context), title: Text(t('Year in review', 'Buod ng taon'))),
      body: Centered(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            Row(children: [
              IconButton(
                tooltip: t('Previous year', 'Nakaraang taon'),
                icon: const Icon(Icons.chevron_left),
                onPressed: year > first ? () => setState(() => _year = year - 1) : null,
              ),
              Expanded(child: Text('$year', textAlign: TextAlign.center, style: theme.textTheme.titleMedium)),
              IconButton(
                tooltip: t('Next year', 'Susunod na taon'),
                icon: const Icon(Icons.chevron_right),
                onPressed: year < today.year ? () => setState(() => _year = year + 1) : null,
              ),
            ]),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(year == today.year ? t('Paid so far this year', 'Nabayaran na ngayong taon') : t('Paid in $year', 'Nabayaran noong $year'),
                      style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
                  const SizedBox(height: 6),
                  Text(pesoShort(review.total),
                      style: theme.textTheme.displaySmall?.copyWith(color: theme.colorScheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (review.months > 0) t('${pesoShort(review.monthlyAverage)} a month on average', '${pesoShort(review.monthlyAverage)} kada buwan sa average'),
                      if (review.change != null) _changeText(review.change!, review.previous!, year - 1, t),
                    ].join('\n'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                  ),
                ]),
              ),
            ),
            if (review.lines.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(t('No payments recorded for $year.', 'Walang naitalang bayad noong $year.'), textAlign: TextAlign.center),
              )
            else ...[
              SectionHeader(t('By bill', 'Bawat bill')),
              Card(
                child: Column(children: [
                  for (final l in review.lines)
                    ListTile(
                      leading: CategoryAvatar(
                        icon: l.bill?.category.icon ?? BillCategory.other.icon,
                        color: l.bill?.category.color ?? BillCategory.other.color,
                        size: 36,
                      ),
                      title: Text(l.bill?.name ?? t('Deleted bill', 'Nabura na bill')),
                      subtitle: Text([
                        t('${(l.total / review.total * 100).round()}% of the year', '${(l.total / review.total * 100).round()}% ng taon'),
                        if (l.change != null)
                          '${l.change! >= 0 ? '+' : '−'}${(l.change!.abs() * 100).round()}% ${t('vs ${year - 1}', 'kumpara sa ${year - 1}')}',
                      ].join(' · ')),
                      trailing: Text(peso(l.total), style: theme.textTheme.titleSmall),
                      onTap: l.bill == null ? null : () => context.push('/bill/${l.billId}'),
                    ),
                ]),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _changeText(double change, double previous, int lastYear, Tr t) {
    final pct = '${(change.abs() * 100).round()}%';
    return change >= 0
        ? t('$pct more than $lastYear (${pesoShort(previous)})', '$pct na mas mataas kaysa $lastYear (${pesoShort(previous)})')
        : t('$pct less than $lastYear (${pesoShort(previous)})', '$pct na mas mababa kaysa $lastYear (${pesoShort(previous)})');
  }
}
