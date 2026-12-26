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

  /// Build 378: this phone, for bug reports ("samsung SM-F956U ·
  /// Android 16"); '' if it can't tell.
  static Future<String> device() async {
    try {
      return await _channel.invokeMethod<String>('device') ?? '';
    } on MissingPluginException {
      return '';
    } on PlatformException {
      return '';
    }
  }

  /// Build 312: copies [files] (the app's own pictures) to the phone's
  /// photos, so the chat's photo picker offers them first. How many.
  static Future<int> toPhotos(List<String> files) async {
    if (files.isEmpty) return 0;
    try {
      return await _channel.invokeMethod<int>('toPhotos', {'files': files}) ??
          0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }
}
