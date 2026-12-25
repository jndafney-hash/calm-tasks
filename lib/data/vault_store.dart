import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import '../core/vault.dart';
import '../platform/vault_key.dart';
import 'task_store.dart';

/// Build 332: the Vault, encrypted the way password managers do it.
///
/// - Your master password → Argon2id (19 MiB, 2 passes, OWASP's minimum)
///   with a random salt → a key that only wraps the Vault's own random
///   256-bit key. That key encrypts everything (AES-256-GCM, a fresh nonce
///   on every save, tagged so any change is caught).
/// - Saved in pref `vault.v1`: only salt, settings and encrypted bytes.
///   The master password is never stored; forget it and the Vault can't
///   be opened (by anyone).
/// - Fingerprint unlock (optional): the Vault key wrapped again by a
///   Keystore key that needs your fingerprint or screen lock
///   (platform/vault_key.dart).
/// - Locks after [autoLock] idle and whenever the app leaves the screen;
///   wrong passwords make you wait longer each time.
class VaultStore extends ChangeNotifier {
  VaultStore._(this._store);
  final TaskStore _store;

  static final _forStore = Expando<VaultStore>();
  static VaultStore of(TaskStore store) =>
      _forStore[store] ??= VaultStore._(store);

  /// Argon2id settings; tests use smaller ones.
  static int kdfMemory = 19456, kdfIterations = 2;

  static final _gcm = AesGcm.with256bits();
  static const _aadKey = 'calm-vault-key-v1';
  static const _aadData = 'calm-vault-data-v1';

  SecretKey? _key;
  List<VaultItem> _items = const [];
  DateTime? _touched;

  bool get exists => _env != null;
  bool get unlocked => _key != null;
  List<VaultItem> get items => _items;
  bool get canFingerprint => _env?['bio'] is String;

  Duration get autoLock =>
      Duration(minutes: int.tryParse(_store.pref('vault.autolock') ?? '') ?? 2);
  Future<void> setAutoLock(int minutes) =>
      _store.setQuietPref('vault.autolock', '$minutes');

