import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/backup.dart';
import '../logic/schedule.dart';
import '../services/backup.dart';
import '../services/calendar_export.dart';
import '../services/notifications.dart';
import '../state/sample_data.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/pay_sheet.dart';
import '../ui/shell.dart';
import '../ui/widgets.dart';

const _calendarTipKey = 'bayarin.calendarTipDismissed';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final today = ledger.today;
    final wide = MediaQuery.sizeOf(context).width >= 840;

    final open = ledger.openCycles();
    final overdue = open.where((c) => c.due.isBefore(today)).toList();
    // A bill that is behind shows only its overdue cycles here; its next one
    // comes up once those are paid.
    final behind = overdue.map((c) => c.bill.id).toSet();
    final upcoming = open.where((c) => !c.due.isBefore(today) && !behind.contains(c.bill.id)).toList();
    final week = upcoming.where((c) => daysBetween(today, c.due) <= 7).toList();
    // Further out than this lives on the Bills tab.
    final later = upcoming.where((c) => daysBetween(today, c.due) > 7 && daysBetween(today, c.due) <= 45).toList();
    final renewals = ledger.renewalsDue();

    return Scaffold(
      appBar: AppBar(
        title: wide
            ? Text(t('Due', 'Bayarin'))
            : Row(children: [
                const AppMark(size: 30),
                const SizedBox(width: 10),
                Text('Bayarin', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ]),
        actions: [
          if (!wide)
            IconButton(
              tooltip: t('Settings', 'Settings'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.push('/settings'),
            ),
        ],
      ),
      floatingActionButton: ledger.data.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showAddMenu(context, ref),
              icon: const Icon(Icons.add),
              label: Text(t('Add', 'Dagdag')),
            ),
      body: ledger.data.isEmpty
          ? Centered(
              child: ListView(children: [
                EmptyState(
                  icon: Icons.receipt_long,
                  title: t('Never miss a bill again', 'Wala nang malilimutang bayarin'),
                  body: t(
                    'Add your Meralco, water, internet, rent and credit cards. Bayarin reminds you before each due date and tracks your passport, license and car registration too.',
                    'Ilagay ang Meralco, tubig, internet, upa at credit card. Paaalalahanan ka ng Bayarin bago ang bawat due date, pati sa pasaporte, lisensya at rehistro ng sasakyan.',
                  ),
                  actions: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: Text(t('Add your first bill', 'Idagdag ang unang bill')),
                      onPressed: () => showAddMenu(context, ref),
                    ),
                    OutlinedButton(
                      onPressed: () => ref.read(storeProvider.notifier).replaceAll(sampleData(today)),
                      child: Text(t('Try with sample data', 'Subukan gamit ang sample')),
                    ),
                  ],
                ),
              ]),
            )
          : Centered(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  _MonthCard(summary: ledger.month(today.year, today.month), month: today),
                  const _CalendarTip(),
                  const _BackupNudge(),
                  if (overdue.isNotEmpty) ...[
                    SectionHeader(t('Overdue', 'Lampas na sa due'), color: Theme.of(context).colorScheme.error),
                    for (final c in overdue) Padding(padding: const EdgeInsets.only(bottom: 8), child: CycleTile(cycle: c)),
                  ],
                  if (week.isNotEmpty) ...[
                    SectionHeader(t('Next 7 days', 'Sa susunod na 7 araw')),
                    for (final c in week) Padding(padding: const EdgeInsets.only(bottom: 8), child: CycleTile(cycle: c)),
                  ],
                  if (renewals.isNotEmpty) ...[
                    SectionHeader(t('Renew soon', 'I-renew na')),
                    for (final r in renewals) Padding(padding: const EdgeInsets.only(bottom: 8), child: RenewalTile(renewal: r)),
                  ],
                  if (overdue.isEmpty && week.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.celebration_outlined),
                          title: Text(t('Nothing due this week', 'Walang due ngayong linggo')),
                          subtitle: Text(t('You are all caught up.', 'Bayad ka na sa lahat.')),
                        ),
                      ),
                    ),
                  if (later.isNotEmpty) ...[
                    SectionHeader(t('Coming up', 'Paparating')),
                    for (final c in later) Padding(padding: const EdgeInsets.only(bottom: 8), child: CycleTile(cycle: c)),
                  ],
                ],
              ),
            ),
    );
  }
}

