import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/habit_log.dart';
import '../core/habits.dart';
import '../core/models.dart';
import '../core/notes.dart';
import '../core/task_fields.dart';
import 'task_repository.dart';
import '../core/focus.dart';
import '../core/nutrition.dart';

/// The database file. The Android widget opens the same file
/// (WidgetDb.kt): keep the name and the columns in step.
const databaseName = 'calm_tasks.db';

const _schemaVersion = 11;

class SqliteTaskRepository implements TaskRepository {
  SqliteTaskRepository._(
    this._db, {
    required this.isNew,
    required this.path,
    this.restoredFrom,
  });

  final Database _db;

  /// True when the database file was created by this open (first run).
  final bool isNew;

  /// The database file.
  final String path;

  /// Set when this open swapped in a restored backup: the files folder
  /// its paths point into (see [rewritePaths]).
  final String? restoredFrom;

  /// A restored database waits here until the next start.
  static String stagedPath(String dbPath) => '$dbPath.restore';
  static String stagedRootPath(String dbPath) => '$dbPath.restore-root';

  /// Swaps a staged restore in, before the database is opened. Returns
  /// the old files folder it came from, or null if nothing was staged.
  static Future<String?> _swapInRestore(String dbPath) async {
    final staged = File(stagedPath(dbPath));
    if (!await staged.exists()) return null;
    for (final x in ['', '-wal', '-shm', '-journal']) {
      final f = File('$dbPath$x');
      if (await f.exists()) await f.delete();
    }
    await staged.rename(dbPath);
    final root = File(stagedRootPath(dbPath));
    if (!await root.exists()) return '';
    final old = await root.readAsString();
    await root.delete();
    return old;
  }

  /// Whether [file] is a sound Calm Tasks database this version can open
  /// (checked before a restore is staged, so a bad file can't stop the
  /// app from starting).
  static Future<bool> looksValid(
    String file, {
    DatabaseFactory? factory,
  }) async {
    Database? db;
    try {
      db = await (factory ?? databaseFactory).openDatabase(
        file,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      final ok = await db.rawQuery('PRAGMA quick_check');
      if (ok.isEmpty || ok.first.values.first != 'ok') return false;
      final v = await db.rawQuery('PRAGMA user_version');
      final version = v.first.values.first as int? ?? 0;
      if (version < 1 || version > _schemaVersion) return false;
      final t = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name IN ('lists', 'tasks', 'settings')",
      );
      return t.length == 3;
    } catch (_) {
      return false;
    } finally {
      await db?.close();
    }
  }

  /// A consistent copy of the database at [out] (for backups).
  Future<void> snapshot(String out) async {
    final f = File(out);
    if (await f.exists()) await f.delete();
    try {
      await _db.execute('VACUUM INTO ?', [out]);
    } on DatabaseException {
      // Older SQLite: flush the log, then copy the file.
      await _db.rawQuery('PRAGMA wal_checkpoint(FULL)');
      await File(path).copy(out);
    }
  }

  /// Rows per table, for "this backup has …".
  Future<Map<String, int>> counts() async => {
    for (final t in [
      'lists',
      'tasks',
      'notes',
      'habits',
      'habit_logs',
      'focus_sessions',
      'food_log',
    ])
      t:
          Sqflite.firstIntValue(
            await _db.rawQuery('SELECT COUNT(*) FROM $t'),
          ) ??
          0,
  };

