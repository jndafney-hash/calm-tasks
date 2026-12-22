import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../core/models.dart';
import '../core/palette.dart';
import '../core/task_logic.dart';
import 'task_repository.dart';

/// App state: every list and task, held in memory (a to-do set is small)
/// and written through to the repository. Widgets listen to it.
class TaskStore extends ChangeNotifier {
  TaskStore(this._repo, {this.onChanged, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final TaskRepository _repo;
  final DateTime Function() _clock;

  /// Called after every saved change (refreshes the home screen widget).
  final Future<void> Function()? onChanged;

  /// Called with the stored copies of files whose records were deleted.
  void Function(List<String> paths)? onFilesRemoved;

  TaskIndex _index = TaskIndex(const [], const []);
  List<ProjectNote> _notes = const [];
  List<Attachment> _files = const [];
  bool _loaded = false;

  bool get loaded => _loaded;
  TaskIndex get index => _index;
  DateTime get now => _clock();

  Future<void> load({bool seed = false}) async {
    if (seed) await _seed();
    _rebuild(await _repo.loadLists(), await _repo.loadTasks());
    _notes = await _repo.loadNotes();
    _files = await _repo.loadAttachments();
    _loaded = true;
    notifyListeners();
  }

  void _rebuild(List<TaskList> lists, List<TaskItem> tasks) =>
      _index = TaskIndex(lists, tasks);

  Future<void> _saved() async {
    notifyListeners();
    try {
      await onChanged?.call();
    } catch (e) {
      debugPrint('onChanged failed: $e');
    }
  }

  int _nextSort(Iterable<int> orders) =>
      orders.isEmpty ? 0 : orders.reduce((a, b) => a > b ? a : b) + 1;

  // ---------------------------------------------------------------- tasks

  Future<TaskItem> addTask({
    required String title,
    int? listId,
    int? parentId,
    DateTime? due,
    int? dueMinutes,
    Priority priority = Priority.none,
    String note = '',
    int? reminder,
  }) async {
    final parent = parentId == null ? null : _index.task(parentId);
    final siblings = parentId == null
        ? _index.roots
        : _index.childrenOf(parentId);
    final draft = TaskItem(
      id: 0,
      title: title.trim(),
      // Subtasks live in their parent's list.
      listId: parent?.listId ?? listId,
      parentId: parentId,
      due: due == null ? null : dayOf(due),
      dueMinutes: due == null ? null : dueMinutes,
      priority: priority,
      note: note,
      createdAt: now,
      sortOrder: _nextSort(siblings.map((t) => t.sortOrder)),
      reminder: due == null ? null : reminder,
    );
    final saved = (await _repo.insertTasks([draft])).single;
    _rebuild(_index.lists, [..._index.tasks, saved]);
    await _saved();
    return saved;
  }

  Future<void> updateTask(TaskItem task) async {
    var changed = [task];
    final old = _index.task(task.id);
    // Moving a task to another list takes its subtasks along.
    if (old != null && old.listId != task.listId) {
      changed = [
        task,
        for (final d in _index.descendantsOf(task.id))
          d.copyWith(listId: task.listId),
      ];
    }
    await _repo.updateTasks(changed);
    final byId = {for (final t in changed) t.id: t};
    _rebuild(_index.lists, [for (final t in _index.tasks) byId[t.id] ?? t]);
    await _saved();
  }

  /// Finishing a task finishes its open subtasks too; reopening it leaves
  /// them as they are.
  Future<void> toggleDone(int id) async {
    final t = _index.task(id);
    if (t == null) return;
    final changed = <TaskItem>[];
    if (t.isDone) {
      changed.add(t.copyWith(completedAt: null));
    } else {
      final at = now;
      changed.add(t.copyWith(completedAt: at));
      for (final d in _index.descendantsOf(id)) {
        if (!d.isDone) changed.add(d.copyWith(completedAt: at));
      }
    }
    await _repo.updateTasks(changed);
    final byId = {for (final c in changed) c.id: c};
    _rebuild(_index.lists, [for (final x in _index.tasks) byId[x.id] ?? x]);
    await _saved();
  }

  /// Deletes a task and its subtasks; returns them for [restore].
  Future<List<TaskItem>> deleteTask(int id) async {
    final t = _index.task(id);
    if (t == null) return const [];
    final gone = [t, ..._index.descendantsOf(id)];
    final ids = gone.map((x) => x.id).toSet();
    await _repo.deleteTasks(ids);
    _rebuild(
      _index.lists,
      _index.tasks.where((x) => !ids.contains(x.id)).toList(),
    );
    await _saved();
    return gone;
  }

  /// Puts back tasks returned by [deleteTask] (same ids).
  Future<void> restore(List<TaskItem> tasks) async {
    if (tasks.isEmpty) return;
    final saved = await _repo.insertTasks(tasks);
    _rebuild(_index.lists, [..._index.tasks, ...saved]);
    await _saved();
  }

  // ---------------------------------------------------------------- lists

  Future<TaskList> addList(
    String name, {
    int? color,
    int? parentId,
    ListKind kind = ListKind.list,
  }) async {
    final parent = _index.list(parentId);
    final draft = TaskList(
      id: 0,
      name: name.trim(),
      // Sections share their project's colour.
      color:
          color ??
          (kind == ListKind.section && parent != null
              ? parent.color
              : listColors[_index.lists.length % listColors.length]),
      parentId: parentId,
      kind: kind,
      sortOrder: _nextSort(_index.subLists(parentId).map((l) => l.sortOrder)),
    );
    final saved = await _repo.insertList(draft);
    _rebuild([..._index.lists, saved], _index.tasks);
    await _saved();
    return saved;
  }

  /// Saves a list. A parent that would make a loop is refused.
  Future<bool> updateList(TaskList list) async {
    if (list.parentId != null &&
        _index.listAndDescendants(list.id).contains(list.parentId)) {
      return false;
    }
    await _repo.updateList(list);
    _rebuild([
      for (final l in _index.lists) l.id == list.id ? list : l,
    ], _index.tasks);
    await _saved();
    return true;
  }

  /// Deletes a list, its sub-lists and all their tasks, notes and files.
  Future<void> deleteList(int id) async {
    final listIds = _index.listAndDescendants(id);
    final taskIds = _index.tasks
        .where((t) => listIds.contains(t.listId))
        .map((t) => t.id)
        .toSet();
    final notes = _notes.where((n) => listIds.contains(n.listId)).toList();
    final files = _files.where((f) => listIds.contains(f.listId)).toList();
    await _repo.deleteTasks(taskIds);
    await _repo.deleteNotes(notes.map((n) => n.id));
    await _repo.deleteAttachments(files.map((f) => f.id));
    await _repo.deleteLists(listIds);
    _notes = _notes.where((n) => !listIds.contains(n.listId)).toList();
    _files = _files.where((f) => !listIds.contains(f.listId)).toList();
    if (files.isNotEmpty) onFilesRemoved?.call([for (final f in files) f.path]);
    _rebuild(
      _index.lists.where((l) => !listIds.contains(l.id)).toList(),
      _index.tasks.where((t) => !taskIds.contains(t.id)).toList(),
    );
    await _saved();
  }

  // ---------------------------------------------------------------- notes

  /// A project's notes: pinned first, then most recently edited.
  List<ProjectNote> notesFor(int listId) {
    final out = _notes.where((n) => n.listId == listId).toList()
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return out;
  }

  ProjectNote? note(int id) {
    for (final n in _notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Future<ProjectNote> addNote(int listId, {String title = ''}) async {
    final saved = await _repo.insertNote(
      ProjectNote(
        id: 0,
        listId: listId,
        title: title,
        body: '',
        updatedAt: now,
      ),
    );
    _notes = [..._notes, saved];
    notifyListeners();
    return saved;
  }

  Future<void> updateNote(ProjectNote note, {bool touch = true}) async {
    final n = touch ? note.copyWith(updatedAt: now) : note;
    await _repo.updateNote(n);
    _notes = [for (final x in _notes) x.id == n.id ? n : x];
    notifyListeners();
  }

  Future<void> deleteNote(int id) async {
    await _repo.deleteNotes([id]);
    _notes = _notes.where((n) => n.id != id).toList();
    notifyListeners();
  }

  // ---------------------------------------------------------------- files

  /// A project's files, newest first.
  List<Attachment> filesFor(int listId) =>
      _files.where((f) => f.listId == listId).toList()
        ..sort((a, b) => b.addedAt.compareTo(a.addedAt));

  /// Records a file already copied into the app's storage.
  Future<Attachment> addAttachment({
    required int listId,
    required String name,
    required String path,
    required int size,
  }) async {
    final saved = await _repo.insertAttachment(
      Attachment(
        id: 0,
        listId: listId,
        name: name,
        path: path,
        size: size,
        addedAt: now,
      ),
    );
    _files = [..._files, saved];
    notifyListeners();
    return saved;
  }

  Future<void> deleteAttachment(int id) async {
    final f = _files.where((x) => x.id == id).firstOrNull;
    if (f == null) return;
    await _repo.deleteAttachments([id]);
    _files = _files.where((x) => x.id != id).toList();
    onFilesRemoved?.call([f.path]);
    notifyListeners();
  }

  // ---------------------------------------------------------------- seed

  /// First-run examples, so the app shows what it can do.
  Future<void> _seed() async {
    final today = dayOf(now);
    final personal = await _repo.insertList(
      const TaskList(id: 0, name: 'Personal', color: 0xFF7FA7CF),
    );
    final home = await _repo.insertList(
      TaskList(id: 0, name: 'Home', color: 0xFF8FC1D4, parentId: personal.id),
    );
    final work = await _repo.insertList(
      const TaskList(id: 0, name: 'Work', color: 0xFF2F5F8F, sortOrder: 1),
    );
    await _repo.insertList(
      const TaskList(id: 0, name: 'Errands', color: 0xFF5FB3B3, sortOrder: 2),
    );

    final welcome = (await _repo.insertTasks([
      TaskItem(
        id: 0,
        title: 'Say hello to Calm Tasks',
        listId: personal.id,
        due: today,
        createdAt: now,
        note:
            'Tap a task to open it. Every task can have notes like this '
            'one, and subtasks — which can have subtasks of their own.\n\n'
            'Lists can have sub-lists too: see Personal › Home.',
      ),
    ])).single;
    final widget = (await _repo.insertTasks([
      TaskItem(
        id: 0,
        title: 'Add the widget to your home screen',
        listId: personal.id,
        parentId: welcome.id,
        createdAt: now,
        sortOrder: 2,
      ),
    ])).single;
    await _repo.insertTasks([
      TaskItem(
        id: 0,
        title: 'Tick off a task',
        listId: personal.id,
        parentId: welcome.id,
        createdAt: now,
      ),
      TaskItem(
        id: 0,
        title: 'Swipe a task left to delete it',
        listId: personal.id,
        parentId: welcome.id,
        createdAt: now,
        sortOrder: 1,
      ),
      TaskItem(
        id: 0,
        title: 'Long-press the home screen, then Widgets',
        listId: personal.id,
        parentId: widget.id,
        createdAt: now,
      ),
      TaskItem(
        id: 0,
        title: 'Water the plants',
        listId: home.id,
        due: today,
        dueMinutes: 18 * 60,
        createdAt: now,
      ),
      TaskItem(
        id: 0,
        title: 'Plan next week',
        listId: work.id,
        due: today.add(const Duration(days: 1)),
        priority: Priority.medium,
        createdAt: now,
      ),
    ]);
  }
}
