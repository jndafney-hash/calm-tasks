import 'dart:convert';
import 'dart:io';

import '../core/shop_stores.dart';

/// Reads a recipe page you pasted and pulls out its ingredients. Only the
/// link you gave is fetched; nothing about you is sent.
typedef RecipeFetcher =
    Future<({String name, List<String> ingredients})?> Function(Uri uri);

RecipeFetcher fetchRecipe = _fetch;

Future<({String name, List<String> ingredients})?> _fetch(Uri uri) async {
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'Mozilla/5.0 (Linux; Android 14) CalmTasks/1.0';
  try {
    final res = await (await client.getUrl(uri))
        .close()
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('${res.statusCode}');
    final bytes = <int>[];
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > 5 * 1024 * 1024) break;
    }
    return recipeFromHtml(utf8.decode(bytes, allowMalformed: true));
  } finally {
    client.close();
  }
}
