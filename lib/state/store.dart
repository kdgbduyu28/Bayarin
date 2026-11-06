import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../logic/schedule.dart';
import '../models/models.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Set in main() once SharedPreferences has loaded.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider not set'));

/// Today's date. Refreshed when the app comes back to the foreground.
final todayProvider = NotifierProvider<TodayNotifier, DateTime>(TodayNotifier.new);

class TodayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => dateOnly(DateTime.now());

  void refresh() {
    final now = dateOnly(DateTime.now());
    if (now != state) state = now;
  }
}

const _dataKey = 'bayarin.data.v1';
const _settingsKey = 'bayarin.settings.v1';

final storeProvider = NotifierProvider<Store, AppData>(Store.new);

final ledgerProvider = Provider<Ledger>((ref) => Ledger(ref.watch(storeProvider), ref.watch(todayProvider)));

/// All bills, payments, statements and renewals, saved on the device.
class Store extends Notifier<AppData> {
  SharedPreferences get _prefs => ref.read(prefsProvider);

  @override
  AppData build() {
    final raw = _prefs.getString(_dataKey);
    var data = const AppData();
    if (raw != null) {
      try {
        data = AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Keep the unreadable copy rather than overwrite it on the next save.
        _prefs.setString('$_dataKey.broken', raw);
      }
    }
    final auto = autoDebitPayments(data, ref.watch(todayProvider), newId);
    if (auto.isNotEmpty) {
      data = data.copyWith(payments: [...data.payments, ...auto]);
      _prefs.setString(_dataKey, jsonEncode(data.toJson()));
    }
    return data;
  }

  void _save(AppData d) {
    state = d;
    _prefs.setString(_dataKey, jsonEncode(d.toJson()));
  }

  /// Adds payments for auto-debit cycles that have come due.
  AppData _settle(AppData d) {
    final auto = autoDebitPayments(d, ref.read(todayProvider), newId);
    return auto.isEmpty ? d : d.copyWith(payments: [...d.payments, ...auto]);
  }

  void saveBill(Bill b) {
    final exists = state.bills.any((x) => x.id == b.id);
    _save(_settle(state.copyWith(bills: exists ? [for (final x in state.bills) x.id == b.id ? b : x] : [...state.bills, b])));
  }

  void deleteBill(String id) => _save(state.copyWith(
        bills: state.bills.where((b) => b.id != id).toList(),
        payments: state.payments.where((p) => p.billId != id).toList(),
        statements: state.statements.where((s) => s.billId != id).toList(),
      ));

  void setArchived(String id, bool archived) {
    final b = state.bill(id);
    if (b != null) saveBill(b.copyWith(archived: archived));
  }

  void markPaid(Bill b, DateTime cycle,
      {required double amount, DateTime? paidOn, String? note, bool skipped = false, PayMethod? method}) {
    final p = Payment(
      id: newId(),
      billId: b.id,
      cycle: cycle,
      paidOn: dateOnly(paidOn ?? DateTime.now()),
      amount: skipped ? 0 : amount,
      note: note,
      skipped: skipped,
      method: skipped ? null : method,
    );
    _save(state.copyWith(payments: [
      ...state.payments.where((x) => !(x.billId == b.id && x.cycle == cycle)),
      p,
    ]));
  }

  void deletePayment(String id) => _save(state.copyWith(payments: state.payments.where((p) => p.id != id).toList()));

  void restorePayment(Payment p) => _save(state.copyWith(payments: [...state.payments, p]));

  /// Records this cycle's actual bill, replacing any earlier one for the cycle.
  void saveStatement(Statement s) => _save(state.copyWith(statements: [
        ...state.statements.where((x) => !(x.billId == s.billId && x.cycle == s.cycle)),
        s,
      ]));

  void deleteStatement(String id) =>
      _save(state.copyWith(statements: state.statements.where((s) => s.id != id).toList()));