  /// Points stored file paths at [to] instead of [from] (a backup restored
  /// on a phone whose files folder is elsewhere). Every text column.
  Future<void> rewritePaths(String from, String to) async {
    if (from.isEmpty || from == to) return;
    final tables = await _db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata'",
    );
    await _db.transaction((tx) async {
      for (final t in tables) {
        final name = t['name']! as String;
        final cols = await tx.rawQuery('PRAGMA table_info("$name")');
        for (final c in cols) {
          if ((c['type'] as String? ?? '').toUpperCase() != 'TEXT') continue;
          final col = c['name']! as String;
          await tx.rawUpdate(
            'UPDATE "$name" SET "$col" = REPLACE("$col", ?, ?) '
            'WHERE INSTR("$col", ?) > 0',
            [from, to, from],
          );
        }
      }
    });
  }

  static Future<SqliteTaskRepository> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), databaseName);
    final restoredFrom = await _swapInRestore(dbPath);
    var created = false;
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onUpgrade: (db, from, to) => _upgrade(db, from),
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
          await _upgrade(db, 1);
        },
      ),
    );
    return SqliteTaskRepository._(
      db,
      isNew: created,
      path: dbPath,
      restoredFrom: restoredFrom,
    );
  }

  /// Schema changes after version 1. Never drops user data.
  static Future<void> _upgrade(Database db, int from) async {
    if (from < 3) await _upgradeTo3(db, from);
    if (from < 4) await _upgradeTo4(db);
    if (from < 5) {
      // Appearance and other small settings (the widgets read them too).
      await db.execute(
        'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
    }
    if (from < 6) {
      // Notes: folders, rich text, card colors. list_id 0 = not a project's.
      await db.execute('''
CREATE TABLE note_folders(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  parent_id INTEGER,
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
      await db.execute('ALTER TABLE notes ADD COLUMN folder_id INTEGER');
      await db.execute(
        "ALTER TABLE notes ADD COLUMN content TEXT NOT NULL DEFAULT ''",
      );
      await db.execute('ALTER TABLE notes ADD COLUMN color INTEGER');
    }
    if (from < 7) {
      // Locked notes.
      await db.execute(
        'ALTER TABLE notes ADD COLUMN locked INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (from < 8) {
      // Repeating tasks.
      await db.execute('ALTER TABLE tasks ADD COLUMN repeat TEXT');
    }
    if (from < 9) {
      // Archived projects, files on single tasks.
      await db.execute(
        'ALTER TABLE lists ADD COLUMN archived INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('ALTER TABLE attachments ADD COLUMN task_id INTEGER');
      // Focus timer.
      await db.execute('''
CREATE TABLE focus_sessions(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER,
  list_id INTEGER,
  started_at INTEGER NOT NULL,
  minutes INTEGER NOT NULL DEFAULT 0
)''');
    }
    if (from < 10) {
      // Food journal.
      await db.execute('''
CREATE TABLE foods(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  brand TEXT NOT NULL DEFAULT '',
  barcode TEXT,
  source TEXT NOT NULL DEFAULT 'custom',
  source_id TEXT,
  serving_label TEXT NOT NULL DEFAULT '1 serving',
  serving_grams REAL,
  nutrients TEXT NOT NULL DEFAULT '{}',
  favorite INTEGER NOT NULL DEFAULT 0,
  recipe_servings REAL NOT NULL DEFAULT 1,
  last_used INTEGER
)''');
      await db.execute('''
CREATE TABLE food_log(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  day TEXT NOT NULL,
  meal INTEGER NOT NULL,
  food_id INTEGER,
  name TEXT NOT NULL,
  servings REAL NOT NULL DEFAULT 1,
  serving_label TEXT NOT NULL DEFAULT '',
  nutrients TEXT NOT NULL DEFAULT '{}',
  created_at INTEGER NOT NULL
)''');
      await db.execute('CREATE INDEX food_log_day ON food_log(day)');
      await db.execute('''
CREATE TABLE recipe_items(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recipe_id INTEGER NOT NULL,
  food_id INTEGER NOT NULL,
  servings REAL NOT NULL DEFAULT 1,
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
    }
    if (from < 11) {
      // More than one reminder: the extra ones, minutes before, "1440,60".
      await db.execute('ALTER TABLE tasks ADD COLUMN more_reminders TEXT');
    }
  }

  @override
  Future<Map<String, String>> loadSettings() async => {
    for (final r in await _db.query('settings'))
      r['key'] as String: r['value'] as String,
  };

  @override
  Future<void> saveSettings(Map<String, String> values) async {
    final batch = _db.batch();
    for (final e in values.entries) {
      batch.insert('settings', {
        'key': e.key,
        'value': e.value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> deleteSettings(Iterable<String> keys) async {
    for (final k in keys) {
      await _db.delete('settings', where: 'key = ?', whereArgs: [k]);
    }
  }

  /// Habit categories (seeded), fields, step / glass, and log entries.
  static Future<void> _upgradeTo4(Database db) async {
    await db.execute('''
CREATE TABLE habit_categories(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  icon INTEGER NOT NULL DEFAULT 0,
  amount INTEGER NOT NULL DEFAULT 0,
  unit TEXT NOT NULL DEFAULT '',
  measures TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
    for (final c in defaultCategories()) {
      await db.insert('habit_categories', c.toRow());
    }
    await db.execute('ALTER TABLE habits ADD COLUMN category_id INTEGER');
    await db.execute(
      "ALTER TABLE habits ADD COLUMN measures TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      'ALTER TABLE habits ADD COLUMN step REAL NOT NULL DEFAULT 1',
    );
    await db.execute(
      'ALTER TABLE habits ADD COLUMN glass INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('''
CREATE TABLE habit_entries(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  habit_id INTEGER NOT NULL,
  day TEXT NOT NULL,
  at INTEGER NOT NULL,
  amount REAL NOT NULL DEFAULT 0,
  data TEXT NOT NULL DEFAULT '',
  note TEXT NOT NULL DEFAULT ''
)''');
    await db.execute(
      'CREATE INDEX habit_entries_day ON habit_entries(habit_id, day)',
    );
  }

  static Future<void> _upgradeTo3(Database db, int from) async {
    if (from < 2) await _upgradeTo2(db);
    await db.execute('''
CREATE TABLE task_fields(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER NOT NULL,
  kind INTEGER NOT NULL,
  label TEXT NOT NULL DEFAULT '',
  value TEXT NOT NULL DEFAULT '',
  sort_order INTEGER NOT NULL DEFAULT 0
)''');
    await db.execute('CREATE INDEX task_fields_task ON task_fields(task_id)');
    await db.execute('''
CREATE TABLE habits(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  color INTEGER NOT NULL,
  icon INTEGER NOT NULL DEFAULT 0,
  kind INTEGER NOT NULL DEFAULT 0,
  target REAL NOT NULL DEFAULT 1,
  unit TEXT NOT NULL DEFAULT '',
  repeat INTEGER NOT NULL DEFAULT 0,
  weekdays INTEGER NOT NULL DEFAULT 127,
  times INTEGER NOT NULL DEFAULT 3,
  reminder_minutes INTEGER,
  sort_order INTEGER NOT NULL DEFAULT 0,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
)''');
    await db.execute('''
CREATE TABLE habit_logs(
  habit_id INTEGER NOT NULL,
  day TEXT NOT NULL,
  value REAL NOT NULL,
  PRIMARY KEY(habit_id, day)
)''');
  }

  static Future<void> _upgradeTo2(Database db) async {
    await db.execute(
      'ALTER TABLE lists ADD COLUMN kind INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('ALTER TABLE tasks ADD COLUMN reminder INTEGER');
    await db.execute('''
CREATE TABLE notes(
id INTEGER PRIMARY KEY AUTOINCREMENT,
list_id INTEGER NOT NULL,
title TEXT NOT NULL DEFAULT '',
body TEXT NOT NULL DEFAULT '',
pinned INTEGER NOT NULL DEFAULT 0,
updated_at INTEGER NOT NULL
)''');
    await db.execute('''
CREATE TABLE attachments(
id INTEGER PRIMARY KEY AUTOINCREMENT,
list_id INTEGER NOT NULL,
name TEXT NOT NULL,
path TEXT NOT NULL,
size INTEGER NOT NULL DEFAULT 0,
added_at INTEGER NOT NULL
)''');
  }

  Future<void> close() => _db.close();

  @override
  Future<List<ProjectNote>> loadNotes() async =>
      (await _db.query('notes')).map(ProjectNote.fromRow).toList();

  @override
  Future<ProjectNote> insertNote(ProjectNote note) async {
    final id = await _db.insert('notes', note.toRow());
    return note.copyWith(id: id);
  }

  @override
  Future<void> updateNote(ProjectNote note) =>
      _db.update('notes', note.toRow(), where: 'id = ?', whereArgs: [note.id]);

  @override
  Future<void> deleteNotes(Iterable<int> ids) => _deleteIds('notes', ids);

  @override
  Future<List<NoteFolder>> loadFolders() async =>
      (await _db.query('note_folders')).map(NoteFolder.fromRow).toList();

  @override
  Future<NoteFolder> insertFolder(NoteFolder folder) async {
    final id = await _db.insert('note_folders', folder.toRow());
    return folder.copyWith(id: id);
  }

  @override
  Future<void> updateFolders(List<NoteFolder> folders) async {
    final batch = _db.batch();
    for (final f in folders) {
      batch.update(
        'note_folders',
        f.toRow(),
        where: 'id = ?',
        whereArgs: [f.id],
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> deleteFolders(Iterable<int> ids) =>
      _deleteIds('note_folders', ids);

  @override
  Future<List<Attachment>> loadAttachments() async =>
      (await _db.query('attachments')).map(Attachment.fromRow).toList();

  @override
  Future<Attachment> insertAttachment(Attachment file) async {
    final id = await _db.insert('attachments', file.toRow());
    return file.copyWith(id: id);
  }

  @override
  Future<void> deleteAttachments(Iterable<int> ids) =>
      _deleteIds('attachments', ids);

  @override
  Future<List<TaskField>> loadFields() async =>
      (await _db.query('task_fields')).map(TaskField.fromRow).toList();

  @override
  Future<TaskField> insertField(TaskField f) async {
    final id = await _db.insert('task_fields', f.toRow());
    return f.copyWith(id: id);
  }

  @override
  Future<void> updateField(TaskField f) =>
      _db.update('task_fields', f.toRow(), where: 'id = ?', whereArgs: [f.id]);

  @override
  Future<void> deleteFields(Iterable<int> ids) =>
      _deleteIds('task_fields', ids);

  @override
  Future<List<Habit>> loadHabits() async =>
      (await _db.query('habits')).map(Habit.fromRow).toList();

  @override
  Future<List<HabitLog>> loadHabitLogs() async =>
      (await _db.query('habit_logs')).map(HabitLog.fromRow).toList();

  @override
  Future<Habit> insertHabit(Habit h) async {
    final id = await _db.insert('habits', h.toRow());
    return h.copyWith(id: id);
  }

  @override
  Future<void> updateHabit(Habit h) =>
      _db.update('habits', h.toRow(), where: 'id = ?', whereArgs: [h.id]);

  @override
  Future<List<HabitCategory>> loadCategories() async =>
      (await _db.query('habit_categories')).map(HabitCategory.fromRow).toList();

  @override
  Future<HabitCategory> insertCategory(HabitCategory c) async {
    final id = await _db.insert('habit_categories', c.toRow());
    return c.copyWith(id: id);
  }

  @override
  Future<void> updateCategory(HabitCategory c) => _db.update(
    'habit_categories',
    c.toRow(),
    where: 'id = ?',
    whereArgs: [c.id],
  );

  @override
  Future<void> deleteCategory(int id) async {
    await _db.update(
      'habits',
      {'category_id': null},
      where: 'category_id = ?',
      whereArgs: [id],
    );
    await _db.delete('habit_categories', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<List<Food>> loadFoods() async =>
      (await _db.query('foods')).map(Food.fromRow).toList();

  @override
  Future<Food> saveFood(Food f) async {
    if (f.id != 0) {
      await _db.update('foods', f.toRow(), where: 'id = ?', whereArgs: [f.id]);
      return f;
    }
    return f.copyWith(id: await _db.insert('foods', f.toRow()));
  }

  @override
  Future<void> deleteFood(int id) => _db.transaction((tx) async {
    await tx.delete('foods', where: 'id = ?', whereArgs: [id]);
    await tx.delete(
      'recipe_items',
      where: 'recipe_id = ? OR food_id = ?',
      whereArgs: [id, id],
    );
  });

  @override
  Future<List<FoodEntry>> loadFoodLog() async =>
      (await _db.query('food_log')).map(FoodEntry.fromRow).toList();

  @override
  Future<FoodEntry> saveFoodEntry(FoodEntry e) async {
    if (e.id != 0) {
      await _db.update(
        'food_log',
        e.toRow(),
        where: 'id = ?',
        whereArgs: [e.id],
      );
      return e;
    }
    return e.copyWith(id: await _db.insert('food_log', e.toRow()));
  }

  @override
  Future<void> deleteFoodEntry(int id) =>
      _db.delete('food_log', where: 'id = ?', whereArgs: [id]);

  @override
  Future<Map<int, List<(int, double)>>> loadRecipeItems() async {
    final out = <int, List<(int, double)>>{};
    for (final r in await _db.query('recipe_items', orderBy: 'sort_order')) {
      (out[r['recipe_id']! as int] ??= []).add((
        r['food_id']! as int,
        (r['servings'] as num).toDouble(),
      ));
    }
    return out;
  }

  @override
  Future<void> setRecipeItems(int recipeId, List<(int, double)> items) =>
      _db.transaction((tx) async {
        await tx.delete(
          'recipe_items',
          where: 'recipe_id = ?',
          whereArgs: [recipeId],
        );
        for (final (i, (food, servings)) in items.indexed) {
          await tx.insert('recipe_items', {
            'recipe_id': recipeId,
            'food_id': food,
            'servings': servings,
            'sort_order': i,
          });
        }
      });

  @override
  Future<List<FocusSession>> loadFocus() async =>
      (await _db.query('focus_sessions')).map(FocusSession.fromRow).toList();

  @override
  Future<FocusSession> insertFocus(FocusSession f) async {
    final id = await _db.insert('focus_sessions', f.toRow());
    return f.copyWith(id: id);
  }

  @override
  Future<void> deleteFocus(int id) =>
      _db.delete('focus_sessions', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<HabitEntry>> loadEntries() async =>
      (await _db.query('habit_entries')).map(HabitEntry.fromRow).toList();

  @override
  Future<HabitEntry> insertEntry(HabitEntry e) async {
    final id = await _db.insert('habit_entries', e.toRow());
    return e.copyWith(id: id);
  }

  @override
  Future<void> updateEntry(HabitEntry e) => _db.update(
    'habit_entries',
    e.toRow(),
    where: 'id = ?',
    whereArgs: [e.id],
  );

  @override
  Future<void> deleteEntry(int id) =>
      _db.delete('habit_entries', where: 'id = ?', whereArgs: [id]);

  @override
  Future<void> deleteHabit(int id) async {
    await _db.delete('habit_entries', where: 'habit_id = ?', whereArgs: [id]);
    await _db.delete('habit_logs', where: 'habit_id = ?', whereArgs: [id]);
    await _db.delete('habits', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> setHabitLog(HabitLog log) async {
    if (log.value <= 0) {
      await _db.delete(
        'habit_logs',
        where: 'habit_id = ? AND day = ?',
        whereArgs: [log.habitId, log.toRow()['day']],
      );
    } else {
      await _db.insert(
        'habit_logs',
        log.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> _deleteIds(String table, Iterable<int> ids) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete(table, where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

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
