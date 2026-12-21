import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Talks to the native home screen widget (Android: TodayWidgetProvider).
/// On platforms without a widget every call quietly does nothing.
class HomeWidgetBridge {
  HomeWidgetBridge() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launchAction' && call.arguments is String) {
        _actions.add(call.arguments as String);
      }
    });
  }

  static const _channel = MethodChannel('calm_tasks/widget');
  final _actions = StreamController<String>.broadcast();

  /// Actions the widget asked for while the app was already running
  /// (e.g. `quick_add`).
  Stream<String> get actions => _actions.stream;

  /// Redraws the widget from the database.
  Future<void> refresh() async {
    try {
      await _channel.invokeMethod<void>('refresh');
    } on MissingPluginException {
      // No widget on this platform.
    } on PlatformException catch (e) {
      debugPrint('widget refresh failed: $e');
    }
  }

  /// The action the app was opened with from the widget, if any (once).
  Future<String?> takeLaunchAction() async {
    try {
      return await _channel.invokeMethod<String>('takeLaunchAction');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
