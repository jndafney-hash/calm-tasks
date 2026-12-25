import 'dart:async';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Build 332: the phone side of the Vault (VaultKey.kt). The Vault's key
/// wrapped by a Keystore key that only works for 20 s after you unlock
/// with your fingerprint or screen lock; copying secrets marked sensitive
/// and wiped from the clipboard after 30 s. Nothing here is ever logged.
class VaultKey {
  VaultKey._();
  static const _ch = MethodChannel('calm_tasks/files');
  static final _auth = LocalAuthentication();

  /// For tests: replaces the phone.
  static Future<String?> Function(String method, String text)? testCall;

  static Future<String?> _call(String m, String text) async {
    if (testCall != null) return testCall!(m, text);
    try {
      return await _ch.invokeMethod<String>(m, {'text': text});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return 'error';
    }
  }

  /// Fingerprint or screen lock, fresh each time (no grace period).
  static Future<bool> ask(String reason) async {
    if (testCall != null) return true;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  /// [b64] wrapped, "auth" (ask first), "gone", "error" or null (no phone).
  static Future<String?> wrap(String b64) => _call('vaultWrap', b64);
  static Future<String?> unwrap(String sealed) => _call('vaultUnwrap', sealed);
  static Future<void> drop() => _call('vaultDrop', '');

  static Timer? _wipe;

  /// Copies [text] marked sensitive; clears it after [keep] unless you
  /// copied something else meanwhile.
  static Future<void> copySecret(
    String label,
    String text, {
    Duration keep = const Duration(seconds: 30),
  }) async {
    try {
      await _ch.invokeMethod<void>('copySecret', {
        'label': label,
        'text': text,
      });
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: text));
    }
    _wipe?.cancel();
    _wipe = Timer(keep, () async {
      try {
        await _ch.invokeMethod<void>('clearClipIf', {'text': text});
      } catch (_) {
        // Not Android: nothing to clear.
      }
    });
  }
}
