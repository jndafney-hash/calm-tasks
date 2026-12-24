import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/update_info.dart';
import '../data/backup.dart';
import '../data/backup_crypto.dart';
import '../data/sqlite_task_repository.dart';
import '../data/task_store.dart';
import 'file_vault.dart';

/// Backups: make one and save it where the user picks, restore one, and
/// the automatic weekly backup into a chosen folder (when the app opens;
/// nothing runs in the background). Native side: Backups.kt.
class Backups extends ChangeNotifier {
  Backups(this._repo, this._store);

  /// Set in main(); null in tests and before start (Settings hides the
  /// section then).
  static Backups? instance;

  static const _channel = MethodChannel('calm_tasks/backup');
  static const autoPrefix = 'CalmTasks-auto-';
  // Build 273: daily (was weekly), keeping the last 7.
  static const _week = Duration(hours: 20);

  final SqliteTaskRepository _repo;
  final TaskStore _store;
  final _vault = FileVault();

  /// Something running ("Backing up…") for the Settings row.
  String? busy;

  String? get autoFolder => _store.pref('backup_folder_name');
  String? get _tree => _store.pref('backup_tree');
  DateTime? get lastAuto => _time('backup_last');
  DateTime? get lastManual => _time('backup_last_manual');
  String? get autoError {
    final e = _store.pref('backup_error');
    return e == null || e.isEmpty ? null : e;
  }

  /// Backups are locked with a password (its key is kept on the phone
  /// so the weekly backup can lock itself).
  bool get hasPassword => BackupKey.decode(_store.pref('backup_key')) != null;

  /// Sets (or, with null, removes) the backup password.
  Future<void> setPassword(String? password) async {
    if (password == null) {
      await _store.setPref('backup_key', '');
    } else {
      _busy('Securing…');
      try {
        final key = await BackupKey.fromPassword(password);
        await _store.setPref('backup_key', key.encode());
      } finally {
        _busy(null);
      }
    }
    notifyListeners();
  }

  DateTime? _time(String key) {
    final ms = int.tryParse(_store.pref(key) ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  void _busy(String? b) {
    busy = b;
    notifyListeners();
  }

  static String _stamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}-${two(t.hour)}${two(t.minute)}';
  }

  /// Writes a fresh backup file into the cache.
  Future<File> _make(String name) async {
    final tmp = await Directory.systemTemp.createTemp('backup');
    final snap = File('${tmp.path}/db');
    await _repo.snapshot(snap.path);
    final out = File('${tmp.path}/$name');
    await writeBackup(
      db: snap,
      filesRoot: await _vault.filesRoot(),
      folders: FileVault.userFolders,
      out: out,
      build: appBuild == 0 ? null : appBuild,
      counts: await _repo.counts(),
    );
    await snap.delete();
    final key = BackupKey.decode(_store.pref('backup_key'));
    if (key == null) return out;
    final locked = File('${tmp.path}/locked');
    await lockBackup(out, locked, key);
    await out.delete();
    return locked.rename(out.path);
  }

  /// "Back up now": Android's Save screen. True if saved.
  Future<bool> saveAs() async {
    _busy('Making the backup…');
    File? f;
    try {
      final now = DateTime.now();
      f = await _make('CalmTasks-${_stamp(now)}.$backupExtension');
      _busy(null);
      final ok =
          await _channel.invokeMethod<bool>('saveAs', {
            'path': f.path,
            'name': f.uri.pathSegments.last,
          }) ??
          false;
      if (ok) {
        await _store.setPref(
          'backup_last_manual',
          '${now.millisecondsSinceEpoch}',
        );
      }
      return ok;
    } finally {
      _busy(null);
      if (f != null) unawaited(f.parent.delete(recursive: true));
    }
  }

  /// Chooses the automatic backup folder and makes the first backup there.
  Future<bool> chooseAutoFolder() async {
    final r = await _channel.invokeMapMethod<String, Object?>('pickFolder');
    if (r == null) return false;
    await _store.setPref('backup_tree', r['tree']! as String);
    await _store.setPref('backup_folder_name', r['name']! as String);
    await autoBackup(force: true);
    return true;
  }

