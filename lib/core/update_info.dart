/// What `version.json` on the `latest` release says. Pure Dart.
library;

import 'dart:convert';

/// Build number baked in by CI (`--dart-define=APP_BUILD=<run number>`);
/// 0 for local builds.
const appBuild = int.fromEnvironment('APP_BUILD');

/// Where CI publishes builds (the repo is public, so no login is needed).
const releaseBase =
    'https://github.com/jndafney-hash/calm-tasks/releases/download/latest';

class UpdateInfo {
  const UpdateInfo({
    required this.build,
    required this.apkUrl,
    required this.sha256,
    this.commit,
  });

  final int build;
  final String apkUrl;

  /// The APK's SHA-256 (hex): the download must match it exactly.
  final String sha256;
  final String? commit;

  /// Null if the JSON isn't what CI writes.
  static UpdateInfo? parse(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final build = j['build'];
      final apk = j['apk'];
      final sha = j['sha256'];
      // Only APKs from this app's own releases, with a checksum.
      if (build is! int ||
          apk is! String ||
          !apk.startsWith('$releaseBase/') ||
          apk.contains('..') ||
          sha is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
        return null;
      }
      final commit = j['commit'];
      return UpdateInfo(
        build: build,
        apkUrl: apk,
        sha256: sha,
        commit: commit is String ? commit : null,
      );
    } on FormatException {
      return null;
    }
  }

  /// Newer than [current]. A local build (0) never offers updates on its own.
  bool isNewerThan(int current) => current > 0 && build > current;
}
