import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:calm_tasks/data/backup.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:calm_tasks/platform/file_vault.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A backup file with any manifest and body (to test the checks).
File fakeBackup(Directory dir, Map<String, Object?> manifest, List<int> body) {
  final m = utf8.encode(jsonEncode(manifest));
  final len = ByteData(4)..setUint32(0, m.length);
  final raw = [
    ...utf8.encode(backupMagic),
    ...len.buffer.asUint8List(),
    ...m,
    ...body,
  ];
  return File('${dir.path}/x.$backupExtension')
    ..writeAsBytesSync(gzip.encode(raw));
}

void main() {
  sqfliteFfiInit();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('sec'));
  tearDown(() => dir.deleteSync(recursive: true));

  Map<String, Object?> manifest(List<Map<String, Object?>> entries) => {
    'format': 1,
    'created': '2026-12-22T09:00:00.000',
    'build': 1,
    'filesRoot': '/old',
    'counts': <String, int>{},
    'entries': entries,
  };

  Future<void> unpack(File f) => unpackBackup(
    f,
    dbOut: File('${dir.path}/db.part'),
    filesOut: Directory('${dir.path}/out'),
  );

  test('a backup never writes outside its folder', () async {
    for (final bad in ['files/../escape', 'files//x', 'files/', '/etc/x']) {
      final f = fakeBackup(
        dir,
        manifest([
          {'p': 'db', 'size': 1},
          {'p': bad, 'size': 1},
        ]),
        [0, 0],
      );
      await expectLater(
        unpack(f),
        throwsA(isA<BackupException>()),
        reason: bad,
      );
    }
    expect(File('${dir.path}/escape').existsSync(), isFalse);
  });

  test(
    'a backup that claims to be huge, or has no database, is refused',
    () async {
      final huge = fakeBackup(
        dir,
        manifest([
          {'p': 'db', 'size': 1},
          {'p': 'files/a', 'size': maxBackupBytes},
        ]),
        [0],
      );
      await expectLater(unpack(huge), throwsA(isA<BackupException>()));
      final noDb = fakeBackup(
        dir,
        manifest([
          {'p': 'files/a', 'size': 1},
        ]),
        [0],
      );
      await expectLater(unpack(noDb), throwsA(isA<BackupException>()));
    },
  );

  test('only a real Calm Tasks database is restored', () async {
    final real = '${dir.path}/real.db';
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: real,
    );
    await repo.close();
    expect(
      await SqliteTaskRepository.looksValid(real, factory: databaseFactoryFfi),
      isTrue,
    );

    final junk = File('${dir.path}/junk.db')
      ..writeAsStringSync('not a database');
    expect(
      await SqliteTaskRepository.looksValid(
        junk.path,
        factory: databaseFactoryFfi,
      ),
      isFalse,
    );

    final other = '${dir.path}/other.db';
    final db = await databaseFactoryFfi.openDatabase(other);
    await db.execute('CREATE TABLE stuff(x)');
    await db.close();
    expect(
      await SqliteTaskRepository.looksValid(other, factory: databaseFactoryFfi),
      isFalse,
    );
  });

  test('file paths must stay in the app folder', () {
    const root = '/data/user/0/app/files';
    expect(FileVault.isInside('$root/attachments/a.pdf', root), isTrue);
    expect(FileVault.isInside('$root/../databases/tasks.db', root), isFalse);
    expect(FileVault.isInside('/data/user/0/app/filesX/a', root), isFalse);
    expect(FileVault.isInside(root, root), isFalse);
    expect(FileVault.isInside('/sdcard/photo.jpg', root), isFalse);
  });
}
