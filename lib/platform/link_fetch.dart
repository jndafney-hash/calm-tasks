import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/link_import.dart';

/// Fetches the pages of pasted links (only the link is sent: no keys, no
/// personal data) and reads their products.
class LinkFetch {
  LinkFetch._();

  /// Tests replace this: url → page HTML.
  static Future<String> Function(Uri url) get = _get;

  /// Products from every link in [text], and the links that couldn't be read.
  static Future<(List<LinkProduct>, List<Uri>)> read(String text) async {
    final links = extractLinks(text);
    final found = <LinkProduct>[];
    final failed = <Uri>[];
    // A few at a time: quick, without hammering anyone.
    for (var i = 0; i < links.length; i += 3) {
      final batch = links.skip(i).take(3).toList();
      final pages = await Future.wait([
        for (final u in batch)
          get(u).then<String?>((s) => s).catchError((Object _) => null),
      ]);
      for (final (j, html) in pages.indexed) {
        final got = html == null
            ? const <LinkProduct>[]
            : parseProductPage(html, batch[j]);
        if (got.isEmpty) {
          failed.add(batch[j]);
        } else {
          found.addAll(got);
        }
      }
    }
    return (found, failed);
  }

  static Future<String> _get(Uri url) async {
    if (url.scheme != 'https' && url.scheme != 'http') {
      throw const HttpException('not a web link');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent =
          'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';
    try {
      final req = await client.getUrl(url);
      req.headers
        ..set(HttpHeaders.acceptHeader, 'text/html,application/xhtml+xml')
        ..set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode >= 400) throw HttpException('${res.statusCode}');
      // Pages can be big; the parts we read are near the top. Cap at 3 MB.
      final bytes = <int>[];
      await for (final chunk in res.timeout(const Duration(seconds: 20))) {
        bytes.addAll(chunk);
        if (bytes.length > 3 * 1024 * 1024) break;
      }
      return utf8.decode(bytes, allowMalformed: true);
    } finally {
      client.close(force: true);
    }
  }
}
