import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart';

import '../core/device_photo.dart';

/// Device photos (build 280): look one up by name on Wikipedia / Wikimedia
/// Commons, or pick your own; then cut the device out of its background on
/// the phone (ML Kit, nothing uploaded) and save it in the app's files.
/// Only the device's name is sent, to Wikipedia.
class DevicePhotos {
  DevicePhotos._();

  /// Swappable for tests.
  static Future<Object?> Function(Uri) getJson = _getJson;
  static Future<List<int>?> Function(Uri) getBytes = _getBytes;
  static Future<List<int>?> Function(String path) cutOut = _cutOut;
  static Future<String?> Function() pickImage = _pick;
  static Future<String> Function() photoDir = _dir;

  static const _channel = MethodChannel('calm_tasks/files');
  static const _agent =
      'CalmTasks/1.0 (https://github.com/jndafney-hash/calm-tasks)';

  /// Finds a free-licensed photo for [name]. Null if none.
  static Future<DevicePhotoHit?> find(String name, {String maker = ''}) async {
    DevicePhotoHit? hit;
    for (final t in wikiTitlesFor(name, maker: maker)) {
      hit = photoFromSummary(await getJson(_summary(t)));
      if (hit != null) break;
    }
    if (hit == null) {
      final search = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': name,
        'srlimit': '4',
        'format': 'json',
      });
      for (final t in titlesFromSearch(await getJson(search))) {
        hit = photoFromSummary(await getJson(_summary(t)));
        if (hit != null) break;
      }
    }
    if (hit == null) return null;
    final info = creditFromCommons(
      await getJson(
        Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query',
          'titles': 'File:${hit.file}',
          'prop': 'imageinfo',
          'iiprop': 'url|extmetadata',
          'iiurlwidth': '900',
          'format': 'json',
        }),
      ),
    );
    if (info == null) return null;
    return hit.withCredit(
      info.credit,
      image: info.image.isEmpty ? null : info.image,
      page: info.page.isEmpty ? null : info.page,
    );
  }

  /// Build 294: several free photos to choose from: the Wikipedia
  /// article's (if any) first, then a Commons photo search.
  static Future<List<DevicePhotoHit>> findMany(
    String name, {
    String maker = '',
  }) async {
    final out = <DevicePhotoHit>[];
    try {
      final first = await find(name, maker: maker);
      if (first != null) out.add(first);
    } on Object {
      // Search below still runs.
    }
    for (final q in wikiTitlesFor(name, maker: maker).reversed.take(2)) {
      final hits = hitsFromCommonsSearch(await getJson(commonsSearchUri(q)), q);
      for (final h in hits) {
        if (!out.any((x) => x.file == h.file)) out.add(h);
      }
      if (out.length >= 8) break;
    }
    return out.take(12).toList();
  }

  /// Build 294: the picture on the clipboard (Android: Copy image), saved
  /// for [deviceId]. Null if there isn't one.
  static Future<String?> pasteAndSave(
    String deviceId, {
    bool cut = true,
  }) async {
    String? p;
    try {
      p = await _channel.invokeMethod<String>('pasteImage');
    } on MissingPluginException {
      p = null;
    }
    if (p == null) return null;
    return _store(deviceId, await File(p).readAsBytes(), cut: cut);
  }

  /// Saves edited picture bytes for [deviceId] (no new cut-out unless
  /// [cut]).
  static Future<String?> saveEdited(
    String deviceId,
    List<int> png, {
    bool cut = false,
  }) => _store(deviceId, png, cut: cut);

  static Uri _summary(String title) => Uri.https(
    'en.wikipedia.org',
    '/api/rest_v1/page/summary/${title.replaceAll(' ', '_')}',
    {'redirect': 'true'},
  );

  /// Downloads [hit] and saves it for [deviceId] (cut out if the phone can).
  /// Returns the saved path.
  static Future<String?> saveHit(String deviceId, DevicePhotoHit hit) async {
    final uri = Uri.tryParse(hit.imageUrl);
    if (uri == null || uri.host != 'upload.wikimedia.org') return null;
    final bytes = await getBytes(uri);
    if (bytes == null || bytes.isEmpty) return null;
    return _store(deviceId, bytes);
  }

  /// Lets you choose a picture and saves it for [deviceId].
  static Future<String?> pickAndSave(String deviceId) async {
    final p = await pickImage();
    if (p == null) return null;
    return _store(deviceId, await File(p).readAsBytes());
  }

  static Future<String> _store(
    String deviceId,
    List<int> bytes, {
    bool cut = true,
  }) async {
    final dir = Directory(await photoDir());
    await dir.create(recursive: true);
    final safe = deviceId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    for (final old in dir.listSync().whereType<File>()) {
      if (old.uri.pathSegments.last.startsWith('${safe}_')) {
        try {
          old.deleteSync();
        } on FileSystemException {
          // Still in use: left for later.
        }
      }
    }
    final raw = File('${dir.path}/${safe}_$stamp.img');
    await raw.writeAsBytes(bytes, flush: true);
    if (!cut) return raw.path;
    List<int>? out;
    try {
      out = await cutOut(raw.path);
    } on Object {
      out = null; // Model still downloading, or no Play services.
    }
    if (out == null || out.isEmpty) return raw.path;
    final png = File('${dir.path}/${safe}_$stamp.png');
    await png.writeAsBytes(out, flush: true);
    await raw.delete().catchError((_) => raw);
    return png.path;
  }

  static Future<Object?> _getJson(Uri uri) async {
    final b = await _getBytes(uri, limit: 2 * 1024 * 1024);
    if (b == null) return null;
    try {
      return jsonDecode(utf8.decode(b, allowMalformed: true));
    } on FormatException {
      return null;
    }
  }

  static Future<List<int>?> _getBytes(
    Uri uri, {
    int limit = 12 * 1024 * 1024,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = _agent;
    try {
      final res = await (await client.getUrl(uri))
          .close()
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final c in res.timeout(const Duration(seconds: 30))) {
        bytes.addAll(c);
        if (bytes.length > limit) return null;
      }
      return bytes;
    } on Object {
      return null;
    } finally {
      client.close();
    }
  }

  static Future<List<int>?> _cutOut(String path) async {
    if (!Platform.isAndroid) return null;
    final seg = SubjectSegmenter(
      options: SubjectSegmenterOptions(
        enableForegroundBitmap: true,
        enableForegroundConfidenceMask: false,
        enableMultipleSubjects: SubjectResultOptions(
          enableConfidenceMask: false,
          enableSubjectBitmap: false,
        ),
      ),
    );
    try {
      final r = await seg
          .processImage(InputImage.fromFilePath(path))
          .timeout(const Duration(seconds: 25));
      return r.foregroundBitmap;
    } finally {
      await seg.close();
    }
  }

  static Future<String?> _pick() async {
    final r = await FilePicker.pickFiles(
      type: FileType.image,
      dialogTitle: 'Choose a photo of it',
    );
    return r.isEmpty ? null : r.first.path;
  }

  static Future<String> _dir() async {
    String? d;
    try {
      d = await _channel.invokeMethod<String>('filesDir');
    } on MissingPluginException {
      d = null;
    }
    return '${d ?? Directory.systemTemp.path}/device_photos';
  }
}
