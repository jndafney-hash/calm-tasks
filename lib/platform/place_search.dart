import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/places.dart';

/// Address suggestions while typing an appointment's Where. Only the
/// typed text is sent (to photon.komoot.io), only while typing there,
/// plus [near] (rough, ~10 km) so places close to you come first.
class PlaceSearch {
  PlaceSearch({Future<String> Function(Uri)? get}) : _get = get ?? _httpGet;

  final Future<String> Function(Uri) _get;

  Future<List<PlaceHit>> find(String text, {(double, double)? near}) async {
    final q = text.trim();
    if (q.length < 4) return const [];
    try {
      final body = await _get(
        Uri.https('photon.komoot.io', '/api/', {
          'q': q,
          'limit': '6',
          'lang': 'en',
          if (near != null) ...{
            'lat': near.$1.toStringAsFixed(1),
            'lon': near.$2.toStringAsFixed(1),
            'location_bias_scale': '0.5',
            'zoom': '11',
          },
        }),
      ).timeout(const Duration(seconds: 6));
      return parsePhoton(body);
    } on Object {
      return const [];
    }
  }

  static Future<String> _httpGet(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..userAgent = 'CalmTasks (Android app)';
    try {
      final req = await client.getUrl(uri);
      final res = await req.close();
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      return body;
    } finally {
      client.close();
    }
  }
}

/// The app's place search; tests swap it.
PlaceSearch placeSearch = PlaceSearch();
