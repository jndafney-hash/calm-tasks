import 'dart:convert';
import 'dart:io';

import '../core/gaming.dart';

/// Reads a paired Calm Companion's report over the home Wi-Fi
/// (calm-companion's PROTOCOL.md). null if it can't be reached.
/// The token is never logged.
Future<Map<String, Object?>?> fetchCompanionReport(CompanionLink link) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..idleTimeout = const Duration(seconds: 4);
  try {
    final req = await client
        .get(link.host, link.port, '/v1/report')
        .timeout(const Duration(seconds: 5));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${link.token}');
    final res = await req.close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final body = await utf8
        .decodeStream(res)
        .timeout(const Duration(seconds: 20));
    final j = jsonDecode(body);
    return j is Map ? j.cast<String, Object?>() : null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
