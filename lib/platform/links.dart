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
}
