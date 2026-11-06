import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/schedule.dart';
import '../models/models.dart';
import '../services/scanner.dart';
import '../state/store.dart';
import 'format.dart';
import 'widgets.dart';

final moneyInput = [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))];

double? readMoney(String s) => double.tryParse(s.replaceAll(',', '').trim());

String moneyText(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2));

Future<DateTime?> pickDate(BuildContext context, DateTime initial) => showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

/// A tappable field showing a date, opening the date picker.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, required this.t});
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final Tr t;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          final d = await pickDate(context, value);
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today, size: 20)),
          child: Text(longDate(value, t)),
        ),
      );
}

/// Records a payment for [cycle], with an Undo.
Future<void> showPaySheet(BuildContext context, WidgetRef ref, Cycle cycle) async {
  final t = ref.read(trProvider);
  final amount = TextEditingController(text: moneyText(cycle.amount));
  final note = TextEditingController();
  var paidOn = ref.read(todayProvider);
  final b = cycle.bill;
  var method = ref.read(ledgerProvider).lastMethod(b);

  final result = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CategoryAvatar(icon: b.category.icon, color: b.category.color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.name, style: Theme.of(c).textTheme.titleLarge),
                Text(t('For the ${shortDate(cycle.due, t)} bill', 'Para sa bill na due ${shortDate(cycle.due, t)}'),
                    style: Theme.of(c).textTheme.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 20),
          TextField(
            controller: amount,
            autofocus: cycle.amount == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: moneyInput,
            decoration: InputDecoration(
              labelText: t('Amount paid', 'Halagang binayaran'),
              prefixText: '₱ ',
              helperText: cycle.isEstimate ? t('Pre-filled with your recent average', 'Average ng mga huling bayad') : null,
            ),
          ),
          const SizedBox(height: 12),
          DateField(label: t('Paid on', 'Petsa ng bayad'), value: paidOn, t: t, onChanged: (d) => setState(() => paidOn = d)),
          const SizedBox(height: 12),
          Text(t('Paid with', 'Ibinayad gamit ang'), style: Theme.of(c).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final m in PayMethod.values)
              ChoiceChip(
                avatar: Icon(m.icon, size: 18),
                label: Text(m.label(t.filipino)),
                selected: method == m,
                onSelected: (on) => setState(() => method = on ? m : null),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            decoration: InputDecoration(labelText: t('Note (optional)', 'Tala (opsyonal)'), hintText: t('e.g. GCash ref 1234', 'hal. GCash ref 1234')),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            label: Text(t('Mark paid', 'Bayad na')),
            onPressed: () {
              if (readMoney(amount.text) == null) {
                toast(c, t('Enter the amount you paid', 'Ilagay ang halagang binayaran'));
                return;
              }
              Navigator.pop(c, 'paid');
            },
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.pop(c, 'skip'), child: Text(t('Skip this cycle', 'Laktawan ito'))),
        ]),
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  final store = ref.read(storeProvider.notifier);
  store.markPaid(
    b,
    cycle.cycle,
    amount: readMoney(amount.text) ?? 0,
    paidOn: paidOn,
    note: note.text.trim().isEmpty ? null : note.text.trim(),
    skipped: result == 'skip',
    method: method,
  );
  final saved = ref.read(storeProvider).payments.lastWhere((p) => p.billId == b.id && p.cycle == cycle.cycle);
  toast(
    context,
    result == 'skip' ? t('Skipped ${b.name}', 'Nilaktawan ang ${b.name}') : t('${b.name} paid', 'Bayad na ang ${b.name}'),
    action: SnackBarAction(label: t('Undo', 'Ibalik'), onPressed: () => store.deletePayment(saved.id)),
  );
}

/// Enters this cycle's actual bill (amount, printed due date, kWh) by hand.
Future<void> showStatementSheet(BuildContext context, WidgetRef ref, Cycle cycle, {double? amountHint, int? kwhHint}) async {
  final t = ref.read(trProvider);
  final b = cycle.bill;
  final s = cycle.statement;
  final amount = TextEditingController(text: moneyText(amountHint ?? s?.amount));
  final kwh = TextEditingController(text: (kwhHint ?? s?.kwh)?.toString() ?? '');
  var due = s?.dueDate ?? cycle.cycle;
  final electric = b.category == BillCategory.electricity;

  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(c).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t("This cycle's bill", 'Bill ngayong cycle'), style: Theme.of(c).textTheme.titleLarge),
          Text(t('What the ${b.name} statement says you owe', 'Ang nakasulat sa statement ng ${b.name}'),
              style: Theme.of(c).textTheme.bodySmall),
          const SizedBox(height: 20),
          TextField(
            controller: amount,
            autofocus: amountHint == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: moneyInput,
            decoration: InputDecoration(labelText: t('Amount due', 'Halagang babayaran'), prefixText: '₱ '),
          ),
          const SizedBox(height: 12),
          DateField(label: t('Due date on the bill', 'Due date sa bill'), value: due, t: t, onChanged: (d) => setState(() => due = d)),
          if (electric) ...[
            const SizedBox(height: 12),
            TextField(
              controller: kwh,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: t('kWh used (optional)', 'kWh na nagamit (opsyonal)'), suffixText: 'kWh'),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              if (readMoney(amount.text) == null) {
                toast(c, t('Enter the amount due', 'Ilagay ang halaga'));
                return;
              }
              Navigator.pop(c, true);
            },
            child: Text(t('Save', 'I-save')),
          ),
          if (s != null)
            TextButton(
              onPressed: () {
                ref.read(storeProvider.notifier).deleteStatement(s.id);
                Navigator.pop(c, false);
              },
              child: Text(t('Clear', 'Burahin')),
            ),
        ]),
      ),
    ),
  );
  if (ok != true) return;
  ref.read(storeProvider.notifier).saveStatement(Statement(
        id: s?.id ?? newId(),
        billId: b.id,
        cycle: cycle.cycle,
        amount: readMoney(amount.text)!,
        dueDate: due == cycle.cycle ? null : due,
        kwh: int.tryParse(kwh.text),
        periodStart: s?.periodStart,
        periodEnd: s?.periodEnd,
        photoPath: s?.photoPath,
        scanned: s?.scanned ?? false,
      ));
}

/// The "+" menu: add a bill, scan one, or add a renewal.
Future<void> showAddMenu(BuildContext context, WidgetRef ref) async {
  final t = ref.read(trProvider);
  final choice = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.document_scanner_outlined),
          title: Text(t('Scan a bill', 'I-scan ang bill')),
          subtitle: Text(Scanner.supported
              ? t('Take a photo; Bayarin reads the amount and due date', 'Kunan ng litrato; babasahin ng Bayarin ang halaga at due date')
              : t('Available in the Android and iOS app', 'Nasa Android at iOS app')),
          enabled: Scanner.supported,
          onTap: () => Navigator.pop(c, 'scan'),
        ),
        ListTile(
          leading: const Icon(Icons.add_card),
          title: Text(t('Add a bill', 'Magdagdag ng bill')),
          subtitle: Text(t('Meralco, rent, internet, credit card…', 'Meralco, upa, internet, credit card…')),
          onTap: () => Navigator.pop(c, 'bill'),
        ),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: Text(t('Add a renewal', 'Magdagdag ng renewal')),
          subtitle: Text(t('Passport, license, car registration…', 'Pasaporte, lisensya, rehistro…')),
          onTap: () => Navigator.pop(c, 'renewal'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'scan':
      context.push('/scan');
    case 'bill':
      context.push('/bill/new');
    case 'renewal':
      context.push('/renewal/new');
  }
}
