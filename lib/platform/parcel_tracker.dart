import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/parcels.dart';
import '../core/trash.dart';
import '../data/task_store.dart';

/// One HTTP call: JSON (or nothing) back; `HttpException('<status>')` on
/// an error status.
typedef HttpCall = Future<Map<String, Object?>> Function(
  String method,
  Uri uri, {
  Map<String, String> headers,
  String? body,
});

/// Which service checks a package.
enum Tracking { ups, fedex, ship24 }

/// Packages, kept in pref `parcels`. Live status straight from UPS and
/// FedEx with the user's own free developer keys (prefs `ups_id` /
/// `ups_secret`, `fedex_id` / `fedex_secret`), or Ship24 (pref
/// `ship24_key`, a paid plan) for any carrier. Others: status set by hand
/// plus the carrier's page. Checked when the app opens or comes back, at
/// most every 3 hours; delivered ones aren't checked again. Nothing runs
/// in the background.
class ParcelTracker extends ChangeNotifier {
  ParcelTracker(this._store, {HttpCall? http}) : _http = http ?? _httpCall {
    _store.addListener(_reload);
    _reload();
  }

  static final _forStore = Expando<ParcelTracker>();
  static ParcelTracker of(TaskStore store) =>
      _forStore[store] ??= ParcelTracker(store);

  static const _every = Duration(hours: 3);
  static final _ship24 = Uri.parse(
    'https://api.ship24.com/public/v1/trackers/track',
  );
  static final _upsToken = Uri.parse(
    'https://onlinetools.ups.com/security/v1/oauth/token',
  );
  static Uri _upsTrack(String n) => Uri.parse(
    'https://onlinetools.ups.com/api/track/v1/details/'
    '${Uri.encodeComponent(n)}?locale=en_US&returnSignature=false',
  );
  static final _fedexToken = Uri.parse('https://apis.fedex.com/oauth/token');
  static final _fedexTrack = Uri.parse(
    'https://apis.fedex.com/track/v1/trackingnumbers',
  );

  final TaskStore _store;
  final HttpCall _http;
  final _tokens = <Tracking, (String, DateTime)>{};
  String? _raw;
  List<Parcel> parcels = const [];
  bool loading = false;

  /// Last problem with the key or service ("Key not accepted").
  String? error;

  String? _pref(String k) {
    final v = _store.pref(k)?.trim();
    return v == null || v.isEmpty ? null : v;
  }

  String? get _key => _pref('ship24_key');
  bool get hasUps => _pref('ups_id') != null && _pref('ups_secret') != null;
  bool get hasFedex =>
      _pref('fedex_id') != null && _pref('fedex_secret') != null;
  bool get hasShip24 => _key != null;

  /// Any live status at all.
  bool get hasKey => hasUps || hasFedex || hasShip24;

  /// Who checks [p], or null (status by hand).
  Tracking? serviceFor(Parcel p) => switch (p.carrier) {
    Carrier.ups when hasUps => Tracking.ups,
    Carrier.fedex when hasFedex => Tracking.fedex,
    _ when hasShip24 => Tracking.ship24,
    _ => null,
  };

  /// Saves one service's keys (empty = remove) and checks again.
  Future<void> setKeys(Tracking t, String id, [String secret = '']) async {
    switch (t) {
      case Tracking.ups:
        await _store.setPref('ups_id', id.trim());
        await _store.setPref('ups_secret', secret.trim());
      case Tracking.fedex:
        await _store.setPref('fedex_id', id.trim());
        await _store.setPref('fedex_secret', secret.trim());
      case Tracking.ship24:
        await _store.setPref('ship24_key', id.trim());
    }
    _tokens.remove(t);
    error = null;
    notifyListeners();
    if (id.trim().isNotEmpty) unawaited(refresh(force: true));
  }

  /// Kept for the old Ship24-only screens.
  Future<void> setKey(String? key) => setKeys(Tracking.ship24, key ?? '');

  /// Status set by hand: noted in the updates, and kept until the
  /// carrier posts something newer.
  Future<void> setStage(String id, ParcelStage stage) => _save([
    for (final p in parcels)
      if (p.id == id)
        p.copyWith(
          stage: stage,
          manualAt: _store.now,
          clearError: true,
          events: sortEvents([
            ParcelEvent(
              _store.now,
              'Marked ${stageLabel(stage).toLowerCase()}',
              null,
              mine: true,
            ),
            ...p.events,
          ]),
        )
      else
        p,
  ]);

