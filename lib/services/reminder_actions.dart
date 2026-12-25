import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/reminders.dart';
import '../models/models.dart';
import '../state/store.dart';
import 'home_widget.dart';
import 'isolate_link_stub.dart' if (dart.library.io) 'isolate_link_io.dart';
import 'notifications.dart';
import 'serial.dart';

const markPaidAction = 'mark_paid';
const snoozeAction = 'snooze';

class ReminderResult {
  const ReminderResult(this.outcome, this.target, {this.billName, this.payment});
  final ReminderOutcome outcome;
  final ReminderTarget target;

  /// Null once the bill is deleted.
  final String? billName;

  /// The payment just recorded, for Undo.
  final Payment? payment;

  /// Never says the amount: the confirmation shows on the lock screen.
  String message(Tr t) {
    final name = billName ?? '';
    return switch (outcome) {
      ReminderOutcome.paid => t('$name paid', 'Bayad na ang $name'),
      ReminderOutcome.snoozed => t('Bayarin will remind you about $name tomorrow', 'Ipapaalala ulit ng Bayarin ang $name bukas'),
      ReminderOutcome.alreadyPaid => t('$name was already settled', 'Ayos na ang $name dati pa'),
      ReminderOutcome.gone => t('That bill was changed or removed', 'Nabago o nabura na ang bill na iyon'),
      ReminderOutcome.needsAmount => t('Open Bayarin to enter the amount for $name', 'Buksan ang Bayarin para ilagay ang halaga ng $name'),
    };
  }
}

/// One tap at a time, so a double tap finds the first one already saved.
final _taps = Serial();

/// Rereads what a reminder button may have changed on disk.
Future<void> refreshFromDisk(ProviderContainer container) async {
  await container.read(storeProvider.notifier).reload();
  container.read(snoozesProvider.notifier).reload();
}

/// Does what a reminder's button says, through the same [Store] the app's own
/// buttons use, then reschedules the reminders. Null for an unknown button.
Future<ReminderResult?> performReminderAction(ProviderContainer container, String action, String? payload) =>
    _taps.run(() async {
      final target = ReminderPayload.tryParse(payload)?.target;
      if (target == null) return null;
      // Before anything else: the store saves on a new day, and must not do
      // that from an old copy.
      await refreshFromDisk(container);
      container.read(todayProvider.notifier).refresh();

      final store = container.read(storeProvider.notifier);
      final ledger = container.read(ledgerProvider);
      final (:cycle, :blocked) = resolveReminder(ledger, target);
      final name = ledger.data.bill(target.billId)?.name;
      final ReminderResult result;
      if (cycle == null) {
        result = ReminderResult(blocked!, target, billName: name);
      } else if (action == snoozeAction) {
        final today = ledger.today;
        final tomorrow = DateTime(today.year, today.month, today.day + 1);
        await container.read(snoozesProvider.notifier).add(Snooze(target, tomorrow), today);
        result = ReminderResult(ReminderOutcome.snoozed, target, billName: name);
      } else if (action != markPaidAction) {
        return null;
      } else if (cycle.amount == null || cycle.isEstimate) {
        result = ReminderResult(ReminderOutcome.needsAmount, target, billName: name);
      } else {
        // The same values the pay sheet starts out with.
        store.markPaid(cycle.bill, cycle.cycle,
            amount: cycle.amount!, paidOn: ledger.today, method: ledger.lastMethod(cycle.bill));
        await store.saved;
        final after = container.read(ledgerProvider);
        result = ReminderResult(ReminderOutcome.paid, target, billName: name, payment: after.paymentFor(cycle.bill, cycle.cycle));
      }
      await HomeWidget.update(container.read(prefsProvider), container.read(storeProvider), container.read(settingsProvider));
      await Notifications.reschedule(
          container.read(ledgerProvider), container.read(settingsProvider), container.read(snoozesProvider));
      return result;
    });

/// Where Android and iOS deliver a tap on a reminder's button: a separate
/// isolate, started for it when the app is closed.
@pragma('vm:entry-point')
void onReminderAction(NotificationResponse response) {
  WidgetsFlutterBinding.ensureInitialized();
  prepareBackgroundIsolate();
  handleReminderAction(response);
}

/// [onReminderAction], as something tests can wait for.
Future<void> handleReminderAction(NotificationResponse response) async {
  final action = response.actionId;
  final payload = response.payload;
  if (action == null || payload == null) return;
  if (await sendActionToApp(action, payload)) return;

  final prefs = await SharedPreferences.getInstance();
  // This isolate outlives a tap, so its copy can be old.
  await prefs.reload();
  final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
  try {
    final result = await performReminderAction(container, action, payload);
    tellAppDataChanged();
    if (result != null) await Notifications.confirm(result, container.read(trProvider));
  } finally {
    container.dispose();
  }
}
