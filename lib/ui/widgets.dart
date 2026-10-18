import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../logic/schedule.dart';
import '../models/models.dart';
import '../state/store.dart';
import 'format.dart';
import 'pay_sheet.dart';

/// Keeps content at a readable width on tablets and desktop.
class Centered extends StatelessWidget {
  const Centered({super.key, required this.child, this.maxWidth = 760});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.icon, required this.color, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.22 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: dark ? Color.lerp(color, Colors.white, 0.25) : color, size: size * 0.55),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing, this.color});
  final String text;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Row(children: [
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          ?trailing,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.body, this.actions = const []});
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(children: [
        Icon(icon, size: 56, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(body, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant), textAlign: TextAlign.center),
        const SizedBox(height: 24),
        Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: actions),
      ]),
    );
  }
}

/// A bill's cycle on the home screen: what, when, how much, and a Paid button.
class CycleTile extends ConsumerWidget {
  const CycleTile({super.key, required this.cycle});
  final Cycle cycle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context);
    final b = cycle.bill;
    final days = daysBetween(today, cycle.due);
    final late = days < 0;
    final amount = cycle.amount;

    final sub = [
      dueLabel(cycle.due, today, t),
      if (b.autoDebit) t('Auto-debit', 'Auto-debit'),
      if (cycle.statement?.scanned ?? false) t('Scanned', 'Na-scan'),
    ].join(' · ');

    return Card(
      child: InkWell(
        onTap: () => context.push('/bill/${b.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: Row(children: [
            CategoryAvatar(icon: b.category.icon, color: b.category.color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: late ? theme.colorScheme.error : (days <= 3 ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant),
                    fontWeight: late || days <= 3 ? FontWeight.w600 : null,
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(
                amount == null ? '—' : (cycle.isEstimate ? '~${pesoShort(amount)}' : peso(amount)),
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (cycle.isEstimate)
                Text(t('estimate', 'tantiya'), style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ]),
            const SizedBox(width: 4),
            IconButton(
              tooltip: t('Mark paid', 'Bayad na'),
              icon: const Icon(Icons.check_circle_outline),
              color: theme.colorScheme.primary,
              onPressed: () => showPaySheet(context, ref, cycle),
            ),
          ]),
        ),
      ),
    );
  }
}

class RenewalTile extends ConsumerWidget {
  const RenewalTile({super.key, required this.renewal});
  final Renewal renewal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final today = ref.watch(todayProvider);
    final theme = Theme.of(context);
    final days = daysBetween(today, renewal.expiresOn);
    final color = days < 0
        ? theme.colorScheme.error
        : days <= renewal.remindDaysBefore
            ? const Color(0xFFD97706)
            : theme.colorScheme.onSurfaceVariant;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        leading: CategoryAvatar(icon: renewal.kind.icon, color: days < 0 ? theme.colorScheme.error : const Color(0xFF0F766E)),
        title: Text(renewal.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          expiryLabel(renewal.expiresOn, today, t),
          style: TextStyle(color: color, fontWeight: days <= renewal.remindDaysBefore ? FontWeight.w600 : null),
        ),
        trailing: Text(shortDate(renewal.expiresOn, t, today: today), style: theme.textTheme.labelLarge),
        onTap: () => context.push('/renewal/${renewal.id}'),
      ),
    );
  }
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action, bool destructive = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(MaterialLocalizations.of(c).cancelButtonLabel)),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void toast(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
}

/// Back for pages opened by a link (no page underneath): a close button to Home.
Widget? homeLeading(BuildContext context) =>
    context.canPop() ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => context.go('/'));

/// Closes a pushed page, or goes Home when it was opened by a link.
void leave(BuildContext context) => context.canPop() ? context.pop() : context.go('/');
