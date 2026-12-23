import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/build_progress.dart';

/// Reads the app's public CI runs list (no login, nothing personal sent).
Future<List<RunInfo>?> fetchBuildRuns() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(
      Uri.parse(
        'https://api.github.com/repos/jndafney-hash/calm-tasks/actions/runs?per_page=12',
      ),
    );
    req.headers
      ..set('Accept', 'application/vnd.github+json')
      ..set('User-Agent', 'CalmTasks');
    final res = await req.close().timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return null;
    final body = await res.transform(const SystemEncoding().decoder).join();
    return parseRuns(body);
  } catch (e) {
    debugPrint('build runs: $e');
    return null;
  } finally {
    client.close();
  }
}