  void saveRenewal(Renewal r) {
    final exists = state.renewals.any((x) => x.id == r.id);
    _save(state.copyWith(
        renewals: exists ? [for (final x in state.renewals) x.id == r.id ? r : x] : [...state.renewals, r]));
  }

  void deleteRenewal(String id) => _save(state.copyWith(renewals: state.renewals.where((r) => r.id != id).toList()));

  void replaceAll(AppData d) => _save(_settle(d));
}

class Settings {
  const Settings({
    this.theme = ThemeMode.system,
    this.filipino = false,
    this.reminderHour = 9,
    this.defaultRemindDays = 3,
    this.askedNotifications = false,
    this.monthlyBudget,
    this.lastBackup,
    this.backupSnoozedUntil,
  });

  final ThemeMode theme;
  final bool filipino;

  /// Hour of day reminders go off.
  final int reminderHour;
  final int defaultRemindDays;
  final bool askedNotifications;

  /// Monthly limit for bills, or null for none.
  final double? monthlyBudget;

  final DateTime? lastBackup;

  /// "Later" on the backup nudge hides it until this date.
  final DateTime? backupSnoozedUntil;

  Settings copyWith({
    ThemeMode? theme,
    bool? filipino,
    int? reminderHour,
    int? defaultRemindDays,
    bool? askedNotifications,
    double? Function()? monthlyBudget,
    DateTime? Function()? lastBackup,
    DateTime? Function()? backupSnoozedUntil,
  }) =>
      Settings(
        theme: theme ?? this.theme,
        filipino: filipino ?? this.filipino,
        reminderHour: reminderHour ?? this.reminderHour,
        defaultRemindDays: defaultRemindDays ?? this.defaultRemindDays,
        askedNotifications: askedNotifications ?? this.askedNotifications,
        monthlyBudget: monthlyBudget != null ? monthlyBudget() : this.monthlyBudget,
        lastBackup: lastBackup != null ? lastBackup() : this.lastBackup,
        backupSnoozedUntil: backupSnoozedUntil != null ? backupSnoozedUntil() : this.backupSnoozedUntil,
      );

  Map<String, dynamic> toJson() => {
        'theme': theme.name,
        'filipino': filipino,
        'reminderHour': reminderHour,
        'defaultRemindDays': defaultRemindDays,
        'askedNotifications': askedNotifications,
        'monthlyBudget': monthlyBudget,
        'lastBackup': lastBackup == null ? null : isoDate(lastBackup!),
        'backupSnoozedUntil': backupSnoozedUntil == null ? null : isoDate(backupSnoozedUntil!),
      };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        theme: ThemeMode.values.firstWhere((t) => t.name == j['theme'], orElse: () => ThemeMode.system),
        filipino: j['filipino'] as bool? ?? false,
        reminderHour: (j['reminderHour'] as num?)?.toInt() ?? 9,
        defaultRemindDays: (j['defaultRemindDays'] as num?)?.toInt() ?? 3,
        askedNotifications: j['askedNotifications'] as bool? ?? false,
        monthlyBudget: (j['monthlyBudget'] as num?)?.toDouble(),
        lastBackup: j['lastBackup'] == null ? null : parseIsoDate(j['lastBackup'] as String),
        backupSnoozedUntil: j['backupSnoozedUntil'] == null ? null : parseIsoDate(j['backupSnoozedUntil'] as String),
      );
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() {
    final raw = ref.read(prefsProvider).getString(_settingsKey);
    if (raw == null) return const Settings();
    try {
      return Settings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const Settings();
    }
  }

  void update(Settings Function(Settings) f) {
    state = f(state);
    ref.read(prefsProvider).setString(_settingsKey, jsonEncode(state.toJson()));
  }
}

/// Picks English or Filipino text: `t('Paid', 'Bayad na')`.
class Tr {
  const Tr(this.filipino);
  final bool filipino;
  String call(String en, String fil) => filipino ? fil : en;
}

final trProvider = Provider<Tr>((ref) => Tr(ref.watch(settingsProvider.select((s) => s.filipino))));
