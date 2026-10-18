import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/lto.dart';
import '../logic/schedule.dart';
import '../models/models.dart';
import '../services/calendar_export.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/widgets.dart';

class RenewalsScreen extends ConsumerWidget {
  const RenewalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final all = [...ledger.data.renewals]..sort((a, b) => a.expiresOn.compareTo(b.expiresOn));
    final soon = all.where((r) => daysBetween(ledger.today, r.expiresOn) <= r.remindDaysBefore).toList();
    final rest = all.where((r) => !soon.contains(r)).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(t('Renewals', 'Mga renewal')),
        actions: [
          if (all.isNotEmpty)
            IconButton(
              tooltip: t('Add all to calendar', 'Idagdag lahat sa calendar'),
              icon: const Icon(Icons.event),
              onPressed: () => exportCalendar(ref, bills: const [], name: 'bayarin-renewals.ics'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: t('Add a renewal', 'Magdagdag ng renewal'),
        onPressed: () => context.push('/renewal/new'),
        child: const Icon(Icons.add),
      ),
      body: all.isEmpty
          ? Centered(
              child: EmptyState(
                icon: Icons.badge_outlined,
                title: t('Track what expires', 'Bantayan ang mag-e-expire'),
                body: t(
                  "Passport, driver's license, car registration, PRC license, NBI clearance, insurance. Bayarin warns you early enough to book an appointment.",
                  'Pasaporte, lisensya, rehistro ng sasakyan, PRC, NBI clearance, insurance. Maaga kang paaalalahanan ng Bayarin para makapag-book ng appointment.',
                ),
                actions: [
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: Text(t('Add a renewal', 'Magdagdag ng renewal')),
                    onPressed: () => context.push('/renewal/new'),
                  ),
                ],
              ),
            )
          : Centered(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  if (soon.isNotEmpty) ...[
                    SectionHeader(t('Renew soon', 'I-renew na')),
                    for (final r in soon) Padding(padding: const EdgeInsets.only(bottom: 8), child: RenewalTile(renewal: r)),
                  ],
                  if (rest.isNotEmpty) ...[
                    SectionHeader(t('Later', 'Sa susunod')),
                    for (final r in rest) Padding(padding: const EdgeInsets.only(bottom: 8), child: RenewalTile(renewal: r)),
                  ],
                ],
              ),
            ),
    );
  }
}

int _defaultRemind(RenewalKind k) => switch (k) {
      // DFA appointment slots can be booked out for weeks.
      RenewalKind.passport => 180,
      RenewalKind.driversLicense || RenewalKind.prcLicense => 60,
      _ => 30,
    };

class RenewalFormScreen extends ConsumerStatefulWidget {
  const RenewalFormScreen({super.key, this.id});
  final String? id;

  @override
  ConsumerState<RenewalFormScreen> createState() => _RenewalFormScreenState();
}

