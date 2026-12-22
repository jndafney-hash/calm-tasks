import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/nutrition.dart';

typedef GetText = Future<String> Function(Uri uri);

/// Food search and barcode lookup: Open Food Facts (free, no account)
/// and USDA FoodData Central (the user's free key, else the shared
/// DEMO_KEY, which allows a few searches an hour).
class FoodLookup {
  FoodLookup({GetText? get}) : _get = get ?? _httpGet;

  final GetText _get;

  /// Both at once; plain foods (USDA) first when the words look plain,
  /// then packaged products. Throws only if both fail.
  Future<List<Food>> search(String q, {String? usdaKey}) async {
    final t = q.trim();
    if (t.length < 2) return [];
    Object? lastError;
    Future<List<Food>> safe(Future<List<Food>> f) => f.catchError((Object e) {
      lastError = e;
      return <Food>[];
    });
    final results = await Future.wait([
      safe(_get(usdaSearchUri(t, usdaKey ?? 'DEMO_KEY')).then(parseUsdaSearch)),
      safe(_get(offSearchUri(t)).then(parseOffSearch)),
    ]);
    if (results.every((r) => r.isEmpty) && lastError != null) {
      throw lastError!;
    }
    // Interleave so both sources show near the top; drop repeats.
    final out = <Food>[];
    final seen = <String>{};
    for (var i = 0; i < 40; i++) {
      for (final r in results) {
        if (i < r.length) {
          final f = r[i];
          final k = '${f.name.toLowerCase()}|${f.brand.toLowerCase()}';
          if (seen.add(k)) out.add(f);
        }
      }
    }
    return out;
  }

  /// A barcode from Open Food Facts. Null if it isn't known.
  Future<Food?> barcode(String code) async {
    final c = code.trim();
    if (!RegExp(r'^\d{6,14}$').hasMatch(c)) return null;
    try {
      return parseOffProduct(await _get(offBarcodeUri(c)));
    } on HttpException catch (e) {
      if (e.message == '404') return null;
      rethrow;
    }
  }
}

Future<String> _httpGet(Uri uri) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    // Open Food Facts asks apps to name themselves.
    ..userAgent = 'CalmTasks/1.0 (Android)';
  try {
    final res = await (await client.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('${res.statusCode}');
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > 4 * 1024 * 1024) throw const HttpException('too big');
    }
    return utf8.decode(bytes, allowMalformed: true);
  } finally {
    client.close();
  }
}
