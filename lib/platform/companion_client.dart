import 'dart:convert';
import 'dart:io';

import '../core/gaming.dart';

/// Reads a paired Calm Companion's report over the home Wi-Fi
/// (calm-companion's PROTOCOL.md). null if it can't be reached.
/// The token is never logged.
Future<Map<String, Object?>?> fetchCompanionReport(CompanionLink link) =>
    fetchCompanion(link, '/v1/report');

/// Build 330 (cc 15): every app on the device, for "+ App". Empty if it
/// can't be reached or is an older cc.
Future<List<Map<String, Object?>>> fetchCompanionApps(
  CompanionLink link,
) async {
  final j = await fetchCompanion(link, '/v1/apps');
  return [
    for (final a in (j?['apps'] as List?) ?? const [])
      if (a is Map && a['name'] is String) a.cast<String, Object?>(),
  ];
}

/// One authorized GET on the paired device.
Future<Map<String, Object?>?> fetchCompanion(
  CompanionLink link,
  String path,
) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..idleTimeout = const Duration(seconds: 4);
  try {
    final req = await client
        .get(link.host, link.port, path)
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

/// Build 279: the PC's saved address didn't answer, so look for it on
/// this phone's own networks (its hotspot or the Wi-Fi it's on). A host
/// counts only if it answers as Calm Companion AND accepts this link's
/// token, so another device can't stand in. Returns the moved link and
/// its report, or null.
Future<(CompanionLink, Map<String, Object?>)?> findCompanion(
  CompanionLink link,
) async {
  List<String> own;
  try {
    own = [
      for (final i in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      ))
        for (final a in i.addresses)
          if (!a.isLoopback) a.address,
    ];
  } catch (_) {
    return null;
  }
  final hosts = companionScanHosts(own, skip: link.host);
  final open = <String>[];
  // 32 at a time, a short knock on the companion's port only.
  for (var i = 0; i < hosts.length; i += 32) {
    final batch = hosts.skip(i).take(32);
    final hits = await Future.wait([
      for (final h in batch) _knock(h, link.port),
    ]);
    open.addAll(hits.whereType<String>());
  }
  for (final h in open) {
    final moved = CompanionLink(h, link.port, link.token);
    final r = await fetchCompanionReport(moved);
    if (r != null) return (moved, r);
  }
  return null;
}

Future<String?> _knock(String host, int port) async {
  try {
    final s = await Socket.connect(
      host,
      port,
      timeout: const Duration(milliseconds: 450),
    );
    s.destroy();
    return host;
  } catch (_) {
    return null;
  }
}

/// Build 369 (cc 16): one authorized POST, for the 3D printing helper on
/// a PC. null if it can't be reached; the body never goes anywhere but
/// that device.
Future<(int, Map<String, Object?>?)?> postCompanion(
  CompanionLink link,
  String path,
  List<int> body, {
  String contentType = 'application/octet-stream',
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..idleTimeout = const Duration(seconds: 10);
  try {
    final req = await client
        .postUrl(
          Uri(scheme: 'http', host: link.host, port: link.port).replace(
            path: path.split('?').first,
            query: path.contains('?') ? path.split('?').last : null,
          ),
        )
        .timeout(const Duration(seconds: 5));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${link.token}');
    req.headers.set(HttpHeaders.contentTypeHeader, contentType);
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close().timeout(const Duration(seconds: 90));
    final text = await utf8
        .decodeStream(res)
        .timeout(const Duration(seconds: 20));
    Object? j;
    try {
      j = text.isEmpty ? null : jsonDecode(text);
    } catch (_) {
      j = null;
    }
    return (res.statusCode, j is Map ? j.cast<String, Object?>() : null);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
