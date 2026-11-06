import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/models.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/widgets.dart';

class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final active = ledger.activeBills
      ..sort((a, b) {
        final na = ledger.nextOpen(a)?.due, nb = ledger.nextOpen(b)?.due;
        if (na == null) return 1;
        if (nb == null) return -1;
        return na.compareTo(nb);
      });
    final archived = ledger.data.bills.where((b) => b.archived).toList();
    final monthlyFixed = active
        .where((b) => b.amount != null && b.everyMonths > 0)
        .fold<double>(0, (s, b) => s + b.amount! / b.everyMonths);

    return Scaffold(
      appBar: AppBar(title: Text(t('Bills', 'Mga bill')), actions: [
        IconButton(
          tooltip: t('Calendar', 'Kalendaryo'),
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: () => context.push('/calendar'),
        ),
      ]),
      floatingActionButton: FloatingActionButton(
        tooltip: t('Add', 'Dagdag'),
        onPressed: () => showAddMenu(context, ref),
        child: const Icon(Icons.add),
      ),
      body: active.isEmpty && archived.isEmpty
          ? Centered(
              child: EmptyState(
                icon: Icons.receipt_long,
                title: t('No bills yet', 'Wala pang bill'),
                body: t('Add the bills you pay every month.', 'Idagdag ang mga bill na binabayaran mo buwan-buwan.'),
                actions: [
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: Text(t('Add a bill', 'Magdagdag ng bill')),
                    onPressed: () => context.push('/bill/new'),
                  ),
                ],
              ),
            )
          : Centered(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  if (monthlyFixed > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text(
                        t('Fixed bills come to about ${pesoShort(monthlyFixed)} a month, plus the ones that vary.',
                            'Mga fixed na bill: mga ${pesoShort(monthlyFixed)} kada buwan, dagdag pa ang nagbabago.'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                  const SizedBox(height: 8),
                  for (final b in active) Padding(padding: const EdgeInsets.only(bottom: 8), child: _BillRow(bill: b)),
                  if (archived.isNotEmpty) ...[
                    SectionHeader(
                      t('Archived (${archived.length})', 'Naka-archive (${archived.length})'),
                      trailing: TextButton(
                        onPressed: () => setState(() => _showArchived = !_showArchived),
                        child: Text(_showArchived ? t('Hide', 'Itago') : t('Show', 'Ipakita')),
                      ),
                    ),
                    if (_showArchived)
                      for (final b in archived) Padding(padding: const EdgeInsets.only(bottom: 8), child: _BillRow(bill: b)),
                  ],
                ],
              ),
            ),
    );
  }
}

class _BillRow extends ConsumerWidget {
  const _BillRow({required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final next = bill.archived ? null : ledger.nextOpen(bill);
    final theme = Theme.of(context);
    final amount = next?.amount ?? bill.amount;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
        leading: CategoryAvatar(icon: bill.category.icon, color: bill.category.color),
        title: Text(bill.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text([
          everyLabel(bill.everyMonths, t),
          if (next != null) dueLabel(next.due, ledger.today, t),
          if (bill.archived) t('Archived', 'Naka-archive'),
          if (next == null && !bill.archived) t('Settled', 'Bayad na'),
        ].join(' · ')),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
            amount == null ? t('Varies', 'Nagbabago') : (next?.isEstimate ?? false ? '~${pesoShort(amount)}' : peso(amount)),
            style: theme.textTheme.titleSmall,
          ),
          if (bill.autoDebit) Text(t('Auto-debit', 'Auto-debit'), style: theme.textTheme.labelSmall),
        ]),
        onTap: () => context.push('/bill/${bill.id}'),
      ),
    );
  }
}
