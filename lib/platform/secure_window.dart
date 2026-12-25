import 'package:flutter/services.dart';

/// Keeps the screen private (no screenshots, blank in Recents) while
/// anything holds it: locked notes.
class SecureWindow {
  SecureWindow._();

  static const _channel = MethodChannel('calm_tasks/files');
  static var _holds = 0;

  /// Build 332: a private screen (Vault, locked note) is open: the bug
  /// button takes no picture.
  static bool get on => _holds > 0;

  static void hold() {
    if (_holds++ == 0) _set(true);
  }

  static void release() {
    if (_holds == 0) return;
    if (--_holds == 0) _set(false);
  }

  static Future<void> _set(bool on) async {
    try {
      await _channel.invokeMethod<void>('secure', {'on': on});
    } on MissingPluginException {
      // Tests / not Android.
    } on PlatformException {
      // Older app shell: nothing to do.
    }
  }
}
