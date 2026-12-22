import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/update_info.dart';

import 'package:crypto/crypto.dart';

enum UpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  installing,
  failed,
}

/// Checks the `latest` release for a newer build, downloads the APK and
/// hands it to Android's installer (MainActivity: channel `calm_tasks/update`).
class AppUpdater extends ChangeNotifier {
  AppUpdater({this.currentBuild = appBuild});

  static const _channel = MethodChannel('calm_tasks/update');
  static const _checkEvery = Duration(hours: 4);

  final int currentBuild;

  UpdateStatus status = UpdateStatus.idle;
  UpdateInfo? latest;

  /// 0..1 while downloading, null if the size is unknown.
  double? progress;
  String? error;
  DateTime? _lastCheck;

  /// Updates only work in the Android app.
  bool get supported => !kIsWeb && Platform.isAndroid;
  bool get hasUpdate => latest?.isNewerThan(currentBuild) ?? false;

  void _set(UpdateStatus s) {
    status = s;
    notifyListeners();
  }

  /// [force] = the user asked; otherwise at most every few hours, quietly.
  Future<void> check({bool force = false}) async {
    if (!supported) return;
    if (status == UpdateStatus.checking ||
        status == UpdateStatus.downloading ||
        status == UpdateStatus.installing) {
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastCheck != null &&
        now.difference(_lastCheck!) < _checkEvery) {
      return;
    }
    _lastCheck = now;
    error = null;
    _set(UpdateStatus.checking);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = Uri.parse(
        '$releaseBase/version.json?t=${now.millisecondsSinceEpoch}',
      );
      final res = await (await client.getUrl(uri))
          .close()
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final body = await res.transform(const SystemEncoding().decoder).join();
      final info = UpdateInfo.parse(body);
      if (info == null) throw const FormatException('Unexpected version file');
      latest = info;
      _set(hasUpdate ? UpdateStatus.available : UpdateStatus.upToDate);
    } catch (e) {
      error = force ? 'Couldn’t check for updates. Are you online?' : null;
      _set(force ? UpdateStatus.failed : UpdateStatus.idle);
      debugPrint('update check failed: $e');
    } finally {
      client.close();
    }
  }

  /// Downloads the new APK, then opens the installer.
  Future<void> downloadAndInstall() async {
    final info = latest;
    if (info == null || !supported) return;
    error = null;
    progress = 0;
    _set(UpdateStatus.downloading);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    File? part;
    try {
      final dir = await _channel.invokeMethod<String>('updateDir');
      if (dir == null) throw StateError('no update folder');
      part = File('$dir/CalmTasks.apk.part');
      final apk = File('$dir/CalmTasks.apk');
      final res = await (await client.getUrl(Uri.parse(info.apkUrl))).close();
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength;
      var got = 0;
      final sink = part.openWrite();
      var lastShown = 0.0;
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) {
            final p = got / total;
            if (p - lastShown >= 0.01) {
              lastShown = p;
              progress = p;
              notifyListeners();
            }
          }
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && got != total) throw StateError('download incomplete');
      // Exactly the file CI built, or nothing.
      final digest = await sha256.bind(part.openRead()).first;
      if (digest.toString() != info.sha256) {
        throw StateError('checksum mismatch');
      }
      if (await apk.exists()) await apk.delete();
      await part.rename(apk.path);
      progress = 1;
      _set(UpdateStatus.installing);
      await _channel.invokeMethod<void>('installApk', {'path': apk.path});
      // The installer takes over; if the user backs out, offer it again.
      _set(UpdateStatus.available);
    } catch (e) {
      debugPrint('update failed: $e');
      try {
        if (part != null && await part.exists()) await part.delete();
      } catch (_) {}
      error = 'The update didn’t download. Try again in a moment.';
      _set(UpdateStatus.failed);
    } finally {
      client.close();
    }
  }
}