  Map<String, Object?>? get _env {
    final raw = _store.pref('vault.v1');
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      return j is Map<String, Object?> ? j : null;
    } catch (_) {
      return null;
    }
  }

  static List<int> _random(int n) {
    final r = Random.secure();
    return List.generate(n, (_) => r.nextInt(256));
  }

  static Future<SecretKey> _kek(
    String password,
    List<int> salt, {
    required int m,
    required int t,
  }) => Argon2id(
    parallelism: 1,
    memory: m,
    iterations: t,
    hashLength: 32,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static Future<String> _seal(SecretKey k, List<int> clear, String aad) async {
    final box = await _gcm.encrypt(
      clear,
      secretKey: k,
      nonce: _gcm.newNonce(),
      aad: utf8.encode(aad),
    );
    return base64Encode(box.concatenation());
  }

  static Future<List<int>> _open(SecretKey k, String b64, String aad) =>
      _gcm.decrypt(
        SecretBox.fromConcatenation(
          base64Decode(b64),
          nonceLength: 12,
          macLength: 16,
        ),
        secretKey: k,
        aad: utf8.encode(aad),
      );

  /// Makes a new, empty Vault locked with [password] (open afterwards).
  Future<void> create(String password) async {
    final salt = _random(16);
    final m = kdfMemory, t = kdfIterations;
    final kek = await _kek(password, salt, m: m, t: t);
    final raw = _random(32);
    final key = SecretKey(raw);
    _key = key;
    _items = const [];
    await _write({
      'v': 1,
      'kdf': {'a': 'argon2id', 'm': m, 't': t, 'p': 1, 's': base64Encode(salt)},
      'w': await _seal(kek, raw, _aadKey),
    });
    touch();
  }

  /// How long to wait before trying the password again (null = now).
  Duration? get waitLeft {
    final until = int.tryParse(_store.pref('vault.wait') ?? '');
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until)
        .difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  /// True if [password] opened it. Wrong ones count; after 5 the wait
  /// doubles each time (30 s, 1 min, 2 min … up to 1 h).
  Future<bool> unlock(String password) async {
    final env = _env;
    if (env == null || waitLeft != null) return false;
    final kdf = env['kdf'] as Map;
    try {
      final kek = await _kek(
        password,
        base64Decode(kdf['s'] as String),
        m: (kdf['m'] as num).toInt(),
        t: (kdf['t'] as num).toInt(),
      );
      final raw = await _open(kek, env['w'] as String, _aadKey);
      await _openWith(SecretKey(raw), env);
      await _store.setQuietPref('vault.fails', '0');
      return true;
    } on SecretBoxAuthenticationError {
      final fails = (int.tryParse(_store.pref('vault.fails') ?? '') ?? 0) + 1;
      await _store.setQuietPref('vault.fails', '$fails');
      if (fails >= 5) {
        final secs = min(3600, 30 * (1 << min(fails - 5, 7)));
        await _store.setQuietPref(
          'vault.wait',
          '${DateTime.now().add(Duration(seconds: secs)).millisecondsSinceEpoch}',
        );
      }
      return false;
    }
  }

  Future<void> _openWith(SecretKey key, Map<String, Object?> env) async {
    final d = env['d'];
    var items = <VaultItem>[];
    if (d is String) {
      final clear = await _open(key, d, _aadData);
      final j = jsonDecode(utf8.decode(clear));
      items = [
        if (j is List)
          for (final x in j) ?VaultItem.fromJson(x),
      ];
    }
    _key = key;
    _items = items;
    touch();
  }

  /// Fingerprint / screen lock. "gone" = turned off (new fingerprint
  /// added): use the master password.
  Future<String> unlockWithPhone() async {
    final env = _env;
    final bio = env?['bio'];
    if (env == null || bio is! String) return 'off';
    if (!await VaultKey.ask('Open your Vault')) return 'cancel';
    final out = await VaultKey.unwrap(bio);
    if (out == null || out == 'auth' || out == 'error') return 'error';
    if (out == 'gone') {
      await _write({...env}..remove('bio'));
      return 'gone';
    }
    try {
      await _openWith(SecretKey(base64Decode(out)), env);
      return 'ok';
    } on SecretBoxAuthenticationError {
      return 'error';
    }
  }

  /// Turns fingerprint unlock on (Vault must be open). False if the phone
  /// can't.
  Future<bool> setFingerprint(bool on) async {
    final env = _env;
    final key = _key;
    if (env == null || key == null) return false;
    if (!on) {
      await VaultKey.drop();
      await _write({...env}..remove('bio'));
      return true;
    }
    if (!await VaultKey.ask('Turn on fingerprint unlock')) return false;
    final out = await VaultKey.wrap(base64Encode(await key.extractBytes()));
    if (out == null || out == 'auth' || out == 'gone' || out == 'error') {
      return false;
    }
    await _write({...env, 'bio': out});
    return true;
  }

  /// Re-wraps the Vault key with a new master password.
  Future<bool> changePassword(String old, String next) async {
    final env = _env;
    final key = _key;
    if (env == null || key == null) return false;
    final kdf = env['kdf'] as Map;
    try {
      final kek = await _kek(
        old,
        base64Decode(kdf['s'] as String),
        m: (kdf['m'] as num).toInt(),
        t: (kdf['t'] as num).toInt(),
      );
      await _open(kek, env['w'] as String, _aadKey);
    } on SecretBoxAuthenticationError {
      return false;
    }
    final salt = _random(16);
    final m = kdfMemory, t = kdfIterations;
    final kek2 = await _kek(next, salt, m: m, t: t);
    await _write({
      ...env,
      'kdf': {'a': 'argon2id', 'm': m, 't': t, 'p': 1, 's': base64Encode(salt)},
      'w': await _seal(kek2, await key.extractBytes(), _aadKey),
    });
    return true;
  }

  Future<void> _write(Map<String, Object?> env) async {
    await _store.setQuietPref('vault.v1', jsonEncode(env));
    notifyListeners();
  }

  Future<void> _saveItems(List<VaultItem> items) async {
    final key = _key;
    final env = _env;
    if (key == null || env == null) return;
    _items = items;
    final clear = utf8.encode(jsonEncode([for (final i in items) i.toJson()]));
    await _write({...env, 'd': await _seal(key, clear, _aadData)});
    touch();
  }

  Future<void> put(VaultItem item) => _saveItems([
    item,
    for (final i in _items)
      if (i.id != item.id) i,
  ]);

  Future<void> remove(String id) => _saveItems([
    for (final i in _items)
      if (i.id != id) i,
  ]);

  /// Note activity; the Vault locks [autoLock] after the last one.
  void touch() => _touched = DateTime.now();

  /// Locks if it's been idle too long (the Vault screen checks often).
  bool lockIfIdle() {
    final t = _touched;
    if (_key != null && t != null && DateTime.now().difference(t) > autoLock) {
      lock();
      return true;
    }
    return false;
  }

  void lock() {
    if (_key == null) return;
    _key = null;
    _items = const [];
    _touched = null;
    notifyListeners();
  }

  /// Deletes the whole Vault (asks first in the UI).
  Future<void> erase() async {
    lock();
    await VaultKey.drop();
    await _store.setQuietPref('vault.v1', '');
    notifyListeners();
  }
}
