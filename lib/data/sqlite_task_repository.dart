import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/models.dart';
import 'task_repository.dart';

/// The database file. The Android widget opens the same file
/// (WidgetDb.kt): keep the name and the columns in step.
const databaseName = 'calm_tasks.db';

const _schemaVersion = 1;

class SqliteTaskRepository implements TaskRepository {
  SqliteTaskRepository._(this._db, {required this.isNew});

  final Database _db;

  /// True when the database file was created by this open (first run).
  final bool isNew;

  static Future<SqliteTaskRepository> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), databaseName);
    var created = false;
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onCreate: (db, version) async {
          created = true;
          await db.execute('''
CREATE TABLE lists(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  parent_id INTEGER,
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
          await db.execute('''
CREATE TABLE tasks(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  list_id INTEGER,
  parent_id INTEGER,
  title TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  due_date TEXT,
  due_minutes INTEGER,
  priority INTEGER NOT NULL DEFAULT 0,
  completed_at INTEGER,
  created_at INTEGER NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
          await db.execute('CREATE INDEX tasks_parent ON tasks(parent_id)');
          await db.execute('CREATE INDEX tasks_due ON tasks(due_date)');
        },
      ),
    );
    return SqliteTaskRepository._(db, isNew: created);
  }

  Future<void> close() => _db.close();

  @override
  Future<List<TaskList>> loadLists() async =>
      (await _db.query('lists')).map(TaskList.fromRow).toList();

  @override
  Future<List<TaskItem>> loadTasks() async =>
      (await _db.query('tasks')).map(TaskItem.fromRow).toList();

  @override
  Future<TaskList> insertList(TaskList list) async {
    final id = await _db.insert('lists', list.toRow());
    return list.copyWith(id: id);
  }

  @override
  Future<void> updateList(TaskList list) =>
      _db.update('lists', list.toRow(), where: 'id = ?', whereArgs: [list.id]);

  @override
  Future<void> deleteLists(Iterable<int> ids) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete('lists', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<List<TaskItem>> insertTasks(Iterable<TaskItem> tasks) async {
    final items = tasks.toList();
    final out = <TaskItem>[];
    await _db.transaction((txn) async {
      for (final t in items) {
        final id = await txn.insert('tasks', t.toRow());
        out.add(t.copyWith(id: id));
      }
    });
    return out;
  }

  @override
  Future<void> updateTasks(Iterable<TaskItem> tasks) async {
    final batch = _db.batch();
    for (final t in tasks) {
      batch.update('tasks', t.toRow(), where: 'id = ?', whereArgs: [t.id]);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> deleteTasks(Iterable<int> ids) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete('tasks', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }
}
