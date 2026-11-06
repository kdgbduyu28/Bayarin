import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../logic/calendar.dart';
import '../logic/schedule.dart';
import '../state/store.dart';
import '../ui/format.dart';
import '../ui/widgets.dart';

/// A month grid of due dates and renewals. Tap a day to list what is on it.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  int _offset = 0;
  int? _day;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final ledger = ref.watch(ledgerProvider);
    final today = ledger.today;
    final theme = Theme.of(context);
    final month = DateTime(today.year, today.month + _offset, 1);
    final agenda = monthAgenda(ledger, month.year, month.month);
    final days = lastDayOfMonth(month.year, month.month).day;
    final isThisMonth = _offset == 0;
    final selected = (_day ?? (isThisMonth ? today.day : 1)).clamp(1, days);
    // Weeks start on Sunday, as on Philippine calendars.
    final lead = month.weekday % 7;
    final locale = t.filipino ? 'fil' : 'en';

    void go(int delta) => setState(() {
          _offset += delta;
          _day = null;
        });

    final cycles = agenda.bills[selected] ?? const [];
    final renewals = agenda.renewals[selected] ?? const [];

    return Scaffold(
      appBar: AppBar(leading: homeLeading(context), title: Text(t('Calendar', 'Kalendaryo'))),
      body: Centered(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
          children: [
            Row(children: [
              IconButton(tooltip: t('Previous month', 'Nakaraang buwan'), icon: const Icon(Icons.chevron_left), onPressed: () => go(-1)),
              Expanded(child: Text(monthName(month, t), textAlign: TextAlign.center, style: theme.textTheme.titleMedium)),
              IconButton(tooltip: t('Next month', 'Susunod na buwan'), icon: const Icon(Icons.chevron_right), onPressed: () => go(1)),
            ]),
            if (!isThisMonth)
              Center(child: TextButton(onPressed: () => go(-_offset), child: Text(t('Back to this month', 'Bumalik sa buwang ito')))),
            const SizedBox(height: 4),
            Row(children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    // 2023-01-01 was a Sunday.
                    DateFormat('E', locale).format(DateTime(2023, 1, 1 + i)),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 0.9,
              children: [
                for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                for (var d = 1; d <= days; d++)
                  _DayCell(
                    day: d,
                    date: DateTime(month.year, month.month, d),
                    today: today,
                    selected: d == selected,
                    cycles: agenda.bills[d] ?? const [],
                    renewals: agenda.renewals[d]?.length ?? 0,
                    onTap: () => setState(() => _day = d),
                  ),
              ],
            ),
            SectionHeader(longDate(DateTime(month.year, month.month, selected), t)),
            if (cycles.isEmpty && renewals.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(t('Nothing due this day.', 'Walang due sa araw na ito.'), style: theme.textTheme.bodyMedium),
              ),
            for (final c in cycles)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: c.paid
                    ? Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
                          leading: CategoryAvatar(icon: c.bill.category.icon, color: c.bill.category.color),
                          title: Text(c.bill.name),
                          subtitle: Text(c.payment!.skipped
                              ? t('Skipped', 'Nilaktawan')
                              : t('Paid ${shortDate(c.payment!.paidOn, t, today: today)}', 'Binayaran ${shortDate(c.payment!.paidOn, t, today: today)}')),
                          trailing: c.payment!.skipped
                              ? null
                              : Text(peso(c.payment!.amount), style: theme.textTheme.titleSmall),
                          onTap: () => context.push('/bill/${c.bill.id}'),
                        ),
                      )
                    : CycleTile(cycle: c),
              ),
            for (final r in renewals) Padding(padding: const EdgeInsets.only(bottom: 8), child: RenewalTile(renewal: r)),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.date,
    required this.today,
    required this.selected,
    required this.cycles,
    required this.renewals,
    required this.onTap,
  });
  final int day;
  final DateTime date;
  final DateTime today;
  final bool selected;
  final List<Cycle> cycles;
  final int renewals;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = date == today;
    final dots = [
      for (final c in cycles)
        c.paid
            ? scheme.primary.withValues(alpha: 0.4)
            : (c.due.isBefore(today) ? scheme.error : c.bill.category.color),
      for (var i = 0; i < renewals; i++) const Color(0xFFD97706),
    ];
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: isToday ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: scheme.primary, width: 1.5)) : null,
              child: Text(
                '$day',
                style: TextStyle(
                  fontWeight: isToday || selected ? FontWeight.w700 : null,
                  color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 6,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final c in dots.take(4))
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
