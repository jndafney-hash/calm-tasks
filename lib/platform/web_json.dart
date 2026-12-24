import 'dart:convert';
import 'dart:io';

/// One HTTP call that answers with the status and the JSON body (a map, a
/// list, or null). Never throws: no connection is status 0.
typedef WebJson = Future<(int, Object?)> Function(
  String method,
  Uri uri, {
  Map<String, String> headers,
  String? body,
  Duration timeout,
});

Future<(int, Object?)> webJson(
  String method,
  Uri uri, {
  Map<String, String> headers = const {},
  String? body,
  Duration timeout = const Duration(seconds: 20),
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.openUrl(method, uri);
    headers.forEach(req.headers.set);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.headers.set(HttpHeaders.userAgentHeader, 'CalmTasks');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(body));
    }
    final res = await req.close().timeout(timeout);
    final bytes = <int>[];
    await for (final chunk in res.timeout(timeout)) {
      bytes.addAll(chunk);
      if (bytes.length > 4 * 1024 * 1024) return (res.statusCode, null);
    }
    Object? j;
    try {
      j = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    } on FormatException {
      j = null;
    }
    return (res.statusCode, j);
  } on Exception {
    return (0, null);
  } finally {
    client.close();
  }
}
