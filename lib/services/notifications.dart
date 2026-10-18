import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/schedule.dart';
import '../state/store.dart';

/// Local reminders on Android and iOS. The phone schedules them itself, so
/// they fire with the app closed. The web has no equivalent; it uses .ics.
class Notifications {
  Notifications._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// iOS keeps at most 64 pending notifications per app.
  static const _max = 60;

  /// Tests set this to false; they run as Android but have no plugin.
  @visibleForTesting
  static bool enabled = true;

  static bool get supported =>
      enabled && !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    // Bayarin is for Philippine bills, so reminders run on Manila time.
    tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Replaces every pending reminder with ones for the current data.
  static Future<void> reschedule(Ledger ledger, Settings settings) async {
    if (!supported) return;
    await init();
    final t = Tr(settings.filipino);
    final now = DateTime.now();
    final items = <(DateTime, String, String)>[];

    DateTime at(DateTime day) => DateTime(day.year, day.month, day.day, settings.reminderHour);

    for (final b in ledger.activeBills) {
      final open = ledger.openCycles().where((c) => c.bill.id == b.id).toList();
      // Only the upcoming cycle; overdue ones already show on the home screen.
      final next = open.where((c) => !c.due.isBefore(ledger.today)).firstOrNull;
      if (next == null) continue;
      final amount = next.amount == null ? '' : ' (₱${next.amount!.toStringAsFixed(2)})';
      final verb = b.autoDebit ? t('will be auto-debited', 'ay ide-debit') : t('is due', 'ay due na');
      if (b.remindDaysBefore > 0) {
        items.add((
          at(next.due.subtract(Duration(days: b.remindDaysBefore))),
          b.name,
          t('$verb in ${b.remindDaysBefore} days$amount', '$verb sa loob ng ${b.remindDaysBefore} araw$amount'),
        ));
      }
      items.add((at(next.due), b.name, t('$verb today$amount', '$verb ngayon$amount')));
    }

    for (final r in ledger.data.renewals) {
      for (final days in {r.remindDaysBefore, 30, 7, 0}) {
        if (days > r.remindDaysBefore) continue;
        final when = at(r.expiresOn.subtract(Duration(days: days)));
        items.add((
          when,
          r.name,
          days == 0
              ? t('Expires today. Renew it now.', 'Mag-e-expire ngayon. I-renew na.')
              : t('Expires in $days days. Time to renew.', 'Mag-e-expire sa $days araw. Oras nang mag-renew.'),
        ));
      }
    }

    final upcoming = items.where((i) => i.$1.isAfter(now)).toList()..sort((a, b) => a.$1.compareTo(b.$1));
    await _plugin.cancelAll();
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'reminders',
        'Bill reminders',
        channelDescription: 'Upcoming bills and expiring documents',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    for (var i = 0; i < upcoming.length && i < _max; i++) {
      final (time, title, body) = upcoming[i];
      await _plugin.zonedSchedule(
        id: i,
        scheduledDate: tz.TZDateTime.from(time, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    }
  }
}
