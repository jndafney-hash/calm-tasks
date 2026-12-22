import '../core/habits.dart';
import '../core/models.dart';
import '../core/task_fields.dart';

/// Persistence for lists and tasks. A draft with id 0 gets a new id;
/// any other id is kept (used to restore after undo).
abstract interface class TaskRepository {
  Future<List<TaskList>> loadLists();
  Future<List<TaskItem>> loadTasks();
  Future<TaskList> insertList(TaskList list);
  Future<void> updateList(TaskList list);
  Future<void> deleteLists(Iterable<int> ids);
  Future<List<TaskItem>> insertTasks(Iterable<TaskItem> tasks);
  Future<void> updateTasks(Iterable<TaskItem> tasks);
  Future<void> deleteTasks(Iterable<int> ids);

  Future<List<ProjectNote>> loadNotes();
  Future<ProjectNote> insertNote(ProjectNote note);
  Future<void> updateNote(ProjectNote note);
  Future<void> deleteNotes(Iterable<int> ids);

  Future<List<Attachment>> loadAttachments();
  Future<Attachment> insertAttachment(Attachment file);
  Future<void> deleteAttachments(Iterable<int> ids);

  Future<List<TaskField>> loadFields();
  Future<TaskField> insertField(TaskField field);
  Future<void> updateField(TaskField field);
  Future<void> deleteFields(Iterable<int> ids);

  Future<List<Habit>> loadHabits();
  Future<List<HabitLog>> loadHabitLogs();
  Future<Habit> insertHabit(Habit habit);
  Future<void> updateHabit(Habit habit);

  /// Deletes the habit and its history.
  Future<void> deleteHabit(int id);

  /// Saves a day's value; 0 or less removes it.
  Future<void> setHabitLog(HabitLog log);
}

/// In-memory repository, for tests.
class MemoryTaskRepository implements TaskRepository {
  final lists = <int, TaskList>{};
  final tasks = <int, TaskItem>{};
  final notes = <int, ProjectNote>{};
  final files = <int, Attachment>{};
  var _nextList = 1;
  var _nextTask = 1;
  var _nextNote = 1;
  var _nextFile = 1;
  var _nextField = 1;
  var _nextHabit = 1;
  final fields = <int, TaskField>{};
  final habits = <int, Habit>{};
  final habitLogs = <String, HabitLog>{};

  @override
  Future<List<TaskField>> loadFields() async => fields.values.toList();

  @override
  Future<TaskField> insertField(TaskField f) async {
    final saved = f.id == 0 ? f.copyWith(id: _nextField++) : f;
    fields[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateField(TaskField f) async => fields[f.id] = f;

  @override
  Future<void> deleteFields(Iterable<int> ids) async {
    for (final id in ids) {
      fields.remove(id);
    }
  }

  @override
  Future<List<Habit>> loadHabits() async => habits.values.toList();

  @override
  Future<List<HabitLog>> loadHabitLogs() async => habitLogs.values.toList();

  @override
  Future<Habit> insertHabit(Habit h) async {
    final saved = h.id == 0 ? h.copyWith(id: _nextHabit++) : h;
    habits[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateHabit(Habit h) async => habits[h.id] = h;

  @override
  Future<void> deleteHabit(int id) async {
    habits.remove(id);
    habitLogs.removeWhere((_, l) => l.habitId == id);
  }

  @override
  Future<void> setHabitLog(HabitLog log) async {
    final key = '${log.habitId}:${log.toRow()['day']}';
    if (log.value <= 0) {
      habitLogs.remove(key);
    } else {
      habitLogs[key] = log;
    }
  }

  @override
  Future<List<ProjectNote>> loadNotes() async => notes.values.toList();

  @override
  Future<ProjectNote> insertNote(ProjectNote note) async {
    final saved = note.id == 0 ? note.copyWith(id: _nextNote++) : note;
    notes[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateNote(ProjectNote note) async => notes[note.id] = note;

  @override
  Future<void> deleteNotes(Iterable<int> ids) async {
    for (final id in ids) {
      notes.remove(id);
    }
  }

  @override
  Future<List<Attachment>> loadAttachments() async => files.values.toList();

  @override
  Future<Attachment> insertAttachment(Attachment file) async {
    final saved = file.id == 0 ? file.copyWith(id: _nextFile++) : file;
    files[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> deleteAttachments(Iterable<int> ids) async {
    for (final id in ids) {
      files.remove(id);
    }
  }

  @override
  Future<List<TaskList>> loadLists() async => lists.values.toList();

  @override
  Future<List<TaskItem>> loadTasks() async => tasks.values.toList();

  @override
  Future<TaskList> insertList(TaskList list) async {
    final saved = list.id == 0 ? list.copyWith(id: _nextList++) : list;
    if (saved.id >= _nextList) _nextList = saved.id + 1;
    lists[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateList(TaskList list) async => lists[list.id] = list;

  @override
  Future<void> deleteLists(Iterable<int> ids) async {
    for (final id in ids) {
      lists.remove(id);
    }
  }

  @override
  Future<List<TaskItem>> insertTasks(Iterable<TaskItem> items) async {
    final out = <TaskItem>[];
    for (final t in items) {
      final saved = t.id == 0 ? t.copyWith(id: _nextTask++) : t;
      if (saved.id >= _nextTask) _nextTask = saved.id + 1;
      tasks[saved.id] = saved;
      out.add(saved);
    }
    return out;
  }

  @override
  Future<void> updateTasks(Iterable<TaskItem> items) async {
    for (final t in items) {
      tasks[t.id] = t;
    }
  }

  @override
  Future<void> deleteTasks(Iterable<int> ids) async {
    for (final id in ids) {
      tasks.remove(id);
    }
  }
}
