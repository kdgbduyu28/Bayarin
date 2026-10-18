import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../logic/power.dart';
import '../services/presyo.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/widgets.dart';

/// Estimates an electricity bill from kWh, using the rates Presyo publishes.
class EstimateScreen extends ConsumerStatefulWidget {
  const EstimateScreen({super.key, this.billId});
  final String? billId;

  @override
  ConsumerState<EstimateScreen> createState() => _EstimateScreenState();
}

class _EstimateScreenState extends ConsumerState<EstimateScreen> {
  final _kwh = TextEditingController();
  bool _meralco = true;
  String _region = '070000000';
  String? _utility;

  @override
  void initState() {
    super.initState();
    final data = ref.read(storeProvider);
    final last = data.statements.where((s) => s.billId == widget.billId && s.kwh != null).toList()
      ..sort((a, b) => b.cycle.compareTo(a.cycle));
    _kwh.text = last.isEmpty ? '200' : '${last.first.kwh}';
    final name = widget.billId == null ? null : data.bill(widget.billId!)?.name.toLowerCase();
    if (name != null && !name.contains('meralco')) _meralco = false;
  }

  @override
  void dispose() {
    _kwh.dispose();
    super.dispose();
  }

  String _monthLabel(String ym, Tr t) {
    final p = ym.split('-');
    if (p.length != 2) return ym;
    return DateFormat('MMMM y', t.filipino ? 'fil' : 'en').format(DateTime(int.parse(p[0]), int.parse(p[1])));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final theme = Theme.of(context);
    final kwh = int.tryParse(_kwh.text) ?? 0;
    final bill = widget.billId == null ? null : ref.watch(storeProvider).bill(widget.billId!);

    double? estimate;
    String? basis;
    Widget? body;
    if (_meralco) {
      final m = ref.watch(meralcoProvider);
      body = m.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => _offline(t),
        data: (month) {
          if (month == null) return _offline(t);
          estimate = month.estimate(kwh);
          basis = t("Meralco's typical residential bills for ${_monthLabel(month.month, t)}",
              'Karaniwang residential bill ng Meralco, ${_monthLabel(month.month, t)}');
          return null;
        },
      );
    } else {
      final rates = ref.watch(utilityRatesProvider(_region));
      body = rates.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => _offline(t),
        data: (list) {
          if (list.isEmpty) return _offline(t);
          final u = list.where((x) => x.id == _utility).firstOrNull ?? list.first;
          estimate = u.rate * kwh;
          basis = t('${u.name}: ₱${u.rate.toStringAsFixed(2)}/kWh average residential rate, ${_monthLabel(u.month, t)} (DOE)',
              '${u.name}: ₱${u.rate.toStringAsFixed(2)}/kWh, ${_monthLabel(u.month, t)} (DOE)');
          return DropdownButtonFormField<String>(
            key: ValueKey(_region),
            initialValue: u.id,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('Your electric utility', 'Ang iyong electric utility')),
            items: [for (final x in list) DropdownMenuItem(value: x.id, child: Text(x.id == x.name ? x.id : '${x.id} · ${x.name}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _utility = v),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(leading: homeLeading(context), title: Text(t('Electricity estimate', 'Tantiya sa kuryente'))),
      body: Centered(
        maxWidth: 640,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          SegmentedButton<bool>(
            segments: [
              const ButtonSegment(value: true, label: Text('Meralco'), icon: Icon(Icons.bolt)),
              ButtonSegment(value: false, label: Text(t('Other utility', 'Ibang utility')), icon: const Icon(Icons.electrical_services)),
            ],
            selected: {_meralco},
            onSelectionChanged: (v) => setState(() => _meralco = v.first),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _kwh,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: t('kWh used this month', 'kWh na nagamit ngayong buwan'),
              suffixText: 'kWh',
              helperText: t('Current meter reading minus last month’s, or the kWh on your last bill',
                  'Kasalukuyang reading ng metro bawas noong nakaraang buwan, o ang kWh sa huling bill'),
              helperMaxLines: 2,
            ),
          ),
          if (!_meralco) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _region,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('Region', 'Rehiyon')),
              items: [for (final e in regions.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => setState(() {
                _region = v!;
                _utility = null;
              }),
            ),
          ],
          if (body != null) ...[const SizedBox(height: 16), body],
          if (estimate != null) ...[
            const SizedBox(height: 20),
            Card(
              color: theme.colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('Estimated bill', 'Tantiyang bill'), style: theme.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(peso(estimate!), style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700)),
                  if (kwh > 0) Text(t('about ₱${(estimate! / kwh).toStringAsFixed(2)} per kWh', 'mga ₱${(estimate! / kwh).toStringAsFixed(2)} kada kWh')),
                  const SizedBox(height: 12),
                  Text(basis ?? '', style: theme.textTheme.bodySmall),
                  Text(
                    t('Source: presyo.pages.dev. Your actual bill can differ with arrears, taxes and adjustments.',
                        'Pinagmulan: presyo.pages.dev. Maaaring iba ang aktuwal na bill dahil sa utang, buwis at adjustments.'),
                    style: theme.textTheme.bodySmall,
                  ),
                ]),
              ),
            ),
            if (bill != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.save_outlined),
                label: Text(t("Use as this cycle's bill", 'Gamitin bilang bill ngayong cycle')),
                onPressed: () {
                  final next = ref.read(ledgerProvider).nextOpen(bill);
                  if (next == null) return;
                  showStatementSheet(context, ref, next, amountHint: (estimate! * 100).roundToDouble() / 100, kwhHint: kwh);
                },
              ),
            ],
          ],
        ]),
      ),
    );
  }

  Widget _offline(Tr t) => Card(
        child: ListTile(
          leading: const Icon(Icons.cloud_off),
          title: Text(t("Couldn't load the latest rates", 'Hindi ma-load ang pinakabagong rates')),
          subtitle: Text(t('Check your connection and try again.', 'Suriin ang koneksyon at subukan ulit.')),
          trailing: IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _meralco ? ref.invalidate(meralcoProvider) : ref.invalidate(utilityRatesProvider(_region)),
          ),
        ),
      );
}