class _MonthCard extends ConsumerWidget {
  const _MonthCard({required this.summary, required this.month});
  final MonthSummary summary;
  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = summary.total == 0 ? 0.0 : summary.paid / summary.total;
    final budget = ref.watch(settingsProvider.select((s) => s.monthlyBudget));
    final over = budget == null ? 0.0 : summary.total - budget;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('Bills this ${monthName(month, t)}', 'Bayarin ngayong ${monthName(month, t)}'),
              style: theme.textTheme.titleSmall?.copyWith(color: scheme.onPrimaryContainer)),
          const SizedBox(height: 6),
          Text(
            pesoShort(summary.total),
            style: theme.textTheme.displaySmall?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: scheme.onPrimaryContainer.withValues(alpha: 0.12),
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text('${t('Paid', 'Bayad na')} ${pesoShort(summary.paid)}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w600)),
            ),
            Text('${t('Left', 'Natitira')} ${pesoShort(summary.unpaid)}',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer)),
          ]),
          if (budget != null) ...[
            const SizedBox(height: 6),
            Text(
              over > 0
                  ? t('${pesoShort(over)} over your ${pesoShort(budget)} budget', '${pesoShort(over)} lampas sa budget na ${pesoShort(budget)}')
                  : t('${pesoShort(-over)} under your ${pesoShort(budget)} budget', '${pesoShort(-over)} pa bago maabot ang budget na ${pesoShort(budget)}'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: over > 0 ? scheme.error : scheme.onPrimaryContainer.withValues(alpha: 0.8),
                fontWeight: over > 0 ? FontWeight.w700 : null,
              ),
            ),
          ],
          if (summary.unknownCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              t(
                '${summary.unknownCount} ${summary.unknownCount == 1 ? 'bill has' : 'bills have'} no amount yet',
                '${summary.unknownCount} bill ang wala pang halaga',
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onPrimaryContainer.withValues(alpha: 0.8)),
            ),
          ],
        ]),
      ),
    );
  }
}

/// On the web there are no notifications, so suggest the calendar instead.
class _CalendarTip extends ConsumerStatefulWidget {
  const _CalendarTip();

  @override
  ConsumerState<_CalendarTip> createState() => _CalendarTipState();
}

class _CalendarTipState extends ConsumerState<_CalendarTip> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(prefsProvider);
    if (Notifications.supported || (prefs.getBool(_calendarTipKey) ?? false)) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: theme.colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.notifications_active_outlined, color: theme.colorScheme.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(t('Get reminders on your phone', 'Makakuha ng paalala sa phone'),
                    style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSecondaryContainer)),
              ),
              IconButton(
                tooltip: t('Dismiss', 'Isara'),
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => setState(() => prefs.setBool(_calendarTipKey, true)),
              ),
            ]),
            Text(
              t(
                "Browsers can't send reminders. Add your bills to Google or Apple Calendar and it will alert you before each due date.",
                'Hindi kayang magpaalala ng browser. Idagdag ang mga bill sa Google o Apple Calendar para may alerto bago ang due date.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSecondaryContainer),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.event),
                label: Text(t('Add to calendar', 'Idagdag sa calendar')),
                onPressed: () => exportCalendar(ref),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Data lives only on this device, so ask for a backup now and then.
class _BackupNudge extends ConsumerWidget {
  const _BackupNudge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final data = ref.watch(storeProvider);
    final today = ref.watch(todayProvider);
    if (!backupDue(data, today, lastBackup: s.lastBackup, snoozedUntil: s.backupSnoozedUntil)) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final theme = Theme.of(context);
    final on = theme.colorScheme.onTertiaryContainer;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        color: theme.colorScheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.cloud_off_outlined, color: on),
              const SizedBox(width: 10),
              Expanded(child: Text(t('Back up your bills', 'I-backup ang mga bill mo'), style: theme.textTheme.titleSmall?.copyWith(color: on))),
            ]),
            const SizedBox(height: 4),
            Text(
              s.lastBackup == null
                  ? t("Everything is saved only on this device. A backup file lets you restore it if you lose or switch phones.",
                      'Nasa device na ito lang ang lahat. Sa backup file, maibabalik mo ito kapag nawala o nagpalit ng phone.')
                  : t('Your last backup was ${shortDate(s.lastBackup!, t, today: today)}. Save a fresh one so recent payments are not lost.',
                      'Ang huling backup mo ay ${shortDate(s.lastBackup!, t, today: today)}. Gumawa ng bago para hindi mawala ang mga huling bayad.'),
              style: theme.textTheme.bodySmall?.copyWith(color: on),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => ref
                    .read(settingsProvider.notifier)
                    .update((x) => x.copyWith(backupSnoozedUntil: () => today.add(const Duration(days: 30)))),
                child: Text(t('Later', 'Mamaya na')),
              ),
              TextButton.icon(
                icon: const Icon(Icons.download),
                label: Text(t('Back up now', 'I-backup ngayon')),
                onPressed: () async {
                  await backUp(ref);
                  if (context.mounted) toast(context, t('Backup saved', 'Na-save ang backup'));
                },
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