  /// Changes one package (story fields, photos).
  Future<void> edit(String id, Parcel Function(Parcel) change) => _save([
    for (final p in parcels)
      if (p.id == id) change(p) else p,
  ]);

  /// An update you write yourself ("Seller says it shipped late").
  Future<void> addUpdate(String id, String text) {
    final t = text.trim();
    if (t.isEmpty) return Future.value();
    return edit(
      id,
      (p) => p.copyWith(
        events: sortEvents([
          ParcelEvent(_store.now, t, null, mine: true),
          ...p.events,
        ]),
      ),
    );
  }

  Future<void> removeUpdate(String id, ParcelEvent e) => edit(
    id,
    (p) => p.copyWith(
      events: [
        for (final x in p.events)
          if (!identical(x, e)) x,
      ],
    ),
  );

  /// Names used before, most used first ("Me" always there).
  List<String> get people =>
      _ranked([for (final p in parcels) p.forWho], first: 'Me');

  /// Stores used before, most used first.
  List<String> get shops => _ranked([for (final p in parcels) p.shop]);

  static List<String> _ranked(List<String> all, {String? first}) {
    final n = <String, int>{};
    for (final s in all) {
      if (s.trim().isNotEmpty) n[s.trim()] = (n[s.trim()] ?? 0) + 1;
    }
    final out = n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
    if (first != null && !out.contains(first)) out.insert(0, first);
    return out;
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
  Future<Parcel?> add(
    String number,
    String label, {
    String shop = '',
    String forWho = '',
  }) async {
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
      shop: shop.trim().isEmpty && guessCarrier(n) == Carrier.amazon
          ? 'Amazon'
          : shop.trim(),
      forWho: forWho.trim(),
    );
    await _save([p, ...parcels]);
    unawaited(_check(p.id));
    return p;
  }

  Future<void> rename(String id, String label) => _save([
    for (final p in parcels)
      if (p.id == id) p.copyWith(label: label.trim()) else p,
  ]);

  /// Removes a package; a copy goes to the Trash can.
  Future<void> remove(String id) async {
    final p = parcels.where((x) => x.id == id).firstOrNull;
    if (p != null) {
      await _store.putInTrash(
        TrashItem(
          key: 'parcel:$id',
          kind: 'parcel',
          section: TrashSection.packages,
          title: p.label.trim().isEmpty ? p.number : p.label.trim(),
          detail: p.label.trim().isEmpty ? '' : p.number,
          at: _store.now,
          data: {'parcel': p.toJson()},
        ),
      );
    }
    await _save([
      for (final p in parcels)
        if (p.id != id) p,
    ]);
  }

  Future<void> restore(Parcel p, int at) async {
    await _store.dropTrash('parcel:${p.id}');
    await _save([...parcels]..insert(at.clamp(0, parcels.length), p));
  }

  /// Back from the Trash can.
  Future<void> restoreFromTrash(TrashItem t) async {
    final p = Parcel.fromJson(t.data['parcel']);
    if (p != null) await _save([p, ...parcels.where((x) => x.id != p.id)]);
    await _store.dropTrash(t.key);
  }

  /// Delivered more than 2 weeks ago: tidied away, unless it has a
  /// story (notes, pictures, your updates).
  Future<void> tidy() async {
    final cut = _store.now.subtract(const Duration(days: 14));
    final keep = [
      for (final p in parcels)
        if (!p.delivered || p.hasStory || (p.checkedAt ?? p.added).isAfter(cut))
          p,
    ];
    if (keep.length != parcels.length) await _save(keep);
  }

