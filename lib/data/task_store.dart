import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../core/habit_log.dart';
import '../core/habits.dart';
import '../core/models.dart';
import '../core/notes.dart';
import '../core/parcels.dart';
import '../core/plants.dart';
import '../core/shopping.dart';
import '../core/palette.dart';
import '../core/task_fields.dart';
import '../core/tags.dart';
import '../core/task_logic.dart';
import '../core/theme_palette.dart';
import '../core/trash.dart';
import 'task_repository.dart';
import '../core/focus.dart';
import '../core/related.dart';

/// App state: every list and task, held in memory (a to-do set is small)
/// and written through to the repository. Widgets listen to it.
class TaskStore extends ChangeNotifier {
  TaskStore(this._repo, {this.onChanged, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final TaskRepository _repo;

  /// For companions that keep their own data (the food journal).
  TaskRepository get repo => _repo;
  final DateTime Function() _clock;

  /// Called after every saved change (refreshes the home screen widget).
  final Future<void> Function()? onChanged;

  /// Called with the stored copies of files whose records were deleted.
  void Function(List<String> paths)? onFilesRemoved;

  TaskIndex _index = TaskIndex(const [], const []);
  List<ProjectNote> _notes = const [];
  FolderTree _folders = FolderTree(const []);
  List<Attachment> _files = const [];
  final _trashFiles = <int, List<Attachment>>{};
  List<FocusSession> _focus = const [];
  List<TaskField> _fields = const [];

  /// Details of deleted tasks, kept so Undo can put them back.
  final _trashFields = <int, List<TaskField>>{};
  HabitIndex _habits = HabitIndex(const [], const []);
  List<HabitLog> _habitLogs = const [];

  List<HabitCategory> _categories = const [];
  List<HabitEntry> _entries = const [];

  HabitIndex get habits => _habits;

  /// Habit categories, in order.
  List<HabitCategory> get categories => [..._categories]
    ..sort(
      (a, b) => a.sortOrder != b.sortOrder
          ? a.sortOrder.compareTo(b.sortOrder)
          : a.id.compareTo(b.id),
    );

  HabitCategory? category(int? id) {
    if (id == null) return null;
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  bool _loaded = false;

  // ----------------------------------------------------------------- tags

  /// Each thing that can hold #tags, as one text.
  Iterable<String> get _taggable sync* {
    for (final t in _index.tasks) {
      yield '${t.title}\n${t.note}';
    }
    for (final h in _habits.habits) {
      yield h.name;
    }
    for (final e in _entries) {
      yield e.note;
    }
    for (final n in _notes) {
      yield '${n.title}\n${n.body}';
    }
    for (final o in toolThings) {
      yield o.text;
    }
    for (final l in _index.lists) {
      yield listTags(l.id);
    }
  }

  /// A list's or project's tags, as "#a #b" text (pref `tags.list.<id>`).
  String listTags(int listId) => pref('tags.list.$listId') ?? '';
  Future<void> setListTags(int listId, String text) =>
      setPref('tags.list.$listId', tagsIn(text).map((t) => '#$t').join(' '));

  /// Plants, shopping items and packages (kept in prefs) as text, for
  /// #tags and #testrun.
  List<ToolThing> get toolThings => [
    for (final p in parsePlants(pref('plants')))
      ToolThing(
        kind: ToolKind.plant,
        id: p.id,
        title: p.name,
        text: [p.name, p.place, p.notes].where((x) => x.isNotEmpty).join('\n'),
      ),
    for (final i in parseShopList(pref('shopping')))
      ToolThing(kind: ToolKind.shopping, id: i.id, title: i.name, text: i.name),
    for (final p in parseParcels(pref('parcels')))
      ToolThing(
        kind: ToolKind.package,
        id: p.id,
        title: p.title,
        text: p.label,
      ),
  ];

  /// Every tag in use, most used first, with how many things have it.
  List<(String, int)> get tags => rankTags(_taggable);

  /// Everything tagged #[tag].
  TagHits tagged(String tag) {
    final t = tag.toLowerCase();
    bool has(String text) => tagsIn(text).contains(t);
    return TagHits(
      tasks: [
        for (final x in _index.tasks)
          if (has('${x.title}\n${x.note}')) x,
      ],
      habits: [
        for (final h in _habits.habits)
          if (!h.archived && has(h.name)) h,
      ],
      entries: [
        for (final e in _entries)
          if (has(e.note)) e,
      ]..sort((a, b) => b.at.compareTo(a.at)),
      tools: [
        for (final o in toolThings)
          if (has(o.text)) o,
      ],
      notes: [
        for (final n in _notes)
          if (has('${n.title}\n${n.body}')) n,
      ],
      lists: [
        for (final l in _index.lists)
          if (!l.archived && has(listTags(l.id))) l,
      ],
    );
  }

  /// A tag's color (chosen, else one picked from its name).
  int tagColor(String tag) =>
      _settings.tagColors[tag.toLowerCase()] ??
      tagPalette[tag.toLowerCase().codeUnits.fold<int>(
            0,
            (a, b) => a * 31 + b,
          ) %
          tagPalette.length];

  Future<void> setTagColor(String tag, int color) => updateSettings(
    _settings.copyWith(
      tagColors: {..._settings.tagColors, tag.toLowerCase(): color},
    ),
  );

  AppSettings _settings = const AppSettings();

  /// Appearance and tag colors.
  AppSettings get settings => _settings;

  /// Saves [s] (the widgets' colors too) and redraws the app and widgets.
  Future<void> updateSettings(AppSettings s) async {
    final gone = _settings.tagColors.keys.where(
      (k) => !s.tagColors.containsKey(k),
    );
    _settings = s;
    await _repo.saveSettings(s.toMap());
    if (gone.isNotEmpty) {
      await _repo.deleteSettings([for (final k in gone) 'tag_color.$k']);
    }
    await _saved();
  }

  /// Small view choices (Notes grid or list…), by key.
  Map<String, String> _prefs = const {};

  String? pref(String key) => _prefs['pref.$key'];

  /// [pref] read as JSON, parsed once per value (build 239: screens read
  /// the same settings on every redraw, which made scrolling stutter).
  /// Treat the result as read-only. Null when missing or not JSON.
  Object? prefJson(String key) {
    final raw = pref(key);
    if (raw == null || raw.isEmpty) return null;
    final hit = _jsonMemo[key];
    if (hit != null && identical(hit.$1, raw)) return hit.$2;
    Object? v;
    try {
      v = jsonDecode(raw);
    } catch (_) {
      v = null;
    }
    if (_jsonMemo.length > 400) _jsonMemo.clear();
    _jsonMemo[key] = (raw, v);
    return v;
  }

  final _jsonMemo = <String, (String, Object?)>{};

  /// Like [setPref] but redraws nothing: for things saved while you
  /// scroll or type (your place on a page, unsent text).
  Future<void> setQuietPref(String key, String value) async {
    if (_prefs['pref.$key'] == value) return;
    _prefs = {..._prefs, 'pref.$key': value};
    await _repo.saveSettings({'pref.$key': value});
  }

  Future<void> setPref(String key, String value) async {
    // Same value: no save, no app-wide redraw (build 239).
    if (_prefs['pref.$key'] == value) return;
    _prefs = {..._prefs, 'pref.$key': value};
    await _repo.saveSettings({'pref.$key': value});
    notifyListeners();
  }

  bool get loaded => _loaded;

  /// Redraws the home screen widgets (for changes kept in prefs, which
  /// don't trigger one by themselves).
  Future<void> refreshWidgets() async {
    try {
      await onChanged?.call();
    } catch (e) {
      debugPrint('onChanged failed: $e');
    }
  }

  TaskIndex get index => _index;
  DateTime get now => _clock();

  Future<void> load({bool seed = false}) async {
    if (seed) await _seed();
    _rebuild(await _repo.loadLists(), await _repo.loadTasks());
    // Repeating tasks ticked by the home screen widget come back now.
    for (final t in _index.tasks.toList()) {
      if (t.repeat != null && t.isDone) await _roll(t, t.completedAt!);
    }
    _notes = await _repo.loadNotes();
    _folders = FolderTree(await _repo.loadFolders());
    _files = await _repo.loadAttachments();
    _fields = await _repo.loadFields();
    _habitLogs = await _repo.loadHabitLogs();
    _habits = HabitIndex(await _repo.loadHabits(), _habitLogs);
    _categories = await _repo.loadCategories();
    _entries = await _repo.loadEntries();
    _focus = await _repo.loadFocus();
    final stored = await _repo.loadSettings();
    _settings = AppSettings.fromMap(stored);
    _prefs = {
      for (final e in stored.entries)
        if (e.key.startsWith('pref.')) e.key: e.value,
    };
    // Keep the widgets' colors in step with this version's themes.
    final style = _settings.widgetStyleJson();
    if (stored['widget_style'] != style) {
      await _repo.saveSettings({'widget_style': style});
    }
    _loaded = true;
    await _expireTrash();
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
    List<int> moreReminders = const [],
    Repeat? repeat,
  }) async {
    // A repeating task always has a date: its first occurrence.
    if (repeat != null) due = repeat.firstOnOrAfter(due ?? now);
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
      moreReminders: due == null || reminder == null ? const [] : moreReminders,
      repeat: repeat,
    );
    final saved = (await _repo.insertTasks([draft])).single;
    _rebuild(_index.lists, [..._index.tasks, saved]);
    await _saved();
    return saved;
  }

  /// A copy of a task (and its open subtasks) in another place: same
  /// name, notes, day, time, priority, reminders and repeat; not done.
  Future<TaskItem?> copyTaskTo(int id, int? listId) async {
    final t = _index.task(id);
    if (t == null) return null;
    Future<TaskItem> copy(TaskItem src, {int? parentId}) async {
      final made = await addTask(
        title: src.title,
        listId: listId,
        parentId: parentId,
        due: src.due,
        dueMinutes: src.dueMinutes,
        priority: src.priority,
        note: src.note,
        reminder: src.reminder,
        moreReminders: src.moreReminders,
        repeat: src.repeat,
      );
      for (final k in _index.childrenOf(src.id)) {
        if (!k.isDone) await copy(k, parentId: made.id);
      }
      return made;
    }

    return copy(t);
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

  /// Puts [parentId]'s subtasks in the order of [ids] (drag to reorder).
  Future<void> reorderSubtasks(int parentId, List<int> ids) async {
    final changed = <TaskItem>[];
    for (final (i, id) in ids.indexed) {
      final t = _index.task(id);
      if (t == null || t.parentId != parentId) continue;
      if (t.sortOrder != i) changed.add(t.copyWith(sortOrder: i));
    }
    if (changed.isEmpty) return;
    await _repo.updateTasks(changed);
    final byId = {for (final t in changed) t.id: t};
    _rebuild(_index.lists, [for (final t in _index.tasks) byId[t.id] ?? t]);
    await _saved();
  }

  /// A subtask becomes a task of its own, in the same list, last there.
  /// Its own subtasks come along.
  Future<void> makeTopLevel(int id) async {
    final t = _index.task(id);
    if (t == null || t.parentId == null) return;
    final siblings = _index.tasks.where(
      (x) => x.parentId == null && x.listId == t.listId,
    );
    await updateTask(
      t.copyWith(
        parentId: null,
        sortOrder: _nextSort(siblings.map((x) => x.sortOrder)),
      ),
    );
  }

  /// Finishing a task finishes its open subtasks too; reopening it leaves
  /// them as they are.
  /// The latest repeating task that came back (for "Next: …" + Undo).
  final rolls = ValueNotifier<RepeatRoll?>(null);

  /// Ticking a repeating task: a done copy stays as the record (same day,
  /// no repeat), and the task itself moves to its next date with its
  /// subtasks unticked.
  Future<RepeatRoll> _roll(TaskItem t, DateTime at) async {
    final record = (await _repo.insertTasks([
      t.copyWith(id: 0, completedAt: at, repeat: null),
    ])).single;
    final kids = _index.descendantsOf(t.id);
    final next = t.copyWith(
      completedAt: null,
      due: t.repeat!.nextFrom(t.due, now),
    );
    final changed = [
      next,
      for (final k in kids)
        if (k.isDone) k.copyWith(completedAt: null),
    ];
    await _repo.updateTasks(changed);
    final byId = {for (final c in changed) c.id: c};
    _rebuild(_index.lists, [
      for (final x in _index.tasks) byId[x.id] ?? x,
      record,
    ]);
    return RepeatRoll(
      before: [t.copyWith(completedAt: null), ...kids],
      record: record.id,
      next: next.due!,
      title: t.title,
    );
  }

  /// Puts a repeating task back as it was before [roll].
  Future<void> undoRoll(RepeatRoll roll) async {
    await _repo.deleteTasks({roll.record});
    await _repo.updateTasks(roll.before);
    final byId = {for (final c in roll.before) c.id: c};
    _rebuild(_index.lists, [
      for (final x in _index.tasks)
        if (x.id != roll.record) byId[x.id] ?? x,
    ]);
    if (rolls.value == roll) rolls.value = null;
    await _saved();
  }

  /// Redraw (e.g. so a just-ticked task leaves the list).
  void refresh() => notifyListeners();

  Future<void> toggleDone(int id) async {
    final t = _index.task(id);
    if (t == null) return;
    if (!t.isDone && t.repeat != null) {
      final roll = await _roll(t, now);
      rolls.value = roll;
      await _saved();
      return;
    }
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

  /// Deletes a task and its subtasks; returns them for [restore]. With
  /// [trash] (the default) a copy goes to the Trash can.
  Future<List<TaskItem>> deleteTask(int id, {bool trash = true}) async {
    final t = _index.task(id);
    if (t == null) return const [];
    final gone = [t, ..._index.descendantsOf(id)];
    final ids = gone.map((x) => x.id).toSet();
    final fields = _fields.where((f) => ids.contains(f.taskId)).toList();
    if (trash) {
      final files = _files.where((f) => ids.contains(f.taskId)).toList();
      final list = _index.list(t.listId);
      await putInTrash(
        TrashItem(
          key: 'task:${t.id}',
          kind: 'task',
          section: sectionOfTask(t),
          title: t.title.trim().isEmpty ? 'Untitled task' : t.title.trim(),
          detail: [
            ?list?.name,
            if (gone.length > 1)
              '${gone.length - 1} subtask${gone.length == 2 ? '' : 's'}',
          ].join(' · '),
          at: now,
          data: {
            'tasks': [for (final x in gone) x.toRow()],
            'fields': [for (final f in fields) f.toRow()],
            'files': [for (final f in files) f.toRow()],
          },
          files: [for (final f in files) f.path],
        ),
      );
    }
    for (final f in fields) {
      (_trashFields[f.taskId] ??= []).add(f);
    }
    await _repo.deleteFields(fields.map((f) => f.id));
    _fields = _fields.where((f) => !ids.contains(f.taskId)).toList();
    // Their files: rows go (back on Undo); the files stay until next start.
    final files = _files.where((f) => ids.contains(f.taskId)).toList();
    for (final f in files) {
      (_trashFiles[f.taskId!] ??= []).add(f);
    }
    await _repo.deleteAttachments(files.map((f) => f.id));
    _files = _files.where((f) => !ids.contains(f.taskId)).toList();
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
    await dropTrash('task:${tasks.first.id}');
    final saved = await _repo.insertTasks(tasks);
    final back = <TaskField>[];
    for (final t in tasks) {
      for (final f in _trashFields.remove(t.id) ?? const <TaskField>[]) {
        back.add(await _repo.insertField(f));
      }
    }
    _fields = [..._fields, ...back];
    for (final t in tasks) {
      for (final f in _trashFiles.remove(t.id) ?? const <Attachment>[]) {
        _files = [..._files, await _repo.insertAttachment(f.copyWith(id: 0))];
      }
    }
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
      // Sections share their project's color.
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

  /// Puts [parentId]'s lists (null = top level) in the order of [ids].
  Future<void> reorderLists(int? parentId, List<int> ids) async {
    final changed = <TaskList>[];
    for (final (i, id) in ids.indexed) {
      final l = _index.list(id);
      if (l == null || l.parentId != parentId) continue;
      if (l.sortOrder != i) changed.add(l.copyWith(sortOrder: i));
    }
    if (changed.isEmpty) return;
    for (final l in changed) {
      await _repo.updateList(l);
    }
    final byId = {for (final l in changed) l.id: l};
    _rebuild([for (final l in _index.lists) byId[l.id] ?? l], _index.tasks);
    await _saved();
  }

  /// Saves a list. A parent that would make a loop is refused.
  /// Archives (or brings back) a project or list with its sections.
  Future<void> setArchived(int listId, bool archived) async {
    final ids = _index.listAndDescendants(listId);
    final changed = [
      for (final l in _index.lists)
        if (ids.contains(l.id) && l.archived != archived)
          l.copyWith(archived: archived),
    ];
    for (final l in changed) {
      await _repo.updateList(l);
    }
    final byId = {for (final l in changed) l.id: l};
    _rebuild([for (final l in _index.lists) byId[l.id] ?? l], _index.tasks);
    await _saved();
  }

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
  /// With [trash] (the default) a copy goes to the Trash can, files kept.
  Future<void> deleteList(int id, {bool trash = true}) async {
    final listIds = _index.listAndDescendants(id);
    final taskIds = _index.tasks
        .where((t) => listIds.contains(t.listId))
        .map((t) => t.id)
        .toSet();
    final notes = _notes.where((n) => listIds.contains(n.listId)).toList();
    final files = _files
        .where(
          (f) =>
              listIds.contains(f.listId) ||
              (f.taskId != null && taskIds.contains(f.taskId)),
        )
        .toList();
    final l = _index.list(id);
    if (trash && l != null) {
      final lists = [
        for (final x in _index.lists)
          if (listIds.contains(x.id)) x,
      ];
      final tasks = [
        for (final t in _index.tasks)
          if (taskIds.contains(t.id)) t,
      ];
      final goal = pref('goal.$id') == '1';
      await putInTrash(
        TrashItem(
          key: 'list:$id',
          kind: 'list',
          section: lists.any((x) => x.isProject || x.isFolder)
              ? TrashSection.projects
              : TrashSection.tasks,
          title: l.name,
          detail: [
            if (goal)
              'Goal'
            else if (l.isFolder)
              'Hobby'
            else if (l.isProject)
              'Project'
            else
              'List',
            if (tasks.isNotEmpty)
              '${tasks.length} task${tasks.length == 1 ? '' : 's'}',
            if (notes.isNotEmpty)
              '${notes.length} note${notes.length == 1 ? '' : 's'}',
          ].join(' · '),
          at: now,
          data: {
            'goal': goal,
            'lists': [for (final x in lists) x.toRow()],
            'tasks': [for (final t in tasks) t.toRow()],
            'fields': [
              for (final f in _fields)
                if (taskIds.contains(f.taskId)) f.toRow(),
            ],
            'notes': [for (final n in notes) n.toRow()],
            'files': [for (final f in files) f.toRow()],
          },
          files: [
            for (final f in files) f.path,
            for (final n in notes) ...n.rich.files,
          ],
        ),
      );
    }
    await _repo.deleteTasks(taskIds);
    await _repo.deleteFields(
      _fields.where((f) => taskIds.contains(f.taskId)).map((f) => f.id),
    );
    _fields = _fields.where((f) => !taskIds.contains(f.taskId)).toList();
    await _repo.deleteNotes(notes.map((n) => n.id));
    await _repo.deleteAttachments(files.map((f) => f.id));
    await _repo.deleteLists(listIds);
    _notes = _notes.where((n) => !listIds.contains(n.listId)).toList();
    _files = _files.where((f) => !listIds.contains(f.listId)).toList();
    if (files.isNotEmpty && !trash) {
      onFilesRemoved?.call([for (final f in files) f.path]);
    }
    _rebuild(
      _index.lists.where((l) => !listIds.contains(l.id)).toList(),
      _index.tasks.where((t) => !taskIds.contains(t.id)).toList(),
    );
    await _saved();
  }

  // --------------------------------------------------------- task details

  /// A task's details, in order.
  /// Tasks whose details (label or value) contain [query].
  Set<int> tasksWithFieldMatching(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const {};
    return {
      for (final f in _fields)
        if (f.value.toLowerCase().contains(q) ||
            f.label.toLowerCase().contains(q))
          f.taskId,
    };
  }

  List<TaskField> fieldsFor(int taskId) =>
      _fields.where((f) => f.taskId == taskId).toList()..sort(
        (a, b) => a.sortOrder != b.sortOrder
            ? a.sortOrder.compareTo(b.sortOrder)
            : a.id.compareTo(b.id),
      );

  /// Kinds of detail each task has (for the icons on task rows).
  Set<FieldKind> fieldKinds(int taskId) => {
    for (final f in _fields)
      if (f.taskId == taskId) f.kind,
  };

  // ------------------------------------------------- related entries

  /// Linked entries of [ref] that still exist (pref `related`).
  List<String> relatedOf(String ref) => [
    for (final r in linkedTo(parseLinks(pref('related')), ref))
      if (_refExists(r)) r,
  ];

  bool _refExists(String ref) {
    final shop = shopIdOf(ref);
    if (shop != null) {
      return parseShopList(pref('shopping')).any((i) => i.id == shop);
    }
    return switch (parseRef(ref)) {
      ('task', final id) => index.task(id) != null,
      ('list', final id) => index.list(id) != null,
      ('note', final id) => note(id) != null,
      _ => false,
    };
  }

  Future<void> link(String a, String b) => setPref(
    'related',
    encodeLinks(withLink(parseLinks(pref('related')), a, b)),
  );

  Future<void> unlink(String a, String b) => setPref(
    'related',
    encodeLinks(withoutLink(parseLinks(pref('related')), a, b)),
  );

  Future<TaskField> addField(
    int taskId,
    FieldKind kind,
    String value, {
    String label = '',
  }) async {
    final saved = await _repo.insertField(
      TaskField(
        id: 0,
        taskId: taskId,
        kind: kind,
        label: label.trim(),
        value: value.trim(),
        sortOrder: _nextSort(fieldsFor(taskId).map((f) => f.sortOrder)),
      ),
    );
    _fields = [..._fields, saved];
    notifyListeners();
    return saved;
  }

  Future<void> updateField(TaskField f) async {
    await _repo.updateField(f);
    _fields = [for (final x in _fields) x.id == f.id ? f : x];
    notifyListeners();
  }

  Future<void> deleteField(int id) async {
    await _repo.deleteFields([id]);
    _fields = _fields.where((f) => f.id != id).toList();
    notifyListeners();
  }

  // --------------------------------------------------------------- habits

  void _rebuildHabits(List<Habit> habits) =>
      _habits = HabitIndex(habits, _habitLogs);

  Future<Habit> addHabit(Habit draft) async {
    final saved = await _repo.insertHabit(
      draft.copyWith(
        id: 0,
        sortOrder: _nextSort(_habits.habits.map((h) => h.sortOrder)),
      ),
    );
    _rebuildHabits([..._habits.habits, saved]);
    await _saved();
    return saved;
  }

  Future<void> updateHabit(Habit h) async {
    await _repo.updateHabit(h);
    _rebuildHabits([for (final x in _habits.habits) x.id == h.id ? h : x]);
    await _saved();
  }

  Future<void> deleteHabit(int id, {bool trash = true}) async {
    final h = _habits.habit(id);
    if (trash && h != null) {
      final entries = _entries.where((e) => e.habitId == id).toList();
      final logs = _habitLogs.where((l) => l.habitId == id).toList();
      await putInTrash(
        TrashItem(
          key: 'habit:$id',
          kind: 'habit',
          section: TrashSection.habits,
          title: h.name,
          detail: logs.isEmpty
              ? 'No history'
              : '${logs.length} day${logs.length == 1 ? '' : 's'} logged',
          at: now,
          data: {
            'habit': h.toRow(),
            'logs': [for (final l in logs) l.toRow()],
            'entries': [for (final e in entries) e.toRow()],
          },
        ),
      );
    }
    await _repo.deleteHabit(id);
    _entries = _entries.where((e) => e.habitId != id).toList();
    _habitLogs = _habitLogs.where((l) => l.habitId != id).toList();
    _rebuildHabits(_habits.habits.where((h) => h.id != id).toList());
    await _saved();
  }

  /// Sets how much of [habitId] was done on [day] (0 clears it).
  Future<void> setHabitValue(int habitId, DateTime day, double value) async {
    final log = HabitLog(habitId, dayOf(day), value < 0 ? 0 : value);
    await _repo.setHabitLog(log);
    final key = dateKey(day);
    _habitLogs = [
      for (final l in _habitLogs)
        if (!(l.habitId == habitId && dateKey(l.day) == key)) l,
      if (log.value > 0) log,
    ];
    _rebuildHabits(_habits.habits);
    await _saved();
  }

  /// One tap: a check habit flips; an amount habit logs one [Habit.step]
  /// (a glass). Habits with fields open the log sheet instead (UI).
  Future<void> tapHabit(Habit h, DateTime day) {
    if (h.isAmount) return addEntry(h, day, amount: h.step);
    final v = _habits.valueOn(h.id, day);
    return setHabitValue(h.id, day, v >= 1 ? 0 : 1);
  }

  // -------------------------------------------------------------- entries

  /// [habitId]'s entries, newest first; only [day]'s if given.
  List<HabitEntry> entriesFor(int habitId, {DateTime? day}) {
    final key = day == null ? null : dateKey(day);
    return _entries
        .where(
          (e) => e.habitId == habitId && (key == null || dateKey(e.day) == key),
        )
        .toList()
      ..sort((a, b) {
        final d = dateKey(b.day).compareTo(dateKey(a.day));
        return d != 0 ? d : b.at.compareTo(a.at);
      });
  }

  /// Logs a glass, a run, a note…: an amount adds to the day's total; any
  /// entry on a done-or-not habit marks the day done.
  Future<HabitEntry> addEntry(
    Habit h,
    DateTime day, {
    double amount = 0,
    Map<String, Object> values = const {},
    String note = '',
  }) async {
    final saved = await _repo.insertEntry(
      HabitEntry(
        id: 0,
        habitId: h.id,
        day: dayOf(day),
        at: now,
        amount: amount,
        values: values,
        note: note.trim(),
      ),
    );
    _entries = [..._entries, saved];
    final v = _habits.valueOn(h.id, day);
    if (h.isAmount) {
      if (amount != 0) {
        await setHabitValue(h.id, day, v + amount);
        return saved;
      }
    } else if (v < 1) {
      await setHabitValue(h.id, day, 1);
      return saved;
    }
    await _saved();
    return saved;
  }

  /// Puts back an entry [deleteEntry] removed (Undo), at its old time.
  Future<void> restoreEntry(HabitEntry e) async {
    final saved = await _repo.insertEntry(e.copyWith(id: 0));
    _entries = [..._entries, saved];
    final h = _habits.habit(e.habitId);
    if (h != null && h.isAmount && e.amount != 0) {
      final v = _habits.valueOn(h.id, e.day);
      await setHabitValue(h.id, e.day, v + e.amount);
      return;
    }
    if (h != null && !h.isAmount && _habits.valueOn(h.id, e.day) < 1) {
      await setHabitValue(h.id, e.day, 1);
      return;
    }
    await _saved();
  }

  Future<void> updateEntry(HabitEntry old, HabitEntry next) async {
    await _repo.updateEntry(next);
    _entries = [for (final e in _entries) e.id == next.id ? next : e];
    final h = _habits.habit(next.habitId);
    if (h != null && h.isAmount && old.amount != next.amount) {
      final v = _habits.valueOn(h.id, next.day);
      await setHabitValue(h.id, next.day, v - old.amount + next.amount);
      return;
    }
    await _saved();
  }

  /// Removes an entry. Its amount comes off the day's total; a habit with
  /// fields is no longer done once its last entry that day is gone.
  Future<void> deleteEntry(HabitEntry e) async {
    await _repo.deleteEntry(e.id);
    _entries = _entries.where((x) => x.id != e.id).toList();
    final h = _habits.habit(e.habitId);
    if (h != null) {
      final v = _habits.valueOn(h.id, e.day);
      if (h.isAmount && e.amount != 0) {
        await setHabitValue(h.id, e.day, v - e.amount);
        return;
      }
      if (!h.isAmount &&
          h.hasMeasures &&
          entriesFor(h.id, day: e.day).isEmpty) {
        await setHabitValue(h.id, e.day, 0);
        return;
      }
    }
    await _saved();
  }

  /// Undo the last glass: removes [day]'s newest entry that added an
  /// amount, or takes one step off a total typed in by hand.
  Future<void> undoLastAmount(Habit h, DateTime day) async {
    for (final e in entriesFor(h.id, day: day)) {
      if (e.amount > 0) return deleteEntry(e);
    }
    final v = _habits.valueOn(h.id, day);
    if (v > 0) await setHabitValue(h.id, day, v - h.step);
  }

  // ----------------------------------------------------------- categories

  Future<HabitCategory> addCategory(HabitCategory draft) async {
    final saved = await _repo.insertCategory(
      draft.copyWith(
        id: 0,
        sortOrder: _nextSort(_categories.map((c) => c.sortOrder)),
      ),
    );
    _categories = [..._categories, saved];
    notifyListeners();
    return saved;
  }

  Future<void> updateCategory(HabitCategory c) async {
    await _repo.updateCategory(c);
    _categories = [for (final x in _categories) x.id == c.id ? c : x];
    notifyListeners();
  }

  /// Deletes a category; its habits stay, without one.
  Future<void> deleteCategory(int id) async {
    await _repo.deleteCategory(id);
    _categories = _categories.where((c) => c.id != id).toList();
    _rebuildHabits([
      for (final h in _habits.habits)
        h.categoryId == id ? h.copyWith(categoryId: null) : h,
    ]);
    notifyListeners();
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

  /// Deletes a note and returns it, for Undo ([restoreNote]). Its photos
  /// stay until the next start ([noteFiles] tells what's still used).
  Future<ProjectNote?> deleteNote(int id, {bool trash = true}) async {
    final n = note(id);
    if (trash && n != null) {
      await putInTrash(
        TrashItem(
          key: 'note:$id',
          kind: 'note',
          section: n.listId > 0 ? TrashSection.projects : TrashSection.notes,
          title: n.title.trim().isEmpty ? 'Untitled note' : n.title.trim(),
          detail: n.locked
              ? 'Locked note'
              : n.rich.plainText.trim().split('\n').first,
          at: now,
          data: {'note': n.toRow()},
          files: [...n.rich.files],
        ),
      );
    }
    await _repo.deleteNotes([id]);
    _notes = _notes.where((n) => n.id != id).toList();
    notifyListeners();
    return n;
  }

  Future<void> restoreNote(ProjectNote n) async {
    await dropTrash('note:${n.id}');
    final saved = await _repo.insertNote(n);
    _notes = [..._notes.where((x) => x.id != saved.id), saved];
    notifyListeners();
  }

  // ---------------------------------------------------------- Notes tab

  FolderTree get folders => _folders;

  /// Every note, projects' too, pinned first then newest.
  List<ProjectNote> get allNotes => sortNotes(_notes);

  /// Every habit log entry (any habit).
  List<HabitEntry> get allEntries => _entries;

  /// Notes in [folderId] and its subfolders (null = all Notes notes,
  /// projects' included).
  List<ProjectNote> notesIn(int? folderId) {
    if (folderId == null) return allNotes;
    final ids = _folders.withDescendants(folderId);
    return sortNotes(_notes.where((n) => ids.contains(n.folderId)));
  }

  /// Files (photos, drawings, recordings, PDFs) any note still uses.
  Set<String> get noteFiles => {
    for (final n in _notes) ...n.rich.files,
    for (final t in trash) ...t.files,
  };

  Future<ProjectNote> addNotebookNote({int? folderId, int? color}) async {
    final saved = await _repo.insertNote(
      ProjectNote(
        id: 0,
        listId: 0,
        title: '',
        body: '',
        updatedAt: now,
        folderId: folderId,
        color: color,
      ),
    );
    _notes = [..._notes, saved];
    notifyListeners();
    return saved;
  }

  Future<NoteFolder> addFolder(
    String name, {
    required int color,
    int? parentId,
  }) async {
    final saved = await _repo.insertFolder(
      NoteFolder(
        id: 0,
        name: name,
        color: color,
        parentId: parentId,
        sortOrder: _nextSort(
          _folders.childrenOf(parentId).map((f) => f.sortOrder),
        ),
      ),
    );
    _folders = FolderTree([..._folders.folders, saved]);
    notifyListeners();
    return saved;
  }

  Future<void> updateFolder(NoteFolder f) async {
    // A folder can't go inside itself.
    if (f.parentId != null &&
        _folders.withDescendants(f.id).contains(f.parentId)) {
      return;
    }
    await _repo.updateFolders([f]);
    _folders = FolderTree([
      for (final x in _folders.folders) x.id == f.id ? f : x,
    ]);
    notifyListeners();
  }

  /// Deletes a folder and its subfolders. Their notes are kept: they move
  /// up to the deleted folder's parent (or no folder). Returns how many
  /// notes moved.
  Future<int> deleteFolder(int id) async {
    final f = _folders.folder(id);
    if (f == null) return 0;
    final gone = _folders.withDescendants(id);
    final moved = [
      for (final n in _notes)
        if (gone.contains(n.folderId)) n.copyWith(folderId: f.parentId),
    ];
    for (final n in moved) {
      await _repo.updateNote(n);
    }
    await _repo.deleteFolders(gone);
    final byId = {for (final n in moved) n.id: n};
    _notes = [for (final n in _notes) byId[n.id] ?? n];
    _folders = FolderTree(
      _folders.folders.where((x) => !gone.contains(x.id)).toList(),
    );
    notifyListeners();
    return moved.length;
  }

  // ---------------------------------------------------------------- files

  /// A project's files, newest first: its own, and those on its tasks
  /// (wherever the task is now: a section, or moved in later).
  List<Attachment> filesFor(int listId) {
    final ids = _index.listAndDescendants(listId);
    return _files.where((f) {
      if (f.taskId == null) return f.listId == listId;
      return ids.contains(_index.task(f.taskId!)?.listId);
    }).toList()..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  }

  /// Files on one task, oldest first (as added).
  List<Attachment> filesForTask(int taskId) =>
      _files.where((f) => f.taskId == taskId).toList()
        ..sort((a, b) => a.addedAt.compareTo(b.addedAt));

  /// Every attachment file still in use (the rest are tidied at start).
  Set<String> get attachmentFiles => {
    for (final f in _files) f.path,
    for (final fs in _trashFiles.values)
      for (final f in fs) f.path,
    for (final t in trash) ...t.files,
  };

  // ------------------------------------------------------------ trash can

  /// Deleted things, newest first (pref `trash_bin`). Finished things
  /// (done tasks, archived projects…) aren't stored: the Trash can lists
  /// them from where they are.
  List<TrashItem> get trash => parseTrash(pref('trash_bin'));

  Future<void> _saveTrash(List<TrashItem> l) =>
      setPref('trash_bin', encodeTrash(l));

  Future<void> putInTrash(TrashItem t) async {
    final l = trash..removeWhere((x) => x.key == t.key);
    await _saveTrash([t, ...l]);
  }

  /// Takes [key] off the trash list (it was put back another way).
  Future<void> dropTrash(String key) async {
    final l = trash;
    if (!l.any((x) => x.key == key)) return;
    await _saveTrash([
      for (final x in l)
        if (x.key != key) x,
    ]);
  }

  /// Deletes [keys] for good: off the list, their files removed.
  Future<void> purgeTrash(Iterable<String> keys) async {
    final gone = keys.toSet();
    final l = trash;
    final files = [
      for (final x in l)
        if (gone.contains(x.key)) ...x.files,
    ];
    await _saveTrash([
      for (final x in l)
        if (!gone.contains(x.key)) x,
    ]);
    if (files.isNotEmpty) onFilesRemoved?.call(files);
  }

  Future<void> _expireTrash() async {
    final old = expiredTrash(trash, now);
    if (old.isNotEmpty) await purgeTrash(old.map((x) => x.key));
  }

  /// Which part of the app a task belongs to.
  TrashSection sectionOfTask(TaskItem t) {
    if ('${t.listId}' == pref('appt_list')) return TrashSection.appointments;
    for (final id in _index.listPath(t.listId).map((l) => l.id)) {
      final l = _index.list(id);
      if (l != null && (l.isProject || l.isFolder)) {
        return TrashSection.projects;
      }
    }
    return TrashSection.tasks;
  }

  /// Puts a trashed task, list, note or habit back (new ids; a list or
  /// parent that's gone since is left out). False for other kinds, which
  /// their own stores restore (plants, shopping, packages).
  Future<bool> restoreTrash(TrashItem t) async {
    List<Map<String, Object?>> rows(String k) => [
      for (final r in (t.data[k] as List?) ?? const [])
        Map<String, Object?>.from(r as Map),
    ];
    switch (t.kind) {
      case 'task':
        await _restoreTasks(rows('tasks'), rows('fields'), rows('files'), {});
      case 'list':
        final ids = <int, int>{};
        // Parents first.
        final pending = rows('lists');
        final known = {for (final l in _index.lists) l.id};
        var guard = pending.length + 1;
        while (pending.isNotEmpty && guard-- > 0) {
          for (final r in pending.toList()) {
            final parent = r['parent_id'] as int?;
            if (parent != null &&
                !ids.containsKey(parent) &&
                pending.any((x) => x['id'] == parent)) {
              continue;
            }
            pending.remove(r);
            final old = r['id']! as int;
            final row = {
              ...r,
              'id': 0,
              'parent_id': parent == null
                  ? null
                  : ids[parent] ?? (known.contains(parent) ? parent : null),
            };
            final saved = await _repo.insertList(TaskList.fromRow(row));
            ids[old] = saved.id;
            _rebuild([..._index.lists, saved], _index.tasks);
          }
        }
        final top = rows('lists').firstOrNull?['id'] as int?;
        if (t.data['goal'] == true && top != null && ids[top] != null) {
          await setPref('goal.${ids[top]}', '1');
        }
        final tasks = [
          for (final r in rows('tasks')) {...r, 'list_id': ids[r['list_id']]},
        ];
        final files = [
          for (final r in rows('files'))
            {...r, 'list_id': ids[r['list_id']] ?? r['list_id']},
        ];
        await _restoreTasks(tasks, rows('fields'), files, ids);
        for (final r in rows('notes')) {
          final saved = await _repo.insertNote(
            ProjectNote.fromRow({
              ...r,
              'id': 0,
              'list_id': ids[r['list_id']] ?? 0,
            }),
          );
          _notes = [..._notes, saved];
        }
      case 'note':
        final r = Map<String, Object?>.from(t.data['note']! as Map);
        final folder = r['folder_id'] as int?;
        final saved = await _repo.insertNote(
          ProjectNote.fromRow({
            ...r,
            'id': 0,
            'list_id': _index.list(r['list_id'] as int?) == null
                ? 0
                : r['list_id'],
            'folder_id': folder != null && _folders.folder(folder) != null
                ? folder
                : null,
          }),
        );
        _notes = [..._notes, saved];
      case 'habit':
        final r = Map<String, Object?>.from(t.data['habit']! as Map);
        final cat = r['category_id'] as int?;
        final saved = await _repo.insertHabit(
          Habit.fromRow({
            ...r,
            'id': 0,
            'category_id': cat != null && _categories.any((c) => c.id == cat)
                ? cat
                : null,
          }),
        );
        for (final l in rows('logs')) {
          final log = HabitLog.fromRow({...l, 'habit_id': saved.id});
          await _repo.setHabitLog(log);
          _habitLogs = [..._habitLogs, log];
        }
        for (final e in rows('entries')) {
          _entries = [
            ..._entries,
            await _repo.insertEntry(
              HabitEntry.fromRow({...e, 'id': 0, 'habit_id': saved.id}),
            ),
          ];
        }
        _rebuildHabits([..._habits.habits, saved]);
      default:
        return false;
    }
    await dropTrash(t.key);
    await _saved();
    return true;
  }

  /// Inserts task rows (parents first) with new ids, then their fields
  /// and files. A list that's gone since → the task goes to the Inbox.
  Future<void> _restoreTasks(
    List<Map<String, Object?>> tasks,
    List<Map<String, Object?>> fields,
    List<Map<String, Object?>> files,
    Map<int, int> listIds,
  ) async {
    final ids = <int, int>{};
    final pending = [...tasks];
    var guard = pending.length + 1;
    while (pending.isNotEmpty && guard-- > 0) {
      for (final r in pending.toList()) {
        final parent = r['parent_id'] as int?;
        if (parent != null &&
            !ids.containsKey(parent) &&
            pending.any((x) => x['id'] == parent)) {
          continue;
        }
        pending.remove(r);
        final list = r['list_id'] as int?;
        final row = {
          ...r,
          'id': 0,
          'list_id': list != null && _index.list(list) != null ? list : null,
          'parent_id': parent == null
              ? null
              : ids[parent] ?? (_index.task(parent) != null ? parent : null),
        };
        final saved = (await _repo.insertTasks([TaskItem.fromRow(row)])).single;
        ids[r['id']! as int] = saved.id;
        _rebuild(_index.lists, [..._index.tasks, saved]);
      }
    }
    for (final f in fields) {
      final task = ids[f['task_id']];
      if (task == null) continue;
      _fields = [
        ..._fields,
        await _repo.insertField(
          TaskField.fromRow({...f, 'id': 0, 'task_id': task}),
        ),
      ];
    }
    for (final f in files) {
      final task = f['task_id'] as int?;
      final list = f['list_id'] as int?;
      if (task != null && ids[task] == null) continue;
      _files = [
        ..._files,
        await _repo.insertAttachment(
          Attachment.fromRow({
            ...f,
            'id': 0,
            'task_id': task == null ? null : ids[task],
            'list_id': list != null && _index.list(list) != null ? list : 0,
          }),
        ),
      ];
    }
  }

  /// Records a file already copied into the app's storage.
  Future<Attachment> addAttachment({
    required int listId,
    int? taskId,
    required String name,
    required String path,
    required int size,
  }) async {
    final saved = await _repo.insertAttachment(
      Attachment(
        id: 0,
        listId: listId,
        taskId: taskId,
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

  // ---------------------------------------------------------------- focus

  List<FocusSession> get focusSessions => _focus;

  /// Records [minutes] of focus (on [taskId], if any) that began at
  /// [startedAt]. Under a minute isn't kept.
  Future<FocusSession?> addFocus({
    required DateTime startedAt,
    required int minutes,
    int? taskId,
  }) async {
    if (minutes < 1) return null;
    final saved = await _repo.insertFocus(
      FocusSession(
        id: 0,
        taskId: taskId,
        listId: taskId == null ? null : _index.task(taskId)?.listId,
        startedAt: startedAt,
        minutes: minutes,
      ),
    );
    _focus = [..._focus, saved];
    notifyListeners();
    return saved;
  }

  /// Minutes focused on a task (its subtasks too).
  int focusOnTask(int taskId) {
    final ids = {taskId, for (final d in _index.descendantsOf(taskId)) d.id};
    return _focus
        .where((f) => ids.contains(f.taskId))
        .fold(0, (a, f) => a + f.minutes);
  }

  /// Minutes focused in a project or list (its sections and sub-lists).
  int focusOnList(int listId) {
    final ids = _index.listAndDescendants(listId);
    return _focus
        .where((f) => ids.contains(f.listId))
        .fold(0, (a, f) => a + f.minutes);
  }

  /// Minutes focused on [day].
  int focusOnDay(DateTime day) => _focus
      .where((f) => daysBetween(day, f.startedAt) == 0)
      .fold(0, (a, f) => a + f.minutes);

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

/// What carries one tag.
class TagHits {
  const TagHits({
    this.tasks = const [],
    this.habits = const [],
    this.entries = const [],
    this.notes = const [],
    this.tools = const [],
    this.lists = const [],
  });

  /// Projects and lists.
  final List<TaskList> lists;

  /// Plants, shopping items, packages.
  final List<ToolThing> tools;

  final List<TaskItem> tasks;
  final List<Habit> habits;
  final List<HabitEntry> entries;
  final List<ProjectNote> notes;

  bool get isEmpty =>
      tasks.isEmpty &&
      habits.isEmpty &&
      entries.isEmpty &&
      notes.isEmpty &&
      lists.isEmpty &&
      tools.isEmpty;
}

/// Soft colors tags start with (each tag gets one from its name).
const tagPalette = <int>[
  0xFF5B8DB8,
  0xFF5FB3B3,
  0xFF8C7FC9,
  0xFFC98FB5,
  0xFFD9967A,
  0xFFCCAA5E,
  0xFF7DB38A,
  0xFF6E8B9E,
  0xFFB4766E,
  0xFF4F8FA8,
];

/// A repeating task that was ticked and came back.
class RepeatRoll {
  const RepeatRoll({
    required this.before,
    required this.record,
    required this.next,
    required this.title,
  });

  /// The task and its subtasks as they were (open).
  final List<TaskItem> before;

  /// Id of the done copy kept as the record.
  final int record;
  final DateTime next;
  final String title;
}

enum ToolKind { plant, shopping, package }

/// A plant, shopping item or package, as text.
class ToolThing {
  const ToolThing({
    required this.kind,
    required this.id,
    required this.title,
    required this.text,
  });
  final ToolKind kind;
  final String id;
  final String title;
  final String text;

  String get kindLabel => switch (kind) {
    ToolKind.plant => 'Plant',
    ToolKind.shopping => 'Shopping',
    ToolKind.package => 'Package',
  };
}
