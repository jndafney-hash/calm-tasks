import 'package:flutter/services.dart';

import '../data/task_store.dart';

/// Your own Anthropic API key for ✨ hints. It is encrypted by the Android
/// Keystore (a key that never leaves the phone's secure hardware) and only
/// the encrypted text is saved (pref `ai.key`). Never logged, never in
/// backups' plain text, never sent anywhere but api.anthropic.com.
class AiKey {
  static const _channel = MethodChannel('calm_tasks/files');
  static const pref = 'ai.key';

  /// Swappable in tests.
  static Future<String?> Function(String) seal = _seal;
  static Future<String?> Function(String) unseal = _unseal;

  static Future<String?> _seal(String t) async {
    try {
      return await _channel.invokeMethod<String>('seal', {'text': t});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<String?> _unseal(String t) async {
    try {
      return await _channel.invokeMethod<String>('unseal', {'text': t});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static bool has(TaskStore s) => (s.pref(pref) ?? '').isNotEmpty;

  /// The key, decrypted only when a question is sent.
  static Future<String?> read(TaskStore s) async {
    final sealed = s.pref(pref);
    if (sealed == null || sealed.isEmpty) return null;
    return unseal(sealed);
  }

  /// false when the phone can't encrypt it (then nothing is saved).
  static Future<bool> save(TaskStore s, String key) async {
    final k = key.trim();
    if (!looksRight(k)) return false;
    final sealed = await seal(k);
    if (sealed == null || sealed.isEmpty) return false;
    await s.setPref(pref, sealed);
    return true;
  }

  static Future<void> clear(TaskStore s) => s.setPref(pref, '');

  static bool looksRight(String k) =>
      k.startsWith('sk-ant-') && k.length > 20 && !k.contains(' ');

  /// "sk-ant-…a1b2" for showing which key is saved.
  static String masked(String k) =>
      k.length < 12 ? '••••' : 'sk-ant-…${k.substring(k.length - 4)}';
}

/// Other keys you paste (Steam Web API, OpenXBL, SteamGridDB): locked the
/// same way as [AiKey], each in its own pref.
class SealedKey {
  const SealedKey(this.pref);
  final String pref;

  static const steam = SealedKey('key.steam');
  static const xbox = SealedKey('key.openxbl');
  static const art = SealedKey('key.steamgriddb');

  /// Build 372: an optional GitHub key (read-only) for the build tracker:
  /// 5,000 checks an hour instead of 60. Sent only to api.github.com.
  static const github = SealedKey('key.github');

  bool has(TaskStore s) => (s.pref(pref) ?? '').isNotEmpty;

  Future<String?> read(TaskStore s) async {
    final v = s.pref(pref);
    if (v == null || v.isEmpty) return null;
    return AiKey.unseal(v);
  }

  /// false when empty or the phone can't encrypt it.
  Future<bool> save(TaskStore s, String key) async {
    final k = key.trim();
    if (k.length < 8 || k.contains(' ')) return false;
    final sealed = await AiKey.seal(k);
    if (sealed == null || sealed.isEmpty) return false;
    await s.setPref(pref, sealed);
    return true;
  }

  Future<void> clear(TaskStore s) => s.setPref(pref, '');
}