  /// Checks undelivered packages (at most every 3 h unless [force]).
  Future<void> refresh({bool force = false}) async {
    // Callers may be building (initState, didChangeDependencies): start
    // after this frame's build, not inside it.
    await Future<void>.value();
    if (loading || !hasKey) return;
    final now = _store.now;
    final due = [
      for (final p in parcels)
        if (!p.delivered &&
            serviceFor(p) != null &&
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

  static String _name(Tracking t) => switch (t) {
    Tracking.ups => 'UPS',
    Tracking.fedex => 'FedEx',
    Tracking.ship24 => 'Ship24',
  };

  /// A sign-in token for UPS or FedEx (client credentials), reused until
  /// a minute before it runs out.
  Future<String> _token(Tracking t) async {
    final have = _tokens[t];
    if (have != null && _store.now.isBefore(have.$2)) return have.$1;
    final Map<String, Object?> j;
    if (t == Tracking.ups) {
      final basic = base64Encode(
        utf8.encode('${_pref('ups_id')}:${_pref('ups_secret')}'),
      );
      j = await _http(
        'POST',
        _upsToken,
        headers: {
          'Authorization': 'Basic $basic',
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: 'grant_type=client_credentials',
      );
    } else {
      j = await _http(
        'POST',
        _fedexToken,
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: Uri(
          queryParameters: {
            'grant_type': 'client_credentials',
            'client_id': _pref('fedex_id') ?? '',
            'client_secret': _pref('fedex_secret') ?? '',
          },
        ).query,
      );
    }
    final token = j['access_token'];
    if (token is! String || token.isEmpty) throw const HttpException('401');
    final secs = int.tryParse('${j['expires_in'] ?? ''}') ?? 3600;
    _tokens[t] = (
      token,
      _store.now.add(Duration(seconds: (secs - 60).clamp(60, 86400))),
    );
    return token;
  }

  Future<Parcel> _ask(Tracking t, Parcel p) async {
    final now = _store.now;
    switch (t) {
      case Tracking.ship24:
        final j = await _http(
          'POST',
          _ship24,
          headers: {
            'Authorization': 'Bearer $_key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'trackingNumber': p.number}),
        );
        return applyShip24(p, j, now);
      case Tracking.ups:
        final token = await _token(t);
        final j = await _http(
          'GET',
          _upsTrack(p.number),
          headers: {
            'Authorization': 'Bearer $token',
            'transId': '${now.microsecondsSinceEpoch}',
            'transactionSrc': 'CalmTasks',
          },
        );
        return applyUps(p, j, now);
      case Tracking.fedex:
        final token = await _token(t);
        final j = await _http(
          'POST',
          _fedexTrack,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
            'X-locale': 'en_US',
          },
          body: jsonEncode({
            'includeDetailedScans': true,
            'trackingInfo': [
              {
                'trackingNumberInfo': {'trackingNumber': p.number},
              },
            ],
          }),
        );
        return applyFedex(p, j, now);
    }
  }

  /// False when the keys are refused or the limit is hit (stop checking).
  Future<bool> _check(String id) async {
    final p = parcels.where((x) => x.id == id).firstOrNull;
    final t = p == null ? null : serviceFor(p);
    if (p == null || t == null) return true;
    try {
      final next = keepMine(p, await _ask(t, p));
      error = null;
      await _save([for (final x in parcels) x.id == id ? next : x]);
      return true;
    } on HttpException catch (e) {
      final m = e.message;
      if (m == '401' || m == '403') {
        _tokens.remove(t);
        error =
            '${_name(t)} didn’t accept the keys. Check them under Live status.';
        notifyListeners();
        return false;
      }
      if (m == '429') {
        error = '${_name(t)}’s limit is used up for now.';
        notifyListeners();
        return false;
      }
      await _save([
        for (final x in parcels)
          x.id == id
              ? x.copyWith(
                  error: m == '404'
                      ? '${_name(t)} doesn’t know this number yet'
                      : 'Couldn’t check ($m)',
                  checkedAt: _store.now,
                )
              : x,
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

Future<Map<String, Object?>> _httpCall(
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  String? body,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.openUrl(method, uri);
    headers.forEach(req.headers.set);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) req.add(utf8.encode(body));
    final res = await req.close().timeout(const Duration(seconds: 20));
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > 1024 * 1024) throw const HttpException('too big');
    }
    if (res.statusCode >= 400) throw HttpException('${res.statusCode}');
    if (bytes.isEmpty) return const {};
    final j = jsonDecode(utf8.decode(bytes));
    return j is Map<String, Object?> ? j : const {};
  } finally {
    client.close();
  }
}

/// After a live check: your own updates stay, and a status you set stays
/// until the carrier posts something newer than it.
Parcel keepMine(Parcel before, Parcel after) {
  final mine = before.events.where((e) => e.mine);
  final live = after.events.where((e) => !e.mine).toList();
  final newest = live
      .map((e) => e.at)
      .whereType<DateTime>()
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
  final manual = before.manualAt;
  final keepStage =
      manual != null && (newest == null || !newest.isAfter(manual));
  return after.copyWith(
    events: sortEvents([...live, ...mine]),
    stage: keepStage ? before.stage : null,
  );
}