class _RenewalFormScreenState extends ConsumerState<RenewalFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _plate, _notes;
  late RenewalKind _kind;
  late DateTime _expires;
  late int _remind;
  bool _nameTouched = false;
  Renewal? _existing;

  @override
  void initState() {
    super.initState();
    _existing = widget.id == null ? null : ref.read(storeProvider).renewal(widget.id!);
    final e = _existing;
    _kind = e?.kind ?? RenewalKind.passport;
    _name = TextEditingController(text: e?.name ?? _kind.label(ref.read(trProvider).filipino));
    _plate = TextEditingController(text: e?.plate ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
    _expires = e?.expiresOn ?? DateTime(ref.read(todayProvider).year + 1, ref.read(todayProvider).month, ref.read(todayProvider).day);
    _remind = e?.remindDaysBefore ?? _defaultRemind(_kind);
    _nameTouched = e != null;
  }

  @override
  void dispose() {
    _name.dispose();
    _plate.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    ref.read(storeProvider.notifier).saveRenewal(Renewal(
          id: _existing?.id ?? newId(),
          kind: _kind,
          name: _name.text.trim(),
          expiresOn: dateOnly(_expires),
          remindDaysBefore: _remind,
          plate: _kind.usesPlate && _plate.text.trim().isNotEmpty ? _plate.text.trim().toUpperCase() : null,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        ));
    leave(context);
  }

  /// After renewing, move the expiry forward by the document's usual validity.
  Future<void> _renewed() async {
    final t = ref.read(trProvider);
    final e = _existing!;
    var next = DateTime(e.expiresOn.year, e.expiresOn.month + _kind.validMonths, e.expiresOn.day);
    final plate = e.plate;
    if (plate != null) next = ltoDeadline(plate, e.expiresOn.year + 1) ?? next;
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (c) {
        var d = next;
        return StatefulBuilder(
          builder: (c, setState) => AlertDialog(
            title: Text(t('Renewed ${e.name}?', 'Na-renew na ang ${e.name}?')),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('Set the new expiry date:', 'Ilagay ang bagong expiry:')),
              const SizedBox(height: 16),
              DateField(label: t('New expiry', 'Bagong expiry'), value: d, t: t, onChanged: (v) => setState(() => d = v)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
              FilledButton(onPressed: () => Navigator.pop(c, d), child: Text(t('Save', 'I-save'))),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    ref.read(storeProvider.notifier).saveRenewal(e.copyWith(expiresOn: dateOnly(picked)));
    toast(context, t('Next reminder set for ${longDate(picked, t)}', 'Susunod na paalala: ${longDate(picked, t)}'));
    leave(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final today = ref.watch(todayProvider);
    final editing = _existing != null;
    final lto = _kind.usesPlate ? nextLtoDeadline(_plate.text, today) : null;

    return Scaffold(
      appBar: AppBar(
        leading: homeLeading(context),
        title: Text(editing ? _existing!.name : t('New renewal', 'Bagong renewal')),
        actions: [
          if (editing)
            IconButton(
              tooltip: t('Delete', 'Burahin'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: t('Delete ${_existing!.name}?', 'Burahin ang ${_existing!.name}?'),
                  body: t('You will stop getting reminders for it.', 'Hindi ka na makakatanggap ng paalala para dito.'),
                  action: t('Delete', 'Burahin'),
                  destructive: true,
                );
                if (ok && context.mounted) {
                  ref.read(storeProvider.notifier).deleteRenewal(_existing!.id);
                  leave(context);
                }
              },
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
              if (editing) ...[
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: ListTile(
                    leading: Icon(_kind.icon),
                    title: Text(daysBetween(today, _existing!.expiresOn) > 120
                        ? t('${daysBetween(today, _existing!.expiresOn)} days left', '${daysBetween(today, _existing!.expiresOn)} araw pa')
                        : expiryLabel(_existing!.expiresOn, today, t)),
                    subtitle: Text(longDate(_existing!.expiresOn, t)),
                    trailing: FilledButton(onPressed: _renewed, child: Text(t('I renewed it', 'Na-renew ko na'))),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              DropdownButtonFormField<RenewalKind>(
                initialValue: _kind,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('What is it?', 'Ano ito?')),
                items: [
                  for (final k in RenewalKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Row(children: [
                        Icon(k.icon, size: 20),
                        const SizedBox(width: 12),
                        Flexible(child: Text(k.label(t.filipino), overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                ],
                onChanged: (k) => setState(() {
                  _kind = k!;
                  if (!_nameTouched) _name.text = k.label(t.filipino);
                  if (!editing) _remind = _defaultRemind(k);
                }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                onChanged: (_) => _nameTouched = true,
                decoration: InputDecoration(labelText: t('Name', 'Pangalan'), hintText: t("e.g. Mama's passport", 'hal. Pasaporte ni Mama')),
                validator: (v) => (v ?? '').trim().isEmpty ? t('Give it a name', 'Lagyan ng pangalan') : null,
              ),
              if (_kind.usesPlate) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _plate,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: t('Plate number', 'Plate number'),
                    hintText: 'NBC 1234',
                    helperText: t("LTO's renewal week depends on the plate's last two digits",
                        'Ang huling dalawang numero ng plaka ang batayan ng LTO sa linggo ng renewal'),
                    helperMaxLines: 2,
                  ),
                ),
                if (lto != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ActionChip(
                      avatar: const Icon(Icons.auto_fix_high, size: 18),
                      label: Text(t('Use LTO deadline: ${longDate(lto, t)}', 'Gamitin ang deadline ng LTO: ${longDate(lto, t)}')),
                      onPressed: () => setState(() => _expires = lto),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              DateField(label: t('Expires on', 'Petsa ng expiry'), value: _expires, t: t, onChanged: (d) => setState(() => _expires = d)),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(

                isExpanded: true,
                initialValue: _remind,
                decoration: InputDecoration(labelText: t('Start reminding me', 'Simulan ang paalala')),
                items: [
                  for (final d in {7, 14, 30, 60, 90, 120, 180, 270, _remind}.toList()..sort())
                    DropdownMenuItem(value: d, child: Text(d >= 60 && d % 30 == 0 ? t('${d ~/ 30} months before', '${d ~/ 30} buwan bago') : t('$d days before', '$d araw bago'))),
                ],
                onChanged: (v) => setState(() => _remind = v!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notes,
                maxLines: 3,
                minLines: 1,
                decoration: InputDecoration(
                  labelText: t('Notes (optional)', 'Tala (opsyonal)'),
                  hintText: t('e.g. Book at passport.gov.ph', 'hal. Mag-book sa passport.gov.ph'),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _save, child: Text(t('Save', 'I-save'))),
            ],
          ),
        ),
      ),
    );
  }
}
