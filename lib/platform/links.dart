import 'package:flutter/services.dart';

/// Opens tel:, smsto:, mailto:, https: and geo: links in the phone's apps.
/// Native side: MainActivity, channel `calm_tasks/links`.
class Links {
  static const _channel = MethodChannel('calm_tasks/links');

  /// False if no app could open it.
  static Future<bool> open(Uri uri) async {
    try {
      return await _channel.invokeMethod<bool>('open', {
            'uri': uri.toString(),
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Android's share sheet with [text] (pick Claude, or Copy). False if
  /// it couldn't open.
  /// [files] (the app's own Test Run files) go along, e.g. screenshots.
  static Future<bool> share(
    String text, {
    List<String> files = const [],
  }) async {
    try {
      return await _channel.invokeMethod<bool>('share', {
            'text': text,
            if (files.isNotEmpty) 'files': files,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
