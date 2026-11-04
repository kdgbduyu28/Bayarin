import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../state/store.dart';
import 'files.dart';

/// Saves everything as a JSON file and remembers when, for the backup nudge.
Future<void> backUp(WidgetRef ref) async {
  final today = ref.read(todayProvider);
  await saveFile(
    name: 'bayarin-backup-${isoDate(today)}.json',
    mime: 'application/json',
    content: const JsonEncoder.withIndent(' ').convert(ref.read(storeProvider).toJson()),
  );
  ref.read(settingsProvider.notifier).update((s) => s.copyWith(lastBackup: () => today));
}
