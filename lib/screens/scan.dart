import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../logic/bill_parser.dart';
import '../logic/schedule.dart';
import '../models/models.dart';
import '../services/scanner.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/photo.dart';
import '../ui/widgets.dart';

const _newBill = '__new__';

/// Photograph a bill, read it on the device, and let the user check what was
/// read before saving it as this cycle's bill (or as a payment).
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, this.billId});
  final String? billId;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  bool _busy = false;
  BillScan? _scan;
  String? _error;

  final _amount = TextEditingController();
  final _kwh = TextEditingController();
  final _account = TextEditingController();
  final _name = TextEditingController();
  String _target = _newBill;
  DateTime _due = DateTime.now();
  bool _alreadyPaid = false;

  @override
  void dispose() {
    for (final c in [_amount, _kwh, _account, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _capture(ImageSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final scan = await Scanner.scan(source);
      if (scan == null) {
        setState(() => _busy = false);
        return;
      }
      _fill(scan);
      setState(() {
        _scan = scan;
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = '$e';
      });
    }
  }

  void _fill(BillScan scan) {
    final r = scan.result;
    final data = ref.read(storeProvider);
    _amount.text = moneyText(r.amount);
    _kwh.text = r.kwh?.toString() ?? '';
    _account.text = r.accountNo ?? '';
    _name.text = r.biller ?? '';
    _due = r.dueDate ?? ref.read(todayProvider);
    _target = widget.billId ?? _match(data, r)?.id ?? _newBill;
  }

  /// The existing bill this scan most likely belongs to.
  Bill? _match(AppData data, ScanResult r) {
    final active = data.bills.where((b) => !b.archived).toList();
    String digits(String? s) => (s ?? '').replaceAll(RegExp(r'\D'), '');
    if (r.accountNo != null) {
      for (final b in active) {
        if (digits(b.accountNo).isNotEmpty && digits(b.accountNo) == digits(r.accountNo)) return b;
      }
    }
    if (r.biller != null) {
      final key = r.biller!.split(' ').first.toLowerCase();
      for (final b in active) {
        if (b.name.toLowerCase().contains(key)) return b;
      }
    }
    if (r.category != null) {
      final same = active.where((b) => b.category == r.category).toList();
      if (same.length == 1) return same.single;
    }
    return null;
  }

  void _save() {
    final t = ref.read(trProvider);
    final amount = readMoney(_amount.text);
    if (amount == null) {
      toast(context, t('Enter the amount due', 'Ilagay ang halaga'));
      return;
    }
    final store = ref.read(storeProvider.notifier);
    final r = _scan!.result;
    var bill = _target == _newBill ? null : ref.read(storeProvider).bill(_target);
    if (bill == null) {
      bill = Bill(
        id: newId(),
        name: _name.text.trim().isEmpty ? t('New bill', 'Bagong bill') : _name.text.trim(),
        category: r.category ?? BillCategory.electricity,
        firstDue: dateOnly(_due),
        accountNo: _account.text.trim().isEmpty ? null : _account.text.trim(),
        remindDaysBefore: ref.read(settingsProvider).defaultRemindDays,
      );
      store.saveBill(bill);
    } else if (bill.accountNo == null && _account.text.trim().isNotEmpty) {
      bill = bill.copyWith(accountNo: () => _account.text.trim());
      store.saveBill(bill);
    }
    final cycle = nearestCycle(bill, _due);
    store.saveStatement(Statement(
      id: newId(),
      billId: bill.id,
      cycle: cycle,
      amount: amount,
      dueDate: dateOnly(_due) == cycle ? null : dateOnly(_due),
      kwh: int.tryParse(_kwh.text),
      periodStart: r.periodStart,
      periodEnd: r.periodEnd,
      photoPath: _scan!.photoPath,
      scanned: true,
    ));
    if (_alreadyPaid) store.markPaid(bill, cycle, amount: amount);
    toast(context, t('Saved ${bill.name}: ${peso(amount)} due ${shortDate(_due, t)}', 'Na-save ang ${bill.name}: ${peso(amount)}, due ${shortDate(_due, t)}'));
    context.pushReplacement('/bill/${bill.id}');
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final scan = _scan;
    return Scaffold(
      appBar: AppBar(leading: homeLeading(context), title: Text(scan == null ? t('Scan a bill', 'I-scan ang bill') : t('Check what was read', 'Suriin ang nabasa'))),
      body: Centered(
        maxWidth: 640,
        child: !Scanner.supported
            ? EmptyState(
                icon: Icons.phone_android,
                title: t('Scanning needs the phone app', 'Kailangan ang phone app sa pag-scan'),
                body: t('Bill scanning reads the photo on your phone, so it works in the Android and iOS app, not in the browser.',
                    'Sa phone mismo binabasa ang litrato, kaya gumagana ito sa Android at iOS app, hindi sa browser.'),
              )
            : _busy
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(t('Reading the bill…', 'Binabasa ang bill…')),
                    ]),
                  )
                : scan == null
                    ? _pickSource(t)
                    : _review(t, scan),
      ),
    );
  }

  Widget _pickSource(Tr t) {
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.document_scanner_outlined, size: 40, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(t('Photograph your bill', 'Kunan ng litrato ang bill'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              t(
                'Lay it flat in good light and fit the whole page. Bayarin reads the amount, due date, kWh and account number on your phone; the photo never leaves it.',
                'Ilapag nang patag sa maliwanag at kunan ang buong pahina. Babasahin ng Bayarin ang halaga, due date, kWh at account number sa phone mo; hindi lalabas ang litrato.',
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ]),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(t("Couldn't read that photo: $_error", 'Hindi nabasa ang litrato: $_error'), style: TextStyle(color: theme.colorScheme.error)),
      ],
      const SizedBox(height: 20),
      FilledButton.icon(
        icon: const Icon(Icons.photo_camera),
        label: Text(t('Take a photo', 'Kumuha ng litrato')),
        onPressed: () => _capture(ImageSource.camera),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.photo_library_outlined),
        label: Text(t('Choose from gallery', 'Pumili sa gallery')),
        onPressed: () => _capture(ImageSource.gallery),
      ),
    ]);
  }

  Widget _review(Tr t, BillScan scan) {
    final theme = Theme.of(context);
    final r = scan.result;
    final bills = ref.watch(storeProvider).bills.where((b) => !b.archived).toList();
    final targetBill = _target == _newBill ? null : bills.where((b) => b.id == _target).firstOrNull;
    final electric = (targetBill?.category ?? r.category) == BillCategory.electricity || _kwh.text.isNotEmpty;
    final missed = [
      if (r.amount == null) t('amount', 'halaga'),
      if (r.dueDate == null) t('due date', 'due date'),
    ];

    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      BillPhoto(path: scan.photoPath, height: 140),
      const SizedBox(height: 12),
      Card(
        color: missed.isEmpty ? theme.colorScheme.primaryContainer : theme.colorScheme.tertiaryContainer,
        child: ListTile(
          leading: Icon(missed.isEmpty ? Icons.check_circle_outline : Icons.info_outline),
          title: Text(missed.isEmpty
              ? t('Read it. Check the numbers before saving.', 'Nabasa na. Suriin muna bago i-save.')
              : t("Couldn't find the ${missed.join(' or ')}. Fill it in below.", 'Hindi makita ang ${missed.join(' o ')}. Ilagay sa ibaba.')),
          subtitle: r.periodStart != null && r.periodEnd != null
              ? Text(t('Billing period ${shortDate(r.periodStart!, t)} – ${shortDate(r.periodEnd!, t)}',
                  'Billing period ${shortDate(r.periodStart!, t)} – ${shortDate(r.periodEnd!, t)}'))
              : null,
        ),
      ),
      const SizedBox(height: 20),
      DropdownButtonFormField<String>(
        initialValue: _target,
        isExpanded: true,
        decoration: InputDecoration(labelText: t('Which bill?', 'Aling bill?')),
        items: [
          for (final b in bills)
            DropdownMenuItem(
              value: b.id,
              child: Row(children: [
                Icon(b.category.icon, size: 20, color: b.category.color),
                const SizedBox(width: 12),
                Flexible(child: Text(b.name, overflow: TextOverflow.ellipsis)),
              ]),
            ),
          DropdownMenuItem(value: _newBill, child: Row(children: [const Icon(Icons.add, size: 20), const SizedBox(width: 12), Text(t('New bill', 'Bagong bill'))])),
        ],
        onChanged: (v) => setState(() => _target = v!),
      ),
      if (_target == _newBill) ...[
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: t('Bill name', 'Pangalan ng bill'), hintText: 'Meralco'),
        ),
      ],
      const SizedBox(height: 16),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: moneyInput,
        decoration: InputDecoration(labelText: t('Total amount due', 'Kabuuang babayaran'), prefixText: '₱ '),
      ),
      const SizedBox(height: 16),
      DateField(label: t('Due date', 'Due date'), value: _due, t: t, onChanged: (d) => setState(() => _due = d)),
      if (electric) ...[
        const SizedBox(height: 16),
        TextField(
          controller: _kwh,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: t('kWh used', 'kWh na nagamit'), suffixText: 'kWh'),
        ),
      ],
      const SizedBox(height: 16),
      TextField(controller: _account, decoration: InputDecoration(labelText: t('Account number', 'Account number'))),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(t('I already paid this', 'Bayad ko na ito')),
        value: _alreadyPaid,
        onChanged: (v) => setState(() => _alreadyPaid = v),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _save, child: Text(t('Save', 'I-save'))),
      const SizedBox(height: 8),
      TextButton(onPressed: () => setState(() => _scan = null), child: Text(t('Retake photo', 'Kunan ulit'))),
      const SizedBox(height: 8),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(t('Text Bayarin read', 'Tekstong nabasa'), style: theme.textTheme.labelLarge),
        children: [SelectableText(scan.text.isEmpty ? '—' : scan.text, style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'))],
      ),
    ]);
  }
}
