import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/backup.dart';
import '../logic/csv.dart';
import '../models/models.dart';
import '../services/backup.dart';
import '../services/calendar_export.dart';
import '../services/files.dart';
import '../services/home_widget.dart';
import '../services/notifications.dart';
import '../state/sample_data.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

const _contactEmail = 'timothyborja28@gmail.com';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final s = ref.watch(settingsProvider);
    final data = ref.watch(storeProvider);
    final update = ref.read(settingsProvider.notifier).update;
    final store = ref.read(storeProvider.notifier);
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);

    String hourLabel(int h) => TimeOfDay(hour: h, minute: 0).format(context);

    return Scaffold(
      appBar: AppBar(leading: homeLeading(context), title: Text(t('Settings', 'Settings'))),
      body: Centered(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            SectionHeader(t('Appearance', 'Itsura')),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('Theme', 'Tema'), style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<ThemeMode>(
                    segments: [
                      ButtonSegment(value: ThemeMode.system, label: Text(t('Auto', 'Auto'))),
                      ButtonSegment(value: ThemeMode.light, label: Text(t('Light', 'Maliwanag'))),
                      ButtonSegment(value: ThemeMode.dark, label: Text(t('Dark', 'Madilim'))),
                    ],
                    selected: {s.theme},
                    onSelectionChanged: (v) => update((x) => x.copyWith(theme: v.first)),
                  ),
                  const SizedBox(height: 16),
                  Text(t('Language', 'Wika'), style: theme.textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('English')),
                      ButtonSegment(value: true, label: Text('Filipino')),
                    ],
                    selected: {s.filipino},
                    onSelectionChanged: (v) => update((x) => x.copyWith(filipino: v.first)),
                  ),
                ]),
              ),
            ),
            SectionHeader(t('Budget', 'Budget')),
            Card(
              child: ListTile(
                leading: const Icon(Icons.savings_outlined),
                title: Text(t('Monthly budget for bills', 'Budget kada buwan sa bills')),
                subtitle: Text(s.monthlyBudget == null
                    ? t('Not set. The home screen warns you when a month goes over.', 'Wala pa. Babalaan ka sa home kapag lumampas ang buwan.')
                    : t('Home and History show when a month goes over', 'Makikita sa Home at Kasaysayan kapag lumampas ang buwan')),
                trailing: Text(s.monthlyBudget == null ? t('Set', 'Itakda') : pesoShort(s.monthlyBudget!), style: theme.textTheme.titleSmall),
                onTap: () async {
                  final v = await _askBudget(context, t, s.monthlyBudget);
                  if (v != null) update((x) => x.copyWith(monthlyBudget: () => v.$1));
                },
              ),
            ),
            SectionHeader(t('Reminders', 'Mga paalala')),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(t('Reminder time', 'Oras ng paalala')),
                  trailing: Text(hourLabel(s.reminderHour), style: theme.textTheme.titleSmall),
                  onTap: () async {
                    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: s.reminderHour, minute: 0));
                    if (picked != null) update((x) => x.copyWith(reminderHour: picked.hour));
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: Text(t('Default for new bills', 'Default sa bagong bill')),
                  trailing: DropdownButton<int>(
                    value: s.defaultRemindDays,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final d in [0, 1, 2, 3, 5, 7])
                        DropdownMenuItem(value: d, child: Text(d == 0 ? t('Same day', 'Sa araw mismo') : t('$d days before', '$d araw bago'))),
                    ],
                    onChanged: (v) => update((x) => x.copyWith(defaultRemindDays: v)),
                  ),
                ),
                if (Notifications.supported)
                  ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text(t('Allow notifications', 'Payagan ang notifications')),
                    subtitle: Text(t('Needed for reminders to show up', 'Kailangan para lumabas ang mga paalala')),
                    onTap: () async {
                      final ok = await Notifications.requestPermission();
                      if (context.mounted) {
                        toast(context, ok ? t('Notifications are on', 'Naka-on ang notifications') : t('Turn them on in your phone settings', 'I-on sa settings ng phone'));
                      }
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.event),
                  title: Text(t('Add everything to my calendar', 'Idagdag lahat sa calendar')),
                  subtitle: Text(t('Downloads an .ics file for Google or Apple Calendar, with alerts',
                      'Magda-download ng .ics para sa Google o Apple Calendar, may alerto')),
                  onTap: data.isEmpty ? null : () => exportCalendar(ref),
                ),
              ]),
            ),
            if (HomeWidget.supported) ...[
              SectionHeader(t('Home screen widget', 'Widget sa home screen')),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_outlined),
                  title: Text(t('Hide amounts on the widget', 'Itago ang mga halaga sa widget')),
                  subtitle: Text(t('Shows only names and due dates, since others can see your home screen',
                      'Pangalan at due date lang ang lalabas, dahil nakikita ng iba ang home screen mo')),
                  value: s.widgetHidesAmounts,
                  onChanged: (v) => update((x) => x.copyWith(widgetHidesAmounts: v)),
                ),
              ),
            ],
            SectionHeader(t('Your data', 'Ang iyong data')),
            Card(
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(t('Stays on this device', 'Nasa device na ito lang')),
                  subtitle: Text(t('Bayarin has no account and no server. Back up before switching phones.',
                      'Walang account o server ang Bayarin. Mag-backup bago magpalit ng phone.')),
                ),
                ListTile(
                  leading: const Icon(Icons.download),
                  title: Text(t('Back up', 'I-backup')),
                  subtitle: Text([
                    t('${data.bills.length} bills, ${data.payments.length} payments, ${data.renewals.length} renewals',
                        '${data.bills.length} bill, ${data.payments.length} bayad, ${data.renewals.length} renewal'),
                    s.lastBackup == null
                        ? t('Never backed up', 'Hindi pa naba-backup')
                        : t('Last backup ${shortDate(s.lastBackup!, t, today: today)}', 'Huling backup: ${shortDate(s.lastBackup!, t, today: today)}'),
                  ].join('\n')),
                  trailing: backupDue(data, today, lastBackup: s.lastBackup)
                      ? Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error)
                      : null,
                  onTap: () => backUp(ref),
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined),
                  title: Text(t('Export payments (CSV)', 'I-export ang mga bayad (CSV)')),
                  subtitle: Text(t('Opens in Google Sheets or Excel', 'Mabubuksan sa Google Sheets o Excel')),
                  onTap: data.payments.isEmpty
                      ? null
                      : () => saveFile(
                            name: 'bayarin-payments-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
                            mime: 'text/csv',
                            content: paymentsCsv(data),
                          ),
                ),
                ListTile(
                  leading: const Icon(Icons.upload),
                  title: Text(t('Restore from backup', 'I-restore mula sa backup')),
                  subtitle: Text(t('Replaces everything here', 'Papalitan ang lahat ng narito')),
                  onTap: () async {
                    final text = await pickJsonFile();
                    if (text == null || !context.mounted) return;
                    AppData restored;
                    try {
                      final json = jsonDecode(text) as Map<String, dynamic>;
                      if (json['app'] != 'bayarin') throw const FormatException();
                      restored = AppData.fromJson(json);
                    } catch (_) {
                      toast(context, t('That is not a Bayarin backup', 'Hindi ito backup ng Bayarin'));
                      return;
                    }
                    final ok = await confirm(
                      context,
                      title: t('Restore this backup?', 'I-restore ang backup?'),
                      body: t('${restored.bills.length} bills and ${restored.renewals.length} renewals will replace what is here now.',
                          'Papalitan ng ${restored.bills.length} bill at ${restored.renewals.length} renewal ang narito ngayon.'),
                      action: t('Restore', 'I-restore'),
                    );
                    if (ok) {
                      store.replaceAll(restored);
                      if (context.mounted) toast(context, t('Restored', 'Na-restore na'));
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: Text(t('Load sample data', 'I-load ang sample data')),
                  subtitle: Text(t('A pretend household, to try things out', 'Pekeng sambahayan, para masubukan')),
                  onTap: () async {
                    if (!data.isEmpty) {
                      final ok = await confirm(
                        context,
                        title: t('Replace your data?', 'Palitan ang data mo?'),
                        body: t('Sample data replaces everything here. Back up first if you want to keep it.',
                            'Papalitan ng sample ang lahat ng narito. Mag-backup muna kung gusto mong itabi.'),
                        action: t('Replace', 'Palitan'),
                        destructive: true,
                      );
                      if (!ok) return;
                    }
                    store.replaceAll(sampleData(ref.read(todayProvider)));
                  },
                ),
                ListTile(
                  leading: Icon(Icons.delete_forever_outlined, color: theme.colorScheme.error),
                  title: Text(t('Delete everything', 'Burahin lahat'), style: TextStyle(color: theme.colorScheme.error)),
                  onTap: data.isEmpty
                      ? null
                      : () async {
                          final ok = await confirm(
                            context,
                            title: t('Delete everything?', 'Burahin lahat?'),
                            body: t('All bills, payments and renewals on this device. This cannot be undone.',
                                'Lahat ng bill, bayad at renewal sa device na ito. Hindi na ito maibabalik.'),
                            action: t('Delete', 'Burahin'),
                            destructive: true,
                          );
                          if (ok) store.replaceAll(const AppData());
                        },
                ),
              ]),
            ),
            SectionHeader(t('Contact', 'Makipag-ugnayan')),
            Card(
              child: ListTile(
                leading: const Icon(Icons.mail_outline),
                title: Text(t('Contact me', 'Makipag-ugnayan sa akin')),
                subtitle: const Text(_contactEmail),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final ok = await launchUrl(Uri(scheme: 'mailto', path: _contactEmail, query: 'subject=Bayarin')).catchError((_) => false);
                  if (!ok && context.mounted) toast(context, t('Email me at $_contactEmail', 'Mag-email sa $_contactEmail'));
                },
              ),
            ),
            SectionHeader(t('About', 'Tungkol')),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const AppMark(size: 44),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Bayarin 1.1', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        t(
                          'Bills and renewals for Filipino households. Electricity estimates use Meralco and DOE rates published by Presyo (presyo.pages.dev). Bill scanning runs on your phone; photos are never uploaded.',
                          'Para sa bayarin at renewal ng pamilyang Pilipino. Ang tantiya sa kuryente ay mula sa rates ng Meralco at DOE na inilalathala ng Presyo (presyo.pages.dev). Sa phone mismo nangyayari ang pag-scan; hindi ina-upload ang mga litrato.',
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a monthly budget. Returns (null) to clear it, null when cancelled.
Future<(double?,)?> _askBudget(BuildContext context, Tr t, double? current) {
  final controller = TextEditingController(text: current?.round().toString() ?? '');
  return showDialog<(double?,)>(
    context: context,
    builder: (c) {
      void save() {
        final v = double.tryParse(controller.text.replaceAll(',', '').trim());
        Navigator.pop(c, (v == null || v <= 0 ? null : v,));
      }

      return AlertDialog(
        title: Text(t('Monthly budget', 'Budget kada buwan')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: '₱ ', labelText: t('Amount', 'Halaga')),
          onSubmitted: (_) => save(),
        ),
        actions: [
          if (current != null) TextButton(onPressed: () => Navigator.pop(c, (null,)), child: Text(t('Remove', 'Alisin'))),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
          FilledButton(onPressed: save, child: Text(t('Save', 'I-save'))),
        ],
      );
    },
  );
}
