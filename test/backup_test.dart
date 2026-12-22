import 'dart:io';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/backup.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  sqfliteFfiInit();
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('bk'));
  tearDown(() => tmp.delete(recursive: true));

  test('round trip: db and files come back byte for byte', () async {
    final root = Directory('${tmp.path}/files')..createSync();
    final db = File('${tmp.path}/app.db')
      ..writeAsBytesSync(List.generate(70000, (i) => i % 251));
    File('${root.path}/note_ink/1.ink.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"strokes":[]}');
    File('${root.path}/attachments/3/big.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.generate(300000, (i) => (i * 7) % 256));
    File('${root.path}/flutter_assets/skip.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('not backed up');
    final out = File('${tmp.path}/b.calmtasks');
    final m = await writeBackup(
      db: db,
      filesRoot: root,
      folders: ['attachments', 'note_ink', 'note_audio'],
      out: out,
      build: 30,
      counts: {'tasks': 5},
    );
    expect(m.entries.map((e) => e.path), [
      'db',
      'files/attachments/3/big.pdf',
      'files/note_ink/1.ink.json',
    ]);

    final head = await readBackupManifest(out);
    expect(
      (head.build, head.counts['tasks'], head.filesRoot),
      (30, 5, root.path),
    );

    final dbOut = File('${tmp.path}/restored.db');
    final filesOut = Directory('${tmp.path}/restored');
    await unpackBackup(out, dbOut: dbOut, filesOut: filesOut);
    expect(dbOut.readAsBytesSync(), db.readAsBytesSync());
    expect(
      File('${filesOut.path}/attachments/3/big.pdf').readAsBytesSync(),
      File('${root.path}/attachments/3/big.pdf').readAsBytesSync(),
    );
    expect(
      File('${filesOut.path}/note_ink/1.ink.json').readAsStringSync(),
      '{"strokes":[]}',
    );
    expect(
      File('${filesOut.path}/flutter_assets/skip.txt').existsSync(),
      isFalse,
    );
  });

  test('other files are refused with a friendly message', () async {
    final junk = File('${tmp.path}/x.calmtasks')..writeAsStringSync('hello');
    await expectLater(
      readBackupManifest(junk),
      throwsA(isA<BackupException>()),
    );
    final gz = File('${tmp.path}/y.calmtasks')
      ..writeAsBytesSync(gzip.encode('hello world, long enough'.codeUnits));
    await expectLater(readBackupManifest(gz), throwsA(isA<BackupException>()));
  });

  test('a cut-short backup fails without writing outside', () async {
    final root = Directory('${tmp.path}/files')..createSync();
    final db = File('${tmp.path}/app.db')
      ..writeAsBytesSync(List.filled(50000, 1));
    final out = File('${tmp.path}/b.calmtasks');
    await writeBackup(db: db, filesRoot: root, folders: const [], out: out);
    // Re-gzip only part of the content.
    final raw = gzip.decode(out.readAsBytesSync());
    final cut = File('${tmp.path}/cut.calmtasks')
      ..writeAsBytesSync(gzip.encode(raw.sublist(0, raw.length - 100)));
    await expectLater(
      unpackBackup(
        cut,
        dbOut: File('${tmp.path}/r.db'),
        filesOut: Directory('${tmp.path}/r'),
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('snapshot, stage, swap in on next open, paths rewritten', () async {
    final dbPath = '${tmp.path}/calm.db';
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    final list = await repo.insertList(
      const TaskList(id: 0, name: 'Trip', color: 1),
    );
    await repo.insertTasks([
      TaskItem(
        id: 0,
        title: 'Pack',
        listId: list.id,
        createdAt: DateTime(2026),
        repeat: const Repeat.daily(),
      ),
    ]);
    await repo.insertAttachment(
      Attachment(
        id: 0,
        listId: list.id,
        name: 'a.pdf',
        path: '/old/files/attachments/1/a.pdf',
        size: 3,
        addedAt: DateTime(2026),
      ),
    );
    expect((await repo.counts())['tasks'], 1);
    // Snapshot while open, stage it as a restore.
    await repo.snapshot(SqliteTaskRepository.stagedPath(dbPath));
    File(SqliteTaskRepository.stagedRootPath(dbPath))
        .writeAsStringSync('/old/files');
    await repo.insertTasks([
      TaskItem(id: 0, title: 'After backup', createdAt: DateTime(2026)),
    ]);
    await repo.close();

    final back = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    expect(back.restoredFrom, '/old/files');
    expect((await back.loadTasks()).map((t) => t.title), ['Pack']);
    expect((await back.loadTasks()).single.repeat, const Repeat.daily());
    await back.rewritePaths('/old/files', '/new/files');
    expect(
      (await back.loadAttachments()).single.path,
      '/new/files/attachments/1/a.pdf',
    );
    expect(File(SqliteTaskRepository.stagedPath(dbPath)).existsSync(), isFalse);
    await back.close();
  });
}
