import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A file copied into the app's storage.
class StoredFile {
  const StoredFile(this.name, this.path, this.size);
  final String name;
  final String path;
  final int size;
}

/// Picks files, keeps the app's own copies (so they still open if the
/// original moves), opens them in the phone's viewer and deletes them.
/// Native side: MainActivity, channel `calm_tasks/files`.
class FileVault {
  static const _channel = MethodChannel('calm_tasks/files');

  Future<Directory> _root() async {
    String? dir;
    try {
      dir = await _channel.invokeMethod<String>('filesDir');
    } on MissingPluginException {
      dir = null;
    }
    final root = Directory('${dir ?? Directory.systemTemp.path}/attachments');
    await root.create(recursive: true);
    return root;
  }

  /// Lets the user choose files and copies them under [listId]. Empty if
  /// they cancelled.
  Future<List<StoredFile>> pickAndStore(int listId) async {
    final picked = await FilePicker.pickFiles(dialogTitle: 'Attach files');
    if (picked.isEmpty) return const [];
    final dir = Directory('${(await _root()).path}/$listId');
    await dir.create(recursive: true);
    final out = <StoredFile>[];
    for (final f in picked) {
      final safe = f.name.replaceAll(RegExp(r'[^\w.\- ]'), '_');
      final target = File(
        '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_$safe',
      );
      final sink = target.openWrite();
      try {
        await sink.addStream(f.readAsByteStream());
      } finally {
        await sink.close();
      }
      out.add(StoredFile(f.name, target.path, await target.length()));
    }
    return out;
  }

  Future<Directory> _photos() async {
    final d = Directory('${(await _root()).parent.path}/note_photos');
    await d.create(recursive: true);
    return d;
  }

  /// Lets the user choose photos for a note and keeps copies. Their
  /// paths, empty if they cancelled.
  Future<List<String>> pickNotePhotos() async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Add photos',
      type: FileType.image,
    );
    if (picked.isEmpty) return const [];
    final dir = await _photos();
    final out = <String>[];
    for (final f in picked) {
      final safe = f.name.replaceAll(RegExp(r'[^\w.\- ]'), '_');
      final target = File(
        '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_$safe',
      );
      final sink = target.openWrite();
      try {
        await sink.addStream(f.readAsByteStream());
      } finally {
        await sink.close();
      }
      out.add(target.path);
    }
    return out;
  }

  /// Deletes note photos no note uses any more (deleted notes keep theirs
  /// until now, so Undo works).
  Future<void> tidyNotePhotos(Set<String> keep) async {
    try {
      final dir = await _photos();
      await for (final e in dir.list()) {
        if (e is File && !keep.contains(e.path)) await e.delete();
      }
    } catch (e) {
      debugPrint('tidy photos failed: $e');
    }
  }

  /// Opens the file with whatever app the phone uses for it. False if none.
  Future<bool> open(String path) async {
    try {
      return await _channel.invokeMethod<bool>('open', {'path': path}) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('open failed: $e');
      return false;
    }
  }

  Future<void> deleteAll(List<String> paths) async {
    for (final p in paths) {
      try {
        final f = File(p);
        if (await f.exists()) await f.delete();
      } catch (e) {
        debugPrint('could not delete $p: $e');
      }
    }
  }
}
