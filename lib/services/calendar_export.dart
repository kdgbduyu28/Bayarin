import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/ics.dart';
import '../models/models.dart';
import '../state/store.dart';
import 'files.dart';

/// Saves an .ics file with recurring events and alarms, so the phone's
/// calendar reminds the user even where Bayarin itself cannot.
Future<void> exportCalendar(WidgetRef ref, {List<Bill>? bills, List<Renewal>? renewals, String name = 'bayarin.ics'}) async {
  final data = ref.read(storeProvider);
  final settings = ref.read(settingsProvider);
  final ics = IcsBuilder(reminderHour: settings.reminderHour);
  for (final b in bills ?? data.bills.where((b) => !b.archived)) {
    ics.addBill(b, amountText: b.amount == null ? null : 'PHP ${b.amount!.toStringAsFixed(2)}');
  }
  for (final r in renewals ?? data.renewals) {
    ics.addRenewal(r);
  }
  await saveFile(name: name, mime: 'text/calendar', content: ics.build());
}
