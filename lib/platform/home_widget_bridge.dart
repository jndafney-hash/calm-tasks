import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'dart:io';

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

  Timer? _pending;
  static final _testing = Platform.environment.containsKey('FLUTTER_TEST');

  /// Redraws the widgets (and resets reminders) from the database. Changes
  /// in quick succession (typing, several ticks) share one redraw, a
  /// moment later: each redraw reads the database and wakes the launcher.
  Future<void> refresh() async {
    if (_testing) return refreshNow();
    _pending?.cancel();
    _pending = Timer(const Duration(milliseconds: 1200), refreshNow);
  }

  /// Runs a waiting redraw now (the app is going to the background).
  Future<void> flush() async {
    if (_pending?.isActive ?? false) await refreshNow();
  }

  Future<void> refreshNow() async {
    _pending?.cancel();
    _pending = null;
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
