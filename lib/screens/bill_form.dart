import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/schedule.dart';
import '../models/models.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/widgets.dart';

/// Starting values for a new bill, from a preset chip or a scanned bill.
class BillPreset {
  const BillPreset(this.name, this.category, {this.amount, this.firstDue, this.accountNo, this.every = 1});
  final String name;
  final BillCategory category;
  final double? amount;
  final DateTime? firstDue;
  final String? accountNo;
  final int every;
}

const _presets = [
  BillPreset('Meralco', BillCategory.electricity),
  BillPreset('Maynilad', BillCategory.water),
  BillPreset('Manila Water', BillCategory.water),
  BillPreset('PLDT Home', BillCategory.internet),
  BillPreset('Converge', BillCategory.internet),
  BillPreset('Globe At Home', BillCategory.internet),
  BillPreset('Globe Postpaid', BillCategory.mobile),
  BillPreset('Smart Postpaid', BillCategory.mobile),
  BillPreset('Rent', BillCategory.rent),
  BillPreset('Credit card', BillCategory.creditCard),
  BillPreset('SSS', BillCategory.government),
  BillPreset('PhilHealth', BillCategory.government),
  BillPreset('Pag-IBIG', BillCategory.government),
  BillPreset('Pag-IBIG housing loan', BillCategory.loan),
  BillPreset('Netflix', BillCategory.subscription, amount: 549),
  BillPreset('Spotify', BillCategory.subscription, amount: 194),
  BillPreset('YouTube Premium', BillCategory.subscription, amount: 189),
  BillPreset('Condo dues', BillCategory.rent),
  BillPreset('Real property tax (amilyar)', BillCategory.government, every: 3),
];

class BillFormScreen extends ConsumerStatefulWidget {
  const BillFormScreen({super.key, this.id, this.preset});
  final String? id;
  final BillPreset? preset;

  @override
  ConsumerState<BillFormScreen> createState() => _BillFormScreenState();
}

