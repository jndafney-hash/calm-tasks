import 'dart:convert';
import 'dart:io';

import '../core/supplies.dart';
import '../data/api_limits.dart';
import '../data/task_store.dart';

/// The services prices can come from, in the order they're tried.
enum PriceService {
  /// Google Shopping through SerpApi (pref `serp_key`).
  serpApi('SerpApi', 'serpapi.com'),

  /// Backup: Google Shopping through Serper (pref `serper_key`), used once
  /// SerpApi's searches for the month are gone (or with no SerpApi key).
  serper('Serper', 'serper.dev');

  const PriceService(this.label, this.site);
  final String label;
  final String site;

  String get pref => this == serpApi ? 'serp_key' : 'serper_key';
}

/// Looks a product up for prices at many stores, with the user's own keys.
/// Only the words you searched (and the key) are sent. Answers are kept
/// for 7 days, across restarts (pref `price.cache`), so the same search
/// never uses up another one; searches only run when you press search.
class PriceSearch {
  PriceSearch(
    this._store, {
    Future<Map<String, Object?>> Function(Uri)? get,
    Future<Map<String, Object?>> Function(
      Uri,
      Map<String, String> headers,
      Map<String, Object?> body,
    )?
    post,
  }) : _get = get ?? _httpGet,
       _post = post ?? _httpPost;

  static final _forStore = Expando<PriceSearch>();
  static PriceSearch of(TaskStore store) =>
      _forStore[store] ??= PriceSearch(store);

  final TaskStore _store;
  final Future<Map<String, Object?>> Function(Uri) _get;
  final Future<Map<String, Object?>> Function(
    Uri,
    Map<String, String>,
    Map<String, Object?>,
  )
  _post;

  /// For tests: replaces the notification.
  Future<bool> Function(String, String)? notify;

  /// SerpApi's account numbers (its account API doesn't use a search).
  Future<void> _account(String key) async {
    try {
      final j = await _get(
        Uri.https('serpapi.com', '/account.json', {'api_key': key}),
      );
      final left = j['plan_searches_left'] ?? j['total_searches_left'];
      final total = j['searches_per_month'];
      if (left is num && total is num && total > 0) {
        await ApiLimits.saveExact(
          _store,
          'serpApi',
          left: left.toInt(),
          total: total.toInt(),
        );
      }
    } catch (_) {
      // Counting ourselves is fine.
    }
  }

  /// The service the last search was answered by (null = from memory).
  PriceService? lastFrom;

  String? keyOf(PriceService s) {
    final k = _store.pref(s.pref)?.trim();
    return k == null || k.isEmpty ? null : k;
  }

  /// The SerpApi key (kept for older callers).
  String? get key => keyOf(PriceService.serpApi);

  bool get hasKey => PriceService.values.any((s) => keyOf(s) != null);

  Future<void> setKey(String k) => setKeyOf(PriceService.serpApi, k);

  Future<void> setKeyOf(PriceService s, String k) async {
    await _store.setPref(s.pref, k.trim());
    // A new key: try it again this month.
    await _store.setQuietPref('price.out.${s.name}.$_month', '');
  }

