import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/widget_snapshot.dart';
import '../models/models.dart';
import '../state/store.dart';

/// The Android home-screen widget. The app only saves what it should show;
/// DueWidget.kt watches the saved value and redraws. That also works from the
/// isolate a reminder button runs in, where MainActivity's channel does not exist.
class HomeWidget {
  HomeWidget._();

  /// Also named in DueWidget.kt.
  static const snapshotKey = 'bayarin.widget.v1';
  static const _channel = MethodChannel('bayarin/widget');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> update(SharedPreferences prefs, AppData data, Settings settings) async {
    if (!supported) return;
    final snapshot = widgetSnapshot(data, manilaDate(DateTime.now()),
        filipino: settings.filipino, hideAmounts: settings.widgetHidesAmounts);
    await prefs.setString(snapshotKey, jsonEncode(snapshot));
  }

  /// Calls [onOpen] for a bill tapped on the widget, including the tap that
  /// started the app.
  static void listen(void Function(String billId) onOpen) {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') await _takeOpened(onOpen);
    });
    _takeOpened(onOpen);
  }

  static void stopListening() {
    if (supported) _channel.setMethodCallHandler(null);
  }

  /// Android keeps the tapped bill until it is asked for, so none is missed
  /// while the app starts and none opens twice.
  static Future<void> _takeOpened(void Function(String billId) onOpen) async {
    try {
      final id = await _channel.invokeMethod<String>('takeOpened');
      if (id != null) onOpen(id);
    } on MissingPluginException {
      // Widget tests run as Android with no Android side.
    }
  }

  /// The texts on a widget of this size in dp, drawn from what is saved now.
  /// Debug builds only.
  @visibleForTesting
  static Future<List<String>> render({required int width, required int height}) async =>
      await _channel.invokeListMethod<String>('render', {'width': width, 'height': height}) ?? const [];
}
