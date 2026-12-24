import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/reminders.dart';
import '../logic/schedule.dart';
import '../state/store.dart';
import 'reminder_actions.dart';
import 'serial.dart';

/// Local reminders on Android and iOS. The phone schedules them itself, so
/// they fire with the app closed. The web has no equivalent; it uses .ics.
class Notifications {
  Notifications._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static final _work = Serial();

  /// The "marked as paid" note. Reminder ids are all above 99.
  static const _confirmationId = 1;

  /// Opens the bill or renewal a tapped notification is about.
  static void Function(ReminderPayload payload)? onOpen;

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
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          // iOS takes button titles only here, so there is a set per language.
          notificationCategories: [
            for (final t in const [Tr(false), Tr(true)])
              for (final canMarkPaid in [true, false])
                DarwinNotificationCategory(_category(t, canMarkPaid), actions: [
                  if (canMarkPaid) DarwinNotificationAction.plain(markPaidAction, _markPaidLabel(t)),
                  DarwinNotificationAction.plain(snoozeAction, _snoozeLabel(t)),
                ]),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
      onDidReceiveBackgroundNotificationResponse: onReminderAction,
    );
    _ready = true;
  }

  static String _markPaidLabel(Tr t) => t('Mark paid', 'Bayad na');
  static String _snoozeLabel(Tr t) => t('Remind me tomorrow', 'Ipaalala bukas');
  static String _category(Tr t, bool canMarkPaid) =>
      'bill.${canMarkPaid ? 'pay' : 'snooze'}.${t.filipino ? 'fil' : 'en'}';

  static void _open(String? payload) {
    final p = ReminderPayload.tryParse(payload);
    if (p != null) onOpen?.call(p);
  }

  /// Calls [onOpen] if the app was started by tapping a notification.
  static Future<void> openFromLaunch() async {
    if (!supported) return;
    await init();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) _open(launch!.notificationResponse?.payload);
  }

  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  /// Brings the pending reminders in line with the current data, and clears
  /// ones on screen about bills that are paid or gone.
  static Future<void> reschedule(Ledger ledger, Settings settings, List<Snooze> snoozes) async {
    if (!supported) return;
    await _work.run(() => _reschedule(ledger, settings, snoozes));
  }

  static Future<void> _reschedule(Ledger ledger, Settings settings, List<Snooze> snoozes) async {
    await init();
    final t = Tr(settings.filipino);
    final now = DateTime.now();
    final plan = reminderPlan(ledger, hour: settings.reminderHour, filipino: settings.filipino, now: now, snoozes: snoozes)
        .take(_max)
        .toList();
    final planned = {for (final r in plan) r.id};
    final live = liveReminderIds(ledger);

    for (final p in await _plugin.pendingNotificationRequests()) {
      if (planned.contains(p.id)) continue;
      // Android may deliver a few minutes late. Leave those to arrive.
      final at = ReminderPayload.tryParse(p.payload)?.at;
      if (at != null && !at.isAfter(now) && live.contains(p.id)) continue;
      await _plugin.cancel(id: p.id);
    }
    for (final n in await _plugin.getActiveNotifications()) {
      final id = n.id;
      if (id == null || id == _confirmationId || live.contains(id) || planned.contains(id)) continue;
      await _plugin.cancel(id: id);
    }

    for (final r in plan) {
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime.from(r.at, tz.local),
        notificationDetails: _reminderDetails(r, t),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.payload.encode(),
      );
    }
  }

  static NotificationDetails _reminderDetails(Reminder r, Tr t) => NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Bill reminders',
          channelDescription: 'Upcoming bills and expiring documents',
          importance: Importance.high,
          priority: Priority.high,
          actions: r.target == null
              ? null
              : [
                  if (r.canMarkPaid) AndroidNotificationAction(markPaidAction, _markPaidLabel(t)),
                  AndroidNotificationAction(snoozeAction, _snoozeLabel(t)),
                ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: r.target == null ? null : _category(t, r.canMarkPaid)),
      );

  /// Quietly says what a reminder's button did, when the app is not on screen.
  static Future<void> confirm(ReminderResult result, Tr t) async {
    if (!supported) return;
    await init();
    final done = result.outcome == ReminderOutcome.paid || result.outcome == ReminderOutcome.snoozed;
    await _plugin.show(
      id: _confirmationId,
      title: result.message(t),
      body: result.outcome == ReminderOutcome.paid
          ? t('Wrong tap? Open the bill to undo it.', 'Napindot lang? Buksan ang bill para bawiin.')
          : null,
      payload: ReminderPayload(at: DateTime.now(), target: result.target).encode(),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'confirmations',
          'Confirmations',
          channelDescription: 'What a reminder button did',
          importance: Importance.low,
          priority: Priority.low,
          timeoutAfter: done ? 15000 : null,
        ),
        iOS: const DarwinNotificationDetails(presentSound: false),
      ),
    );
  }

  @visibleForTesting
  static Future<List<PendingNotificationRequest>> pending() => _plugin.pendingNotificationRequests();
}
