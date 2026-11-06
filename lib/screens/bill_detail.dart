import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../services/calendar_export.dart';
import '../services/scanner.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/photo.dart';
import '../ui/widgets.dart';

class BillDetailScreen extends ConsumerWidget {
  const BillDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final bill = ledger.data.bill(id);
    if (bill == null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(t('This bill was deleted.', 'Nabura na ang bill na ito.'))));
    }
    final theme = Theme.of(context);
    final next = bill.archived ? null : ledger.nextOpen(bill);
    final payments = ledger.paymentsOf(bill.id);
    final statements = ledger.data.statements.where((s) => s.billId == bill.id).toList();
    final electric = bill.category == BillCategory.electricity;

    return Scaffold(
      appBar: AppBar(
        leading: homeLeading(context),
        title: Text(bill.name),
        actions: [
          IconButton(
            tooltip: t('Edit', 'I-edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/bill/${bill.id}/edit'),
          ),
        ],
      ),
      body: Centered(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    CategoryAvatar(icon: bill.category.icon, color: bill.category.color, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(bill.category.label(t.filipino), style: theme.textTheme.labelLarge),
                        Text(
                          [
                            everyLabel(bill.everyMonths, t),
                            if (bill.autoDebit) t('Auto-debit', 'Auto-debit'),
                            if (bill.accountNo != null) '#${bill.accountNo}',
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ]),
                    ),
                  ]),
                  const Divider(height: 28),
                  if (next == null)
                    Text(bill.archived ? t('Archived', 'Naka-archive') : t('All paid', 'Bayad na lahat'),
                        style: theme.textTheme.titleMedium)
                  else ...[
                    Text(t('Next bill', 'Susunod na bill'), style: theme.textTheme.labelMedium),
                    const SizedBox(height: 4),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(
                        child: Text(
                          next.amount == null ? t('Amount not set', 'Wala pang halaga') : (next.isEstimate ? '~${peso(next.amount!)}' : peso(next.amount!)),
                          style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(dueLabel(next.due, ledger.today, t),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: next.due.isBefore(ledger.today) ? theme.colorScheme.error : theme.colorScheme.primary,
                          )),
                    ]),
                    Text(
                      [
                        longDate(next.due, t),
                        if (next.isEstimate) t('estimate from recent bills', 'tantiya mula sa mga huling bill'),
                        if (next.statement?.kwh != null) '${next.statement!.kwh} kWh',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.check),
                        label: Text(t('Mark paid', 'Bayad na')),
                        onPressed: () => showPaySheet(context, ref, next),
                      ),
                      if (bill.varies)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_note),
                          label: Text(next.statement == null ? t('Enter bill', 'Ilagay ang bill') : t('Edit bill', 'I-edit ang bill')),
                          onPressed: () => showStatementSheet(context, ref, next),
                        ),
                      if (Scanner.supported)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.document_scanner_outlined),
                          label: Text(t('Scan', 'I-scan')),
                          onPressed: () => context.push('/scan?bill=${bill.id}'),
                        ),
                      if (electric)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.calculate_outlined),
                          label: Text(t('Estimate', 'Tantiyahin')),
                          onPressed: () => context.push('/estimate?bill=${bill.id}'),
                        ),
                    ]),
                  ],
                ]),
              ),
            ),
            if (next?.statement?.photoPath != null) ...[
              const SizedBox(height: 12),
              BillPhoto(path: next!.statement!.photoPath!),
            ],
            if (payments.where((p) => !p.skipped).length >= 2) ...[
              SectionHeader(t('Last 12 bills', 'Huling 12 bill')),
              Card(child: Padding(padding: const EdgeInsets.fromLTRB(8, 20, 16, 8), child: _BillChart(payments: payments, electric: electric, statements: statements))),
            ],
            SectionHeader(
              t('Payments', 'Mga bayad'),
              trailing: TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(t('Add to calendar', 'Sa calendar')),
                onPressed: () => exportCalendar(ref, bills: [bill], renewals: const [], name: '${bill.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}.ics'),
              ),
            ),
            if (payments.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(t('No payments yet.', 'Wala pang bayad.'), style: theme.textTheme.bodyMedium),
              )
            else
              Card(
                child: Column(children: [
                  for (final p in payments.take(36)) _PaymentRow(payment: p, bill: bill),
                ]),
              ),
            if (bill.notes != null) ...[
              SectionHeader(t('Notes', 'Tala')),
              Card(child: Padding(padding: const EdgeInsets.all(16), child: SelectableText(bill.notes!))),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentRow extends ConsumerWidget {
  const _PaymentRow({required this.payment, required this.bill});
  final Payment payment;
  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = payment;
    final ledger = ref.watch(ledgerProvider);
    final kwh = ledger.statementFor(bill, p.cycle)?.kwh;
    return ListTile(
      dense: true,
      title: Text(p.skipped ? t('Skipped', 'Nilaktawan') : peso(p.amount)),
      subtitle: Text([
        t('Due ${shortDate(p.cycle, t, today: ledger.today)}', 'Due ${shortDate(p.cycle, t, today: ledger.today)}'),
        if (!p.skipped) t('paid ${shortDate(p.paidOn, t, today: ledger.today)}', 'binayaran ${shortDate(p.paidOn, t, today: ledger.today)}'),
        if (p.auto) t('auto-debit', 'auto-debit'),
        if (p.method != null) p.method!.label(t.filipino),
        if (kwh != null) '$kwh kWh',
        ?p.note,
      ].join(' · ')),
      trailing: IconButton(
        tooltip: t('Undo payment', 'Bawiin ang bayad'),
        icon: const Icon(Icons.undo, size: 20),
        onPressed: () {
          final store = ref.read(storeProvider.notifier);
          store.deletePayment(p.id);
          toast(
            context,
            t('Payment removed', 'Inalis ang bayad'),
            action: SnackBarAction(label: t('Undo', 'Ibalik'), onPressed: () => store.restorePayment(p)),
          );
        },
      ),
    );
  }
}

class _BillChart extends ConsumerWidget {
  const _BillChart({required this.payments, required this.electric, required this.statements});
  final List<Payment> payments;
  final bool electric;
  final List<Statement> statements;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final scheme = Theme.of(context).colorScheme;
    final shown = payments.where((p) => !p.skipped).take(12).toList().reversed.toList();
    final maxY = shown.fold<double>(0, (m, p) => p.amount > m ? p.amount : m) * 1.15;
    return SizedBox(
      height: 180,
      child: BarChart(BarChartData(
        maxY: maxY == 0 ? 1 : maxY,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (v, meta) => v == meta.max
                  ? const SizedBox.shrink()
                  : Text(pesoShort(v), style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, _) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(monthName(shown[v.toInt()].cycle, t, short: true), style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
              ),
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => scheme.inverseSurface,
            getTooltipItem: (group, _, rod, _) {
              final p = shown[group.x];
              final kwh = statements.where((s) => s.cycle == p.cycle).firstOrNull?.kwh;
              return BarTooltipItem(
                '${peso(p.amount)}${kwh == null ? '' : '\n$kwh kWh'}',
                TextStyle(color: scheme.onInverseSurface, fontWeight: FontWeight.w600),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < shown.length; i++)
            BarChartGroupData(x: i, barRods: [
              BarChartRodData(
                toY: shown[i].amount,
                width: 16,
                color: i == shown.length - 1 ? scheme.primary : scheme.primary.withValues(alpha: 0.45),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ]),
        ],
      )),
    );
  }
}
