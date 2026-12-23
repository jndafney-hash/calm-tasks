import 'package:flutter/services.dart';

/// An app on the phone.
typedef PhoneApp = ({String pkg, String label});

/// The phone's apps: list them, their icons, open one. Native side:
/// Apps.kt (launcher apps only, via a `<queries>` entry; nothing is sent
/// anywhere).
class PhoneApps {
  static const _channel = MethodChannel('calm_tasks/links');
  static final _icons = <String, Future<Uint8List?>>{};

  static Future<List<PhoneApp>> list() async {
    try {
      final l = await _channel.invokeListMethod<Map>('apps') ?? const [];
      return [
        for (final m in l)
          if (m['pkg'] is String)
            (pkg: m['pkg'] as String, label: '${m['label'] ?? m['pkg']}'),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Its icon (PNG), cached; null if it isn't installed.
  static Future<Uint8List?> icon(String pkg) => _icons[pkg] ??= () async {
    try {
      return await _channel.invokeMethod<Uint8List>('appIcon', {'pkg': pkg});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }();

  /// False if it isn't installed any more.
  static Future<bool> open(String pkg) async {
    try {
      return await _channel.invokeMethod<bool>('openApp', {'pkg': pkg}) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