  Future<void> stopAuto() async {
    await _store.setPref('backup_tree', '');
    await _store.setPref('backup_folder_name', '');
    await _store.setPref('backup_error', '');
    notifyListeners();
  }

  /// At start: a backup into the chosen folder if the last is a day old.
  Future<void> autoBackup({bool force = false}) async {
    final tree = _tree;
    if (tree == null || tree.isEmpty || busy != null) return;
    final last = lastAuto;
    final now = DateTime.now();
    if (!force && last != null && now.difference(last) < _week) return;
    _busy('Backing up…');
    File? f;
    try {
      f = await _make('$autoPrefix${_stamp(now)}.$backupExtension');
      await _channel.invokeMethod<bool>('writeToFolder', {
        'tree': tree,
        'path': f.path,
        'name': f.uri.pathSegments.last,
        'prefix': autoPrefix,
        'keep': 7,
      });
      await _store.setPref('backup_last', '${now.millisecondsSinceEpoch}');
      await _store.setPref('backup_error', '');
    } on PlatformException catch (e) {
      await _store.setPref('backup_error', e.message ?? 'Couldn’t save.');
    } on MissingPluginException {
      // Not on Android.
    } catch (e) {
      await _store.setPref('backup_error', '$e');
    } finally {
      _busy(null);
      if (f != null) unawaited(f.parent.delete(recursive: true));
    }
  }

  /// Picks a backup file; returns it with what's inside (null manifest =
  /// password-protected: call [unlock]), or null if none was chosen.
  /// Throws [BackupException] for files that aren't backups.
  Future<(File, BackupManifest?)?> pickBackup() async {
    final picked = await FilePicker.pickFiles(dialogTitle: 'Choose a backup');
    if (picked.isEmpty) return null;
    final tmp = await Directory.systemTemp.createTemp('restore');
    final f = File('${tmp.path}/picked.$backupExtension');
    final sink = f.openWrite();
    try {
      await sink.addStream(picked.first.readAsByteStream());
    } finally {
      await sink.close();
    }
    try {
      if (await isLockedBackup(f)) return (f, null);
      return (f, await readBackupManifest(f));
    } catch (_) {
      await tmp.delete(recursive: true);
      rethrow;
    }
  }

  /// Opens a password-protected backup picked by [pickBackup]: [f] then
  /// holds the plain backup. Throws [BackupException] (wrong password…).
  Future<BackupManifest> unlock(File f, String password) async {
    _busy('Unlocking…');
    try {
      final plain = File('${f.path}.plain');
      await unlockBackup(f, plain, password);
      await plain.rename(f.path);
      return await readBackupManifest(f);
    } finally {
      _busy(null);
    }
  }

  /// Replaces everything with [f]'s contents, then restarts the app (the
  /// database is swapped in as it starts).
  Future<void> restore(File f) async {
    _busy('Restoring…');
    final root = await _vault.filesRoot();
    final staging = Directory('${root.path}/restore_tmp');
    if (await staging.exists()) await staging.delete(recursive: true);
    final dbPart = File('${SqliteTaskRepository.stagedPath(_repo.path)}.part');
    try {
      final m = await unpackBackup(f, dbOut: dbPart, filesOut: staging);
      if (!await SqliteTaskRepository.looksValid(dbPart.path)) {
        throw const BackupException('The backup file is damaged.');
      }
      // All unpacked: now swap the files.
      for (final name in FileVault.userFolders) {
        final live = Directory('${root.path}/$name');
        if (await live.exists()) await live.delete(recursive: true);
        final staged = Directory('${staging.path}/$name');
        if (await staged.exists()) await staged.rename(live.path);
      }
      await File(SqliteTaskRepository.stagedRootPath(_repo.path))
          .writeAsString(m.filesRoot);
      await dbPart.rename(SqliteTaskRepository.stagedPath(_repo.path));
    } catch (_) {
      if (await dbPart.exists()) await dbPart.delete();
      _busy(null);
      rethrow;
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
      unawaited(f.parent.delete(recursive: true).catchError((_) => f.parent));
    }
    await _channel.invokeMethod<void>('restart');
  }
}
