import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 22, 10);

  test('a version 1 database upgrades and keeps its tasks', () async {
    final path = inMemoryDatabasePath;
    // Build the old schema by hand, like build 4 left it.
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE lists(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, color INTEGER NOT NULL, parent_id INTEGER, sort_order INTEGER NOT NULL DEFAULT 0)',
          );
          await db.execute(
            "CREATE TABLE tasks(id INTEGER PRIMARY KEY AUTOINCREMENT, list_id INTEGER, parent_id INTEGER, title TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', due_date TEXT, due_minutes INTEGER, priority INTEGER NOT NULL DEFAULT 0, completed_at INTEGER, created_at INTEGER NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0)",
          );
          await db.insert('lists', {'name': 'Work', 'color': 1});
          await db.insert('tasks', {
            'title': 'Old task',
            'list_id': 1,
            'created_at': 0,
          });
        },
      ),
    );
    final repo = await SqliteTaskRepository.open(
      factory: _Reuse(databaseFactoryFfi, old),
      path: path,
    );
    expect(repo.isNew, isFalse);
    expect((await repo.loadTasks()).single.title, 'Old task');
    expect((await repo.loadLists()).single.kind, ListKind.list);
    final n = await repo.insertNote(
      ProjectNote(id: 0, listId: 1, title: 'a', body: 'b', updatedAt: now),
    );
    expect((await repo.loadNotes()).single.id, n.id);
    await repo.insertAttachment(
      Attachment(
        id: 0,
        listId: 1,
        name: 'log.txt',
        path: '/x/log.txt',
        size: 3,
        addedAt: now,
      ),
    );
    expect((await repo.loadAttachments()).single.name, 'log.txt');
  });

  test('projects: sections, notes, files, and deleting it all', () async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    final removed = <String>[];
    store.onFilesRemoved = removed.addAll;
    await store.load();
    final folder = await store.addList('VibeCoding', kind: ListKind.folder);
    final project = await store.addList(
      'TrailerSaver',
      parentId: folder.id,
      kind: ListKind.project,
    );
    final tests = await store.addList(
      'Tests to run',
      parentId: project.id,
      kind: ListKind.section,
    );
    expect(tests.color, project.color);
    await store.addTask(title: 'Check the widget', listId: tests.id);
    final t2 = await store.addTask(title: 'Loose task', listId: project.id);
    await store.toggleDone(t2.id);

    final ix = store.index;
    expect(ix.listTree().map((e) => e.$1.name), ['VibeCoding', 'TrailerSaver']);
    expect(ix.listTree(sections: true).length, 3);
    expect(ix.sectionsOf(project.id).single.name, 'Tests to run');
    expect(ix.projectOf(tests.id)?.id, project.id);
    expect(ix.projectOf(folder.id), isNull);
    expect(ix.listProgress(project.id), (1, 2));
    expect(ix.openCount(folder.id), 1);

    final a = await store.addNote(project.id, title: 'Architecture');
    final b = await store.addNote(project.id, title: 'Ideas');
    await store.updateNote(a.copyWith(pinned: true));
    expect(store.notesFor(project.id).map((n) => n.title), [
      'Architecture',
      'Ideas',
    ]);
    await store.deleteNote(b.id);
    expect(store.notesFor(project.id), hasLength(1));

    await store.addAttachment(
      listId: project.id,
      name: 'shot.png',
      path: '/files/1/shot.png',
      size: 2048,
    );
    expect(store.filesFor(project.id).single.isImage, isTrue);

    await store.deleteList(folder.id);
    expect(store.index.lists, isEmpty);
    expect(store.index.tasks, isEmpty);
    expect(store.notesFor(project.id), isEmpty);
    // In the Trash can: files kept until it's deleted for good.
    expect(removed, isEmpty);
    expect(store.attachmentFiles, contains('/files/1/shot.png'));
    await store.purgeTrash([store.trash.first.key]);
    expect(store.trash.first.kind, 'note');
    expect(removed, ['/files/1/shot.png']);
  });

  test('reminder times', () {
    TaskItem t({int? m, int? r}) => TaskItem(
      id: 1,
      title: 'x',
      createdAt: now,
      due: DateTime(2026, 12, 24),
      dueMinutes: m,
      reminder: r,
    );
    expect(t(m: 14 * 60).reminderAt, isNull);
    expect(t(m: 14 * 60, r: 0).reminderAt, DateTime(2026, 12, 24, 14));
    expect(t(m: 14 * 60, r: 30).reminderAt, DateTime(2026, 12, 24, 13, 30));
    expect(t(r: 0).reminderAt, DateTime(2026, 12, 24, 9));
    expect(t(r: 1440).reminderAt, DateTime(2026, 12, 23, 9));
    expect(reminderLabel(10), '10 min before');
    expect(reminderLabel(120), '2 hours before');
    expect(formatBytes(2048), '2.0 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
  });
}

/// Hands the already-open in-memory database to the repository, so the
/// upgrade runs on the same data.
class _Reuse implements DatabaseFactory {
  _Reuse(this._inner, this._old);
  final DatabaseFactory _inner;
  final Database _old;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    final o = options!;
    final from = await _old.getVersion();
    if (from < o.version!) {
      await o.onUpgrade!(_old, from, o.version!);
      await _old.setVersion(o.version!);
    }
    return _old;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<String> getDatabasesPath() => _inner.getDatabasesPath();
}
