import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/insights.dart';
import '../logic/schedule.dart';
import '../models/models.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int _months = 6;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final theme = Theme.of(context);
    final totals = ledger.monthlyTotals(_months);
    final sel = (_selected ?? totals.length - 1).clamp(0, totals.length - 1);
    final month = totals[sel].month;
    final end = lastDayOfMonth(month.year, month.month);
    final paid = ledger.data.payments.where((p) => !p.skipped && !p.cycle.isBefore(month) && !p.cycle.isAfter(end)).toList()
      ..sort((a, b) => b.paidOn.compareTo(a.paidOn));

    final byCategory = <BillCategory, double>{};
    for (final p in paid) {
      final c = ledger.data.bill(p.billId)?.category ?? BillCategory.other;
      byCategory[c] = (byCategory[c] ?? 0) + p.amount;
    }
    final cats = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final monthTotal = totals[sel].total;
    // This month is still in progress, so it only counts when it is all there is.
    final past = totals.sublist(0, totals.length - 1).where((m) => m.total > 0).toList();
    final withData = past.isEmpty ? totals.where((m) => m.total > 0).toList() : past;
    final average = withData.isEmpty ? 0.0 : withData.fold<double>(0, (s, m) => s + m.total) / withData.length;
    final changes = billChanges(ledger, month.year, month.month);
    final methods = paidWith(paid);

    return Scaffold(
      appBar: AppBar(title: Text(t('History', 'Kasaysayan')), actions: [
        if (ledger.data.payments.isNotEmpty)
          IconButton(
            tooltip: t('Year in review', 'Buod ng taon'),
            icon: const Icon(Icons.auto_graph),
            onPressed: () => context.push('/year'),
          ),
      ]),
      body: ledger.data.payments.isEmpty
          ? Centered(
              child: EmptyState(
                icon: Icons.insights,
                title: t('No payments yet', 'Wala pang bayad'),
                body: t('Mark bills as paid and your spending shows up here, month by month.',
                    'Markahan ang mga bill na bayad na at makikita rito ang gastos mo kada buwan.'),
              ),
            )
          : Centered(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t('Monthly average', 'Average kada buwan'), style: theme.textTheme.labelMedium),
                        Text(pesoShort(average), style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(value: 6, label: Text(t('6 mo', '6 buwan'))),
                        ButtonSegment(value: 12, label: Text(t('12 mo', '12 buwan'))),
                      ],
                      selected: {_months},
                      onSelectionChanged: (s) => setState(() {
                        _months = s.first;
                        _selected = null;
                      }),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 24, 16, 8),
                      child: SizedBox(height: 200, child: _MonthlyChart(totals: totals, selected: sel, onSelect: (i) => setState(() => _selected = i))),
                    ),
                  ),
                  if (changes.isNotEmpty) ...[
                    SectionHeader(t('What changed', 'Ano ang nagbago')),
                    Card(
                      child: Column(children: [
                        for (final c in changes) _ChangeRow(change: c),
                      ]),
                    ),
                  ],
                  SectionHeader(
                    '${monthName(month, t)} · ${peso(monthTotal)}',
                    color: theme.colorScheme.onSurface,
                  ),
                  if (cats.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(t('Nothing paid this month.', 'Walang binayaran ngayong buwan.')),
                    )
                  else ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(children: [
                          for (final e in cats)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(children: [
                                CategoryAvatar(icon: e.key.icon, color: e.key.color, size: 32),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Expanded(child: Text(e.key.label(t.filipino), style: theme.textTheme.bodyMedium)),
                                      Text(peso(e.value), style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                                    ]),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: monthTotal == 0 ? 0 : e.value / monthTotal,
                                        minHeight: 6,
                                        color: e.key.color,
                                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                                      ),
                                    ),
                                  ]),
                                ),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                    if (methods.any((m) => m.method != null)) ...[
                      SectionHeader(t('Paid with', 'Ibinayad gamit ang')),
                      Card(
                        child: Column(children: [
                          for (final m in methods)
                            ListTile(
                              dense: true,
                              leading: Icon(
                                m.method?.icon ?? (m.auto ? Icons.autorenew : Icons.help_outline),
                                color: m.method?.color ?? theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(m.method?.label(t.filipino) ??
                                  (m.auto ? t('Auto-debit', 'Auto-debit') : t('Not recorded', 'Hindi naitala'))),
                              trailing: Text(peso(m.total), style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                            ),
                        ]),
                      ),
                    ],
                    SectionHeader(t('Payments', 'Mga bayad')),
                    Card(
                      child: Column(children: [
                        for (final p in paid)
                          Builder(builder: (context) {
                            final b = ledger.data.bill(p.billId);
                            return ListTile(
                              leading: b == null ? null : CategoryAvatar(icon: b.category.icon, color: b.category.color, size: 36),
                              title: Text(b?.name ?? t('Deleted bill', 'Nabura na bill')),
                              subtitle: Text([
                                t('paid ${shortDate(p.paidOn, t, today: ledger.today)}', 'binayaran ${shortDate(p.paidOn, t, today: ledger.today)}'),
                                if (p.auto) t('auto-debit', 'auto-debit'),
                                if (p.method != null) p.method!.label(t.filipino),
                                ?p.note,
                              ].join(' · ')),
                              trailing: Text(peso(p.amount), style: theme.textTheme.titleSmall),
                              onTap: b == null ? null : () => context.push('/bill/${b.id}'),
                            );
                          }),
                      ]),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// "₱4,210, 23% above your usual ₱3,420", with kWh for electricity.
class _ChangeRow extends ConsumerWidget {
  const _ChangeRow({required this.change});
  final BillChange change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final theme = Theme.of(context);
    final c = change;
    final up = c.ratio > 0;
    final pct = '${(c.ratio.abs() * 100).round()}%';
    final kwhPct = c.kwhRatio == null ? null : '${(c.kwhRatio!.abs() * 100).round()}%';
    final color = up ? theme.colorScheme.error : theme.colorScheme.primary;
    return ListTile(
      leading: CategoryAvatar(icon: c.bill.category.icon, color: c.bill.category.color, size: 36),
      title: Text(c.bill.name),
      subtitle: Text([
        up
            ? t('${peso(c.amount)}, $pct above your usual ${pesoShort(c.usual)}',
                '${peso(c.amount)}, $pct na mas mataas sa karaniwang ${pesoShort(c.usual)}')
            : t('${peso(c.amount)}, $pct below your usual ${pesoShort(c.usual)}',
                '${peso(c.amount)}, $pct na mas mababa sa karaniwang ${pesoShort(c.usual)}'),
        if (kwhPct != null)
          c.kwhRatio! > 0
              ? t('${c.kwh} kWh, $kwhPct more power used', '${c.kwh} kWh, $kwhPct na mas maraming kuryente')
              : t('${c.kwh} kWh, $kwhPct less power used', '${c.kwh} kWh, $kwhPct na mas kaunting kuryente'),
      ].join('\n')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(up ? Icons.trending_up : Icons.trending_down, color: color, size: 20),
        const SizedBox(width: 4),
        Text('${up ? '+' : '−'}$pct', style: theme.textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
      ]),
      onTap: () => context.push('/bill/${c.bill.id}'),
    );
  }
}

class _MonthlyChart extends ConsumerWidget {
  const _MonthlyChart({required this.totals, required this.selected, required this.onSelect});
  final List<({DateTime month, double total})> totals;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final scheme = Theme.of(context).colorScheme;
    final budget = ref.watch(settingsProvider.select((s) => s.monthlyBudget));
    final maxY = totals.fold<double>(budget ?? 0, (m, e) => e.total > m ? e.total : m) * 1.15;
    return BarChart(BarChartData(
      maxY: maxY == 0 ? 1 : maxY,
      extraLinesData: ExtraLinesData(horizontalLines: [
        if (budget != null)
          HorizontalLine(
            y: budget,
            color: scheme.error.withValues(alpha: 0.7),
            strokeWidth: 1.5,
            dashArray: [6, 4],
            label: HorizontalLineLabel(
              show: true,
              alignment: Alignment.topRight,
              style: TextStyle(fontSize: 10, color: scheme.error, fontWeight: FontWeight.w600),
              labelResolver: (_) => t('Budget', 'Budget'),
            ),
          ),
      ]),
      gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant, strokeWidth: 0.5)),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 52,
            getTitlesWidget: (v, meta) =>
                v == meta.max ? const SizedBox.shrink() : Text(pesoShort(v), style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (v, _) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                monthName(totals[v.toInt()].month, t, short: true),
                style: TextStyle(
                  fontSize: 11,
                  color: v.toInt() == selected ? scheme.primary : scheme.onSurfaceVariant,
                  fontWeight: v.toInt() == selected ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
        ),
      ),
      barTouchData: BarTouchData(
        handleBuiltInTouches: false,
        touchCallback: (event, response) {
          final i = response?.spot?.touchedBarGroupIndex;
          if (event is FlTapUpEvent && i != null) onSelect(i);
        },
      ),
      barGroups: [
        for (var i = 0; i < totals.length; i++)
          BarChartGroupData(x: i, barRods: [
            BarChartRodData(
              toY: totals[i].total,
              width: totals.length > 6 ? 14 : 24,
              color: (budget != null && totals[i].total > budget ? scheme.error : scheme.primary)
                  .withValues(alpha: i == selected ? 1 : 0.35),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
            ),
          ]),
      ],
    ));
  }
}