class _BillFormScreenState extends ConsumerState<BillFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _amount, _account, _notes;
  late BillCategory _category;
  late bool _varies;
  late DateTime _firstDue;
  late int _every;
  late bool _autoDebit;
  late int _remind;
  Bill? _existing;
  bool _allPresets = false;

  @override
  void initState() {
    super.initState();
    _existing = widget.id == null ? null : ref.read(storeProvider).bill(widget.id!);
    final e = _existing;
    final p = widget.preset;
    final today = ref.read(todayProvider);
    _name = TextEditingController(text: e?.name ?? p?.name ?? '');
    _amount = TextEditingController(text: moneyText(e?.amount ?? p?.amount));
    _account = TextEditingController(text: e?.accountNo ?? p?.accountNo ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _category = e?.category ?? p?.category ?? BillCategory.other;
    _varies = e != null ? e.varies : (p?.amount == null && _variesByDefault(_category));
    // Editing shows the next due date rather than the first one ever.
    _firstDue = e == null ? (p?.firstDue ?? today) : (ref.read(ledgerProvider).nextOpen(e)?.cycle ?? e.firstDue);
    _every = e?.everyMonths ?? p?.every ?? 1;
    _autoDebit = e?.autoDebit ?? false;
    _remind = e?.remindDaysBefore ?? ref.read(settingsProvider).defaultRemindDays;
  }

  @override
  void dispose() {
    for (final c in [_name, _amount, _account, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  static bool _variesByDefault(BillCategory c) =>
      c == BillCategory.electricity || c == BillCategory.water || c == BillCategory.creditCard;

  void _applyPreset(BillPreset p) => setState(() {
        _name.text = p.name;
        _category = p.category;
        _every = p.every;
        _varies = p.amount == null && _variesByDefault(p.category);
        _amount.text = moneyText(p.amount);
      });

  /// True when the picked date is one of the existing schedule's own dates,
  /// so its history can stay attached. Otherwise the schedule restarts at the
  /// picked date and older payments remain only as history.
  bool get _keepsSchedule {
    final e = _existing;
    return e != null && e.everyMonths == _every && _every > 0 && nearestCycle(e, _firstDue) == dateOnly(_firstDue);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final e = _existing;
    // Keep the original schedule's history when the due day and interval
    // did not change; otherwise restart the schedule from the new date.
    final keepStart = _keepsSchedule;
    final bill = Bill(
      id: e?.id ?? newId(),
      name: _name.text.trim(),
      category: _category,
      amount: _varies ? null : readMoney(_amount.text),
      firstDue: keepStart ? e!.firstDue : dateOnly(_firstDue),
      everyMonths: _every,
      autoDebit: _autoDebit,
      remindDaysBefore: _remind,
      accountNo: _account.text.trim().isEmpty ? null : _account.text.trim(),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      archived: e?.archived ?? false,
    );
    ref.read(storeProvider.notifier).saveBill(bill);
    leave(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final editing = _existing != null;
    final dueDay = _firstDue.day;
    return Scaffold(
      appBar: AppBar(
        leading: homeLeading(context),
        title: Text(editing ? t('Edit bill', 'I-edit ang bill') : t('New bill', 'Bagong bill')),
        actions: [
          if (editing)
            PopupMenuButton<String>(
              onSelected: (v) async {
                final store = ref.read(storeProvider.notifier);
                if (v == 'archive') {
                  store.setArchived(_existing!.id, !_existing!.archived);
                  leave(context);
                } else if (v == 'delete') {
                  final ok = await confirm(
                    context,
                    title: t('Delete ${_existing!.name}?', 'Burahin ang ${_existing!.name}?'),
                    body: t('Its payment history goes too. Archive it instead to keep the history.',
                        'Mabubura rin ang kasaysayan ng bayad. I-archive na lang para maitabi.'),
                    action: t('Delete', 'Burahin'),
                    destructive: true,
                  );
                  if (ok && context.mounted) {
                    store.deleteBill(_existing!.id);
                    context.go('/bills');
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'archive', child: Text(_existing!.archived ? t('Unarchive', 'Ibalik') : t('Archive', 'I-archive'))),
                PopupMenuItem(value: 'delete', child: Text(t('Delete', 'Burahin'))),
              ],
            ),
        ],
      ),
      body: Form(
        key: _form,
        child: Centered(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (!editing) ...[
                Text(t('Quick pick', 'Mabilisang pili'), style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _allPresets ? _presets : _presets.take(8))
                    ActionChip(
                      avatar: Icon(p.category.icon, size: 18, color: p.category.color),
                      label: Text(p.name),
                      onPressed: () => _applyPreset(p),
                    ),
                  if (!_allPresets)
                    ActionChip(
                      avatar: const Icon(Icons.expand_more, size: 18),
                      label: Text(t('More', 'Higit pa')),
                      onPressed: () => setState(() => _allPresets = true),
                    ),
                ]),
                const SizedBox(height: 24),
              ],
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: t('Name', 'Pangalan'), hintText: t('e.g. Meralco', 'hal. Meralco')),
                validator: (v) => (v ?? '').trim().isEmpty ? t('Give it a name', 'Lagyan ng pangalan') : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<BillCategory>(
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('Category', 'Kategorya')),
                items: [
                  for (final c in BillCategory.values)
                    DropdownMenuItem(
                      value: c,
                      child: Row(children: [
                        Icon(c.icon, size: 20, color: c.color),
                        const SizedBox(width: 12),
                        Flexible(child: Text(c.label(t.filipino), overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                ],
                onChanged: (c) => setState(() => _category = c!),
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(t('Same amount', 'Parehong halaga')), icon: const Icon(Icons.lock_outline)),
                  ButtonSegment(value: true, label: Text(t('Changes monthly', 'Nagbabago')), icon: const Icon(Icons.trending_up)),
                ],
                selected: {_varies},
                onSelectionChanged: (s) => setState(() => _varies = s.first),
              ),
              const SizedBox(height: 12),
              if (_varies)
                Text(
                  t('Enter each bill when it arrives, scan it, or let Bayarin estimate from your past payments.',
                      'Ilagay ang bawat bill pagdating, i-scan, o hayaang tantiyahin ng Bayarin mula sa mga nakaraang bayad.'),
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                TextFormField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: moneyInput,
                  decoration: InputDecoration(labelText: t('Amount', 'Halaga'), prefixText: '₱ '),
                  validator: (v) => readMoney(v ?? '') == null ? t('Enter the amount', 'Ilagay ang halaga') : null,
                ),
              const SizedBox(height: 16),
              DateField(
                label: t('Next due date', 'Susunod na due date'),
                value: _firstDue,
                t: t,
                onChanged: (d) => setState(() => _firstDue = d),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(

                isExpanded: true,
                initialValue: _every,
                decoration: InputDecoration(
                  labelText: t('Repeats', 'Ulit'),
                  helperText: _every == 0
                      ? null
                      : t('On day $dueDay${dueDay > 28 ? ' (or the last day of shorter months)' : ''}',
                          'Tuwing ika-$dueDay${dueDay > 28 ? ' (o huling araw ng maiikling buwan)' : ''}'),
                ),
                items: [for (final m in [1, 2, 3, 6, 12, 0]) DropdownMenuItem(value: m, child: Text(everyLabel(m, t)))],
                onChanged: (v) => setState(() => _every = v!),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(

                isExpanded: true,
                initialValue: _remind,
                decoration: InputDecoration(labelText: t('Remind me', 'Paalalahanan ako')),
                items: [
                  for (final d in [0, 1, 2, 3, 5, 7, 14])
                    DropdownMenuItem(
                      value: d,
                      child: Text(d == 0
                          ? t('On the due date only', 'Sa mismong due date lang')
                          : t('$d ${d == 1 ? 'day' : 'days'} before, and on the day', '$d araw bago, at sa mismong araw')),
                    ),
                ],
                onChanged: (v) => setState(() => _remind = v!),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('Auto-debit', 'Auto-debit')),
                subtitle: Text(t('Charged automatically; Bayarin marks it paid on the due date',
                    'Awtomatikong kinakaltas; mamarkahan ng Bayarin na bayad sa due date')),
                value: _autoDebit,
                onChanged: (v) => setState(() => _autoDebit = v),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _account,
                decoration: InputDecoration(labelText: t('Account number (optional)', 'Account number (opsyonal)')),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notes,
                maxLines: 3,
                minLines: 1,
                decoration: InputDecoration(
                  labelText: t('Notes (optional)', 'Tala (opsyonal)'),
                  hintText: t('e.g. Pay via GCash > Bills > Meralco', 'hal. Bayad sa GCash > Bills > Meralco'),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _save, child: Text(t('Save', 'I-save'))),
              if (editing && !_keepsSchedule) ...[
                const SizedBox(height: 12),
                Text(
                  t('This changes the schedule, so it restarts from the date above. Past payments stay in History.',
                      'Mababago ang iskedyul kaya magsisimula ulit ito sa petsang ito. Mananatili sa Kasaysayan ang mga nakaraang bayad.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
