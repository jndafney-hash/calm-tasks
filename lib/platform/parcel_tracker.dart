import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/parcels.dart';
import '../data/task_store.dart';

typedef PostJson = Future<Map<String, Object?>> Function(
  Uri uri,
  Map<String, Object?> body,
  String key,
);

/// Packages, kept in pref `parcels`; live status from Ship24 with the
/// user's own free key (pref `ship24_key`). Checked when the app opens or
/// comes back, at most every 3 hours (pull to refresh for now); delivered
/// ones aren't checked again. Nothing runs in the background.
class ParcelTracker extends ChangeNotifier {
  ParcelTracker(this._store, {PostJson? post}) : _post = post ?? _httpPost {
    _store.addListener(_reload);
    _reload();
  }

  static final _forStore = Expando<ParcelTracker>();
  static ParcelTracker of(TaskStore store) =>
      _forStore[store] ??= ParcelTracker(store);

  static const _every = Duration(hours: 3);
  static final _track = Uri.parse(
    'https://api.ship24.com/public/v1/trackers/track',
  );

  final TaskStore _store;
  final PostJson _post;
  String? _raw;
  List<Parcel> parcels = const [];
  bool loading = false;

  /// Last problem with the key or service ("Key not accepted").
  String? error;

  String? get _key {
    final k = _store.pref('ship24_key');
    return k == null || k.isEmpty ? null : k;
  }

  bool get hasKey => _key != null;

  Future<void> setKey(String? key) async {
    await _store.setPref('ship24_key', key?.trim() ?? '');
    error = null;
    notifyListeners();
    if (key != null) unawaited(refresh(force: true));
  }

  void _reload() {
    final raw = _store.pref('parcels');
    if (raw == _raw) return;
    _raw = raw;
    parcels = parseParcels(raw);
    notifyListeners();
  }

  List<Parcel> get active => [
    for (final p in parcels)
      if (!p.delivered) p,
  ];

  Future<void> _save(List<Parcel> next) async {
    parcels = next;
    _raw = encodeParcels(next);
    notifyListeners();
    await _store.setPref('parcels', _raw!);
  }

  /// Adds a package and checks it straight away (with a key).
  Future<Parcel?> add(String number, String label) async {
    final n = cleanTrackingNumber(number);
    if (!looksLikeTracking(n)) return null;
    final existing = parcels.where((p) => p.number == n).firstOrNull;
    if (existing != null) return existing;
    final p = Parcel(
      id: '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}',
      number: n,
      label: label.trim(),
      carrier: guessCarrier(n),
      added: _store.now,
    );
    await _save([p, ...parcels]);
    unawaited(_check(p.id));
    return p;
  }

  Future<void> rename(String id, String label) => _save([
    for (final p in parcels)
      if (p.id == id) p.copyWith(label: label.trim()) else p,
  ]);

  Future<void> remove(String id) => _save([
    for (final p in parcels)
      if (p.id != id) p,
  ]);

  Future<void> restore(Parcel p, int at) =>
      _save([...parcels]..insert(at.clamp(0, parcels.length), p));

  /// Delivered more than 2 weeks ago: tidied away.
  Future<void> tidy() async {
    final cut = _store.now.subtract(const Duration(days: 14));
    final keep = [
      for (final p in parcels)
        if (!p.delivered || (p.checkedAt ?? p.added).isAfter(cut)) p,
    ];
    if (keep.length != parcels.length) await _save(keep);
  }

  /// Checks undelivered packages (at most every 3 h unless [force]).
  Future<void> refresh({bool force = false}) async {
    // Callers may be building (initState, didChangeDependencies): start
    // after this frame's build, not inside it.
    await Future<void>.value();
    if (loading || _key == null) return;
    final now = _store.now;
    final due = [
      for (final p in parcels)
        if (!p.delivered &&
            (force ||
                p.checkedAt == null ||
                now.difference(p.checkedAt!) >= _every))
          p.id,
    ];
    if (due.isEmpty) return;
    loading = true;
    notifyListeners();
    try {
      for (final id in due) {
        if (!await _check(id)) break;
      }
      await tidy();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// False when the key is refused (stop checking the rest).
  Future<bool> _check(String id) async {
    final key = _key;
    final p = parcels.where((x) => x.id == id).firstOrNull;
    if (key == null || p == null) return true;
    try {
      final json = await _post(_track, {'trackingNumber': p.number}, key);
      final next = applyShip24(p, json, _store.now);
      error = null;
      await _save([for (final x in parcels) x.id == id ? next : x]);
      return true;
    } on HttpException catch (e) {
      final m = e.message;
      if (m == '401' || m == '403') {
        error = 'Ship24 didn’t accept the key. Check it in Settings.';
        notifyListeners();
        return false;
      }
      if (m == '429') {
        error = 'Ship24’s free limit is used up for now.';
        notifyListeners();
        return false;
      }
      await _save([
        for (final x in parcels)
          x.id == id ? x.copyWith(error: 'Couldn’t check ($m)') : x,
      ]);
      return true;
    } catch (_) {
      // Offline etc.: keep what we had.
      return true;
    }
  }

  @override
  void dispose() {
    _store.removeListener(_reload);
    super.dispose();
  }
}

Future<Map<String, Object?>> _httpPost(
  Uri uri,
  Map<String, Object?> body,
  String key,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(uri);
    req.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $key')
      ..contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > 1024 * 1024) throw const HttpException('too big');
    }
    if (res.statusCode >= 400) throw HttpException('${res.statusCode}');
    final j = jsonDecode(utf8.decode(bytes));
    return j is Map<String, Object?> ? j : const {};
  } finally {
    client.close();
  }
}
