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

  /// The app's files folder (attachments and note files live below it).
  Future<Directory> filesRoot() async => (await _root()).parent;

  /// Every folder of user files below [filesRoot] (for backups).
  static const userFolders = [
    'attachments',
    'logos',
    'plant_photos',
    'clay_photos',
    'package_photos',
    'testrun_files',
    ...noteFolders,
  ];

  /// Lets the user choose a photo of a plant; its new path or null.
  Future<String?> pickPlantPhoto() async {
    final l = await _pickInto(
      'plant_photos',
      title: 'Choose a photo',
      type: FileType.image,
    );
    return l.isEmpty ? null : l.first.path;
  }

  /// A photo of a clay piece (a step, or an inspo picture), kept in the
  /// app's own folder; its path or null (build 355).
  Future<String?> pickClayPhoto() async {
    final l = await _pickInto(
      'clay_photos',
      title: 'Choose a photo',
      type: FileType.image,
    );
    return l.isEmpty ? null : l.first.path;
  }

  /// Keeps a copy of [path] (e.g. a camera shot) with the clay photos.
  Future<String> keepClayPhoto(String path) async => storeBytes(
    'clay_photos',
    'photo.${path.split('.').last}',
    await File(path).readAsBytes(),
  );

  /// Screenshots or files for a Test Run idea; their new paths.
  Future<List<String>> pickTestRunFiles({bool photos = false}) async => [
    for (final f in await _pickInto(
      'testrun_files',
      title: photos ? 'Add screenshots' : 'Attach files',
      type: photos ? FileType.image : FileType.any,
    ))
      f.path,
  ];

  /// Photos, videos or files for a goal's check-ins and inspiration.
  Future<List<String>> pickGoalFiles({FileType type = FileType.any}) async => [
    for (final f in await _pickInto(
      'goal_files',
      title: type == FileType.image ? 'Add pictures' : 'Add files',
      type: type,
    ))
      f.path,
  ];

  /// Pictures of a package's item; their new paths.
  Future<List<String>> pickPackagePhotos() async => [
    for (final f in await _pickInto(
      'package_photos',
      title: 'Add pictures',
      type: FileType.image,
    ))
      f.path,
  ];

  /// A person from the phone's contacts (just the name), or null.
  Future<String?> pickContact() async {
    try {
      final n = await _channel.invokeMethod<String>('pickContact');
      return n == null || n.trim().isEmpty ? null : n.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Lets the user choose one picture for a project's logo; its new path,
  /// or null if they canceled.
  Future<String?> pickLogo() async {
    final l = await _pickInto(
      'logos',
      title: 'Choose a logo',
      type: FileType.image,
    );
    return l.isEmpty ? null : l.first.path;
  }

  /// The picture on the phone's clipboard, as a temp file; null if
  /// there's none (or no clipboard here).
  Future<String?> pastedImage() async {
    String? p;
    try {
      p = await _channel.invokeMethod<String>('pasteImage');
    } on MissingPluginException {
      p = null;
    } on PlatformException {
      p = null;
    }
    lastPasteEmpty = p == null;
    return p;
  }

  /// The last [pastedImage] found nothing on the clipboard.
  bool lastPasteEmpty = false;

  /// Keeps [bytes] in the app's [folder] as `<micros>_<name>`; its path.
  Future<String> storeBytes(String folder, String name, List<int> bytes) async {
    final dir = await noteDir(folder);
    final safe = name.replaceAll(RegExp(r'[^\w.\- ]'), '_');
    final f = File(
      '${dir.path}/${DateTime.now().microsecondsSinceEpoch}_$safe',
    );
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }

  /// A pasted picture, kept with a Test Run idea's files; null if the
  /// clipboard has none.
  Future<String?> pasteTestRunFile() async {
    final p = await pastedImage();
    if (p == null) return null;
    final f = File(p);
    final path = await storeBytes(
      'testrun_files',
      'pasted.${p.split('.').last}',
      await f.readAsBytes(),
    );
    await f.delete().catchError((_) => f);
    return path;
  }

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
  /// they canceled.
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

  /// The folders notes keep their files in.
  static const noteFolders = [
    'note_photos',
    'note_ink',
    'note_audio',
    'note_pdfs',
  ];

  Future<Directory> noteDir(String folder) async {
    final d = Directory('${(await _root()).parent.path}/$folder');
    await d.create(recursive: true);
    return d;
  }

  /// A new, unused path in [folder] ending in [ext] (e.g. '.m4a').
  Future<String> newNoteFile(String folder, String ext) async =>
      '${(await noteDir(folder)).path}/${DateTime.now().microsecondsSinceEpoch}$ext';

  Future<List<StoredFile>> _pickInto(
    String folder, {
    required String title,
    FileType type = FileType.any,
    List<String>? extensions,
    bool multiple = true,
  }) async {
    final picked = await FilePicker.pickFiles(
      dialogTitle: title,
      type: type,
      allowedExtensions: extensions,
    );
    if (picked.isEmpty) return const [];
    final dir = await noteDir(folder);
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

  /// Lets the user choose photos for a note and keeps copies. Their
  /// paths, empty if they canceled.
  Future<List<String>> pickNotePhotos() async => [
    for (final f in await _pickInto(
      'note_photos',
      title: 'Add photos',
      type: FileType.image,
    ))
      f.path,
  ];

  /// Files (or photos) for one task, kept under `attachments/task_<id>`.
  Future<List<StoredFile>> pickForTask(int taskId, {bool photos = false}) =>
      _pickInto(
        'attachments/task_$taskId',
        title: photos ? 'Add photos' : 'Attach files',
        type: photos ? FileType.image : FileType.any,
      );

  /// Deletes files in attachments/ that nothing uses any more (a deleted
  /// task keeps its files until now, so Undo works).
  Future<void> tidyAttachments(Set<String> keep) async {
    try {
      final dir = await _root();
      await for (final e in dir.list(recursive: true)) {
        if (e is File && !keep.contains(e.path)) await e.delete();
      }
    } catch (e) {
      debugPrint('tidy attachments failed: $e');
    }
  }

  /// Lets the user choose a PDF and keeps a copy; null if canceled.
  Future<StoredFile?> pickNotePdf() async {
    final files = await _pickInto(
      'note_pdfs',
      title: 'Add a PDF',
      type: FileType.custom,
      extensions: const ['pdf'],
      multiple: false,
    );
    return files.isEmpty ? null : files.first;
  }

  /// Deletes note files no note uses any more (deleted notes keep theirs
  /// until now, so Undo works). A file is kept if a kept path starts it
  /// (a PDF's handwriting sits next to it).
  Future<void> tidyNoteFiles(Set<String> keep) async {
    for (final folder in noteFolders) {
      try {
        final dir = await noteDir(folder);
        await for (final e in dir.list()) {
          if (e is File && !keepsNoteFile(e.path, keep)) await e.delete();
        }
      } catch (e) {
        debugPrint('tidy $folder failed: $e');
      }
    }
  }

  /// Whether [path] stays: in [keep], or a PDF page's handwriting next to
  /// a kept PDF.
  static bool keepsNoteFile(String path, Set<String> keep) {
    if (keep.contains(path)) return true;
    // A PDF's page handwriting: "<pdf>.p3.ink.json".
    final m = RegExp(r'^(.+)\.p\d+\.ink\.json$').firstMatch(path);
    return m != null && keep.contains(m.group(1));
  }

  /// Whether [path] is inside folder [root] (no `..` tricks).
  static bool isInside(String path, String root) {
    final parts = path.split('/');
    if (parts.contains('..') || parts.contains('.')) return false;
    final r = root.endsWith('/') ? root : '$root/';
    return path.startsWith(r) && path.length > r.length;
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
    final root = (await filesRoot()).absolute.path;
    for (final p in paths) {
      try {
        // Paths come from the database (maybe a restored backup): only
        // ever touch the app's own files.
        if (!isInside(p, root)) continue;
        final f = File(p);
        if (await f.exists()) await f.delete();
      } catch (e) {
        debugPrint('could not delete $p: $e');
      }
    }
  }
}
