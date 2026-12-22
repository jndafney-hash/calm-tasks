import '../core/habit_log.dart';
import '../core/habits.dart';
import '../core/models.dart';
import '../core/notes.dart';
import '../core/task_fields.dart';
import '../core/focus.dart';
import '../core/nutrition.dart';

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
  Future<List<NoteFolder>> loadFolders();
  Future<NoteFolder> insertFolder(NoteFolder folder);
  Future<void> updateFolders(List<NoteFolder> folders);
  Future<void> deleteFolders(Iterable<int> ids);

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

  Future<List<HabitCategory>> loadCategories();
  Future<HabitCategory> insertCategory(HabitCategory category);
  Future<void> updateCategory(HabitCategory category);

  /// Deletes the category; its habits keep going without one.
  Future<void> deleteCategory(int id);

  Future<List<HabitEntry>> loadEntries();

  /// Key / value settings (appearance, tag colors).
  Future<Map<String, String>> loadSettings();
  Future<void> saveSettings(Map<String, String> values);
  Future<void> deleteSettings(Iterable<String> keys);

  Future<HabitEntry> insertEntry(HabitEntry entry);
  Future<void> updateEntry(HabitEntry entry);
  Future<void> deleteEntry(int id);

  Future<List<FocusSession>> loadFocus();
  Future<FocusSession> insertFocus(FocusSession session);
  Future<void> deleteFocus(int id);

  Future<List<Food>> loadFoods();
  Future<Food> saveFood(Food food);
  Future<void> deleteFood(int id);
  Future<List<FoodEntry>> loadFoodLog();
  Future<FoodEntry> saveFoodEntry(FoodEntry entry);
  Future<void> deleteFoodEntry(int id);

  /// Recipe id → its ingredients (food id, servings), in order.
  Future<Map<int, List<(int, double)>>> loadRecipeItems();
  Future<void> setRecipeItems(int recipeId, List<(int, double)> items);
}

/// In-memory repository, for tests.
class MemoryTaskRepository implements TaskRepository {
  final lists = <int, TaskList>{};
  final tasks = <int, TaskItem>{};
  final notes = <int, ProjectNote>{};
  final folders = <int, NoteFolder>{};
  var _nextFolder = 1;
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
  var _nextCategory = 1;
  var _nextEntry = 1;
  late final categories = <int, HabitCategory>{
    for (final c in defaultCategories())
      _nextCategory: c.copyWith(id: _nextCategory++),
  };
  final entries = <int, HabitEntry>{};
  final settings = <String, String>{};

  @override
  Future<Map<String, String>> loadSettings() async => {...settings};

  @override
  Future<void> saveSettings(Map<String, String> values) async =>
      settings.addAll(values);

  @override
  Future<void> deleteSettings(Iterable<String> keys) async =>
      keys.forEach(settings.remove);

  @override
  Future<List<HabitCategory>> loadCategories() async =>
      categories.values.toList();

  @override
  Future<HabitCategory> insertCategory(HabitCategory c) async {
    final saved = c.id == 0 ? c.copyWith(id: _nextCategory++) : c;
    categories[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateCategory(HabitCategory c) async => categories[c.id] = c;

  @override
  Future<void> deleteCategory(int id) async {
    categories.remove(id);
    for (final h in habits.values.toList()) {
      if (h.categoryId == id) habits[h.id] = h.copyWith(categoryId: null);
    }
  }

  @override
  Future<List<HabitEntry>> loadEntries() async => entries.values.toList();

  @override
  Future<HabitEntry> insertEntry(HabitEntry e) async {
    final saved = e.id == 0 ? e.copyWith(id: _nextEntry++) : e;
    entries[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateEntry(HabitEntry e) async => entries[e.id] = e;

  @override
  Future<void> deleteEntry(int id) async => entries.remove(id);

  final foods = <int, Food>{};
  final foodLog = <int, FoodEntry>{};
  final recipeItems = <int, List<(int, double)>>{};
  var _nextFood = 1;
  var _nextFoodEntry = 1;

  @override
  Future<List<Food>> loadFoods() async => foods.values.toList();

  @override
  Future<Food> saveFood(Food f) async {
    final saved = f.id == 0 ? f.copyWith(id: _nextFood++) : f;
    foods[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> deleteFood(int id) async {
    foods.remove(id);
    recipeItems.remove(id);
    for (final l in recipeItems.values) {
      l.removeWhere((i) => i.$1 == id);
    }
  }

  @override
  Future<List<FoodEntry>> loadFoodLog() async => foodLog.values.toList();

  @override
  Future<FoodEntry> saveFoodEntry(FoodEntry e) async {
    final saved = e.id == 0 ? e.copyWith(id: _nextFoodEntry++) : e;
    foodLog[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> deleteFoodEntry(int id) async => foodLog.remove(id);

  @override
  Future<Map<int, List<(int, double)>>> loadRecipeItems() async => {
    for (final e in recipeItems.entries) e.key: [...e.value],
  };

  @override
  Future<void> setRecipeItems(int recipeId, List<(int, double)> items) async =>
      recipeItems[recipeId] = [...items];

  final focus = <int, FocusSession>{};
  var _nextFocus = 1;

  @override
  Future<List<FocusSession>> loadFocus() async => focus.values.toList();

  @override
  Future<FocusSession> insertFocus(FocusSession f) async {
    final saved = f.id == 0 ? f.copyWith(id: _nextFocus++) : f;
    focus[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> deleteFocus(int id) async => focus.remove(id);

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
    entries.removeWhere((_, e) => e.habitId == id);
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
  Future<List<NoteFolder>> loadFolders() async => folders.values.toList();

  @override
  Future<NoteFolder> insertFolder(NoteFolder folder) async {
    final saved = folder.id == 0 ? folder.copyWith(id: _nextFolder++) : folder;
    folders[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateFolders(List<NoteFolder> list) async {
    for (final f in list) {
      folders[f.id] = f;
    }
  }

  @override
  Future<void> deleteFolders(Iterable<int> ids) async {
    for (final id in ids) {
      folders.remove(id);
    }
  }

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
