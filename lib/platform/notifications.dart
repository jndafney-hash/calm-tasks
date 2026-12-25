import 'dart:convert';

import 'package:flutter/services.dart';

/// Whether reminders can show: on, off (only phone Settings can change it),
/// or ask (Android will show its prompt).
enum NotifyState { on, off, ask }

/// Notification permission. Native side: MainActivity, channel
/// `calm_tasks/notifications`. Reminders themselves are scheduled natively
/// from the database (Reminders.kt) whenever the data changes.
class Notifications {
  static const _channel = MethodChannel('calm_tasks/notifications');

  static NotifyState _parse(String? s) => switch (s) {
    'on' => NotifyState.on,
    'ask' => NotifyState.ask,
    _ => NotifyState.off,
  };

  static Future<NotifyState> state() async {
    try {
      return _parse(await _channel.invokeMethod<String>('state'));
    } on MissingPluginException {
      return NotifyState.on;
    }
  }

  /// Shows Android's prompt if it still can; returns the state after.
  static Future<NotifyState> request() async {
    try {
      return _parse(await _channel.invokeMethod<String>('request'));
    } on MissingPluginException {
      return NotifyState.on;
    }
  }

  /// Shows a one-off notification now (false if it can't).
  /// Build 334: [open] = where tapping it goes (a notify link, see
  /// data/notify_links.dart); null = the app as it was.
  static Future<bool> post(
    String title,
    String text, {
    int id = 7100000,
    String? open,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('post', {
            'title': title,
            'text': text,
            'id': id,
            'open': ?open,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Build 328: the Clay bake timer in the notification shade, counting
  /// down to [endAt] (or showing [paused]), with an alert at the end.
  /// [endAt] and [paused] both null = take it away.
  static Future<void> bake({
    required String title,
    DateTime? endAt,
    String? paused,
    String doneTitle = '',
    String doneText = '',
  }) async {
    try {
      if (endAt == null && paused == null) {
        await _channel.invokeMethod<void>('bakeStop');
        return;
      }
      await _channel.invokeMethod<void>('bake', {
        'title': title,
        'endAt': endAt?.millisecondsSinceEpoch,
        'paused': paused,
        'doneTitle': doneTitle,
        'doneText': doneText,
      });
    } on MissingPluginException {
      // Not on Android.
    } on PlatformException {
      // Ignore: the timer still runs in the app.
    }
  }

  /// Build bells the Android background check still waits on (JSON);
  /// null where there's no such check (tests, other platforms).
  static Future<List<({String repo, int build})>?> bells() async {
    try {
      final s = await _channel.invokeMethod<String>('bells');
      if (s == null) return null;
      final j = jsonDecode(s);
      return [
        if (j is List)
          for (final e in j)
            if (e is Map && e['r'] is String && e['b'] is num)
              (repo: e['r'] as String, build: (e['b'] as num).toInt()),
      ];
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> setBells(String json) async {
    try {
      await _channel.invokeMethod<void>('setBells', {'json': json});
    } on MissingPluginException {
      // Tests / other platforms: the app's own check still rings.
    } catch (_) {}
  }

  /// Build 340: [json] = one device's battery watch (BatteryWatch.kt),
  /// null = stop checking it.
  static Future<void> setBatteryWatch(String id, String? json) async {
    try {
      await _channel.invokeMethod<void>('batteryWatch', {
        'id': id,
        'json': ?json,
      });
    } on MissingPluginException {
      // Tests / other platforms.
    } catch (_) {}
  }

  /// Readings the background check took for [id] (decodeBattery shape).
  static Future<List<Object?>> batterySamples(String id) async {
    try {
      final j = await _channel.invokeMethod<String>('batterySamples', {
        'id': id,
      });
      final v = j == null ? null : jsonDecode(j);
      return v is List ? v : const [];
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