  String get _month {
    final n = _store.now;
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  /// Searches made with [s] this month (counted here, not by the service).
  int usedThisMonth(PriceService s) =>
      int.tryParse(_store.pref('price.used.${s.name}.$_month') ?? '') ?? 0;

  /// [s] said its searches are gone for this month.
  bool isOut(PriceService s) =>
      _store.pref('price.out.${s.name}.$_month') == '1';

  static String _norm(String q) =>
      q.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Map<String, Object?> _cacheMap() {
    try {
      final j = jsonDecode(_store.pref('price.cache') ?? '');
      return j is Map<String, Object?> ? j : {};
    } catch (_) {
      return {};
    }
  }

  List<Offer>? _cached(String q) {
    final e = _cacheMap()[q];
    if (e is! Map || e['at'] is! int || e['o'] is! List) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(e['at'] as int);
    if (_store.now.difference(at).inDays >= 7) return null;
    return [for (final o in e['o'] as List) ?Offer.fromJson(o)];
  }

  /// Build 330: when the saved answer for [query] was fetched (null if
  /// none), so old prices can be marked as maybe out of date.
  DateTime? savedAt(String query) {
    final e = _cacheMap()[_norm(query)];
    if (e is! Map || e['at'] is! int) return null;
    return DateTime.fromMillisecondsSinceEpoch(e['at'] as int);
  }

  Future<void> _remember(String q, List<Offer> offers) async {
    final m = _cacheMap()
      ..[q] = {
        'at': _store.now.millisecondsSinceEpoch,
        'o': [for (final o in offers) o.toJson()],
      };
    // Keep the newest 40.
    final keys = m.keys.toList()
      ..sort((a, b) {
        int at(String k) => (m[k] as Map?)?['at'] as int? ?? 0;
        return at(b).compareTo(at(a));
      });
    for (final k in keys.skip(40)) {
      m.remove(k);
    }
    await _store.setQuietPref('price.cache', jsonEncode(m));
  }

  /// Listings for [query], or throws [HttpException] ('401', '429'…).
  /// Tries SerpApi, then the backup when SerpApi's month is used up.
  Future<List<Offer>> search(String query) async {
    final q = _norm(query);
    if (q.isEmpty || !hasKey) return const [];
    final hit = _cached(q);
    if (hit != null) {
      lastFrom = null;
      return hit;
    }
    HttpException? last;
    for (final s in PriceService.values) {
      final k = keyOf(s);
      if (k == null || isOut(s)) continue;
      try {
        final offers = await _ask(s, k, q);
        await _store.setQuietPref(
          'price.used.${s.name}.$_month',
          '${usedThisMonth(s) + 1}',
        );
        final all = 'price.used.${s.name}.all';
        await _store.setQuietPref(
          all,
          '${(int.tryParse(_store.pref(all) ?? '') ?? 0) + 1}',
        );
        if (s == PriceService.serpApi) await _account(k);
        await ApiLimits.check(_store, notify: notify);
        lastFrom = s;
        await _remember(q, offers);
        return offers;
      } on HttpException catch (e) {
        last = e;
        if (e.message == '429') {
          await _store.setQuietPref('price.out.${s.name}.$_month', '1');
          await ApiLimits.check(_store, notify: notify);
          continue; // the backup's turn
        }
        rethrow;
      }
    }
    throw last ?? const HttpException('429');
  }

  Future<List<Offer>> _ask(PriceService s, String key, String q) async {
    switch (s) {
      case PriceService.serpApi:
        final j = await _get(
          Uri.https('serpapi.com', '/search.json', {
            'engine': 'google_shopping',
            'q': q,
            'gl': 'us',
            'hl': 'en',
            'api_key': key,
          }),
        );
        final err = j['error'];
        if (err is String) {
          final e = err.toLowerCase();
          throw HttpException(
            e.contains('invalid api key')
                ? '401'
                : e.contains('run out') || e.contains('limit')
                ? '429'
                : err,
          );
        }
        return parseShoppingResults(j);
      case PriceService.serper:
        final j = await _post(
          Uri.https('google.serper.dev', '/shopping'),
          {'X-API-KEY': key},
          {'q': q, 'gl': 'us', 'hl': 'en'},
        );
        final msg = j['message'];
        if (msg is String && j['shopping'] == null) {
          final e = msg.toLowerCase();
          throw HttpException(
            e.contains('unauthorized') || e.contains('invalid')
                ? '401'
                : e.contains('credit') || e.contains('limit')
                ? '429'
                : msg,
          );
        }
        return parseSerperShopping(j);
    }
  }
}

/// Serper's `/shopping` answer: `shopping[]` with title, source, link,
/// price ("$12.99"), imageUrl, rating. Unknown shapes give nothing.
List<Offer> parseSerperShopping(Map<String, Object?> json) {
  final raw = json['shopping'];
  if (raw is! List) return const [];
  String s(Object? v) => v is String ? v : '';
  double? price(Object? v) {
    if (v is num) return v.toDouble();
    final m = RegExp(r'[\d,]+(\.\d+)?').firstMatch(s(v));
    return m == null ? null : double.tryParse(m[0]!.replaceAll(',', ''));
  }

  return [
    for (final r in raw)
      if (r is Map && r['title'] is String)
        Offer(
          title: (r['title'] as String).trim(),
          store: s(r['source']),
          price: price(r['price']),
          link: s(r['link']),
          image: s(r['imageUrl']),
          rating: r['rating'] is num ? (r['rating'] as num).toDouble() : null,
        ),
  ];
}

Future<Map<String, Object?>> _read(HttpClientResponse res) async {
  final body = await res.transform(utf8.decoder).join();
  if (res.statusCode == 401 || res.statusCode == 403) {
    throw const HttpException('401');
  }
  if (res.statusCode == 429) throw const HttpException('429');
  final j = jsonDecode(body);
  return j is Map<String, Object?> ? j : <String, Object?>{};
}

Future<Map<String, Object?>> _httpGet(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(uri);
    req.headers.set('User-Agent', 'CalmTasks');
    return await _read(await req.close().timeout(const Duration(seconds: 25)));
  } finally {
    client.close();
  }
}

Future<Map<String, Object?>> _httpPost(
  Uri uri,
  Map<String, String> headers,
  Map<String, Object?> body,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.postUrl(uri);
    req.headers.set('User-Agent', 'CalmTasks');
    req.headers.contentType = ContentType.json;
    headers.forEach(req.headers.set);
    req.write(jsonEncode(body));
    return await _read(await req.close().timeout(const Duration(seconds: 25)));
  } finally {
    client.close();
  }
}
