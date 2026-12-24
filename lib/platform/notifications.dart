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
  static Future<bool> post(
    String title,
    String text, {
    int id = 7100000,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('post', {
            'title': title,
            'text': text,
            'id': id,
          }) ??
          false;
    } on MissingPluginException {
      return false;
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
