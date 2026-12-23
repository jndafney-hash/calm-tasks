import 'dart:convert';
import 'dart:io';

import '../core/supplies.dart';
import '../data/task_store.dart';

/// Looks a product up for prices at many stores: Google Shopping through
/// SerpApi, with the user's own key (pref `serp_key`). Only the words you
/// searched (and the key) are sent. Answers are kept for 12 hours so the
/// same search doesn't use up searches.
class PriceSearch {
  PriceSearch(this._store, {Future<Map<String, Object?>> Function(Uri)? get})
    : _get = get ?? _httpGet;

  static final _forStore = Expando<PriceSearch>();
  static PriceSearch of(TaskStore store) =>
      _forStore[store] ??= PriceSearch(store);

  final TaskStore _store;
  final Future<Map<String, Object?>> Function(Uri) _get;
  final _cache = <String, (DateTime, List<Offer>)>{};

  String? get key {
    final k = _store.pref('serp_key')?.trim();
    return k == null || k.isEmpty ? null : k;
  }

  bool get hasKey => key != null;

  Future<void> setKey(String k) => _store.setPref('serp_key', k.trim());

  /// Listings for [query], or throws [HttpException] ('401', '429'…).
  Future<List<Offer>> search(String query) async {
    final k = key;
    final q = query.trim();
    if (k == null || q.isEmpty) return const [];
    final hit = _cache[q.toLowerCase()];
    if (hit != null && _store.now.difference(hit.$1).inHours < 12) {
      return hit.$2;
    }
    final j = await _get(
      Uri.https('serpapi.com', '/search.json', {
        'engine': 'google_shopping',
        'q': q,
        'gl': 'us',
        'hl': 'en',
        'api_key': k,
      }),
    );
    final err = j['error'];
    if (err is String) {
      throw HttpException(
        err.toLowerCase().contains('invalid api key') ? '401' : err,
      );
    }
    final offers = parseShoppingResults(j);
    _cache[q.toLowerCase()] = (_store.now, offers);
    return offers;
  }
}

Future<Map<String, Object?>> _httpGet(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(uri);
    req.headers.set('User-Agent', 'CalmTasks');
    final res = await req.close().timeout(const Duration(seconds: 25));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 401 || res.statusCode == 429) {
      throw HttpException('${res.statusCode}');
    }
    final j = jsonDecode(body);
    return j is Map<String, Object?> ? j : <String, Object?>{};
  } finally {
    client.close();
  }
}
