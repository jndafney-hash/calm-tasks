/// Plain data classes. Pure Dart: no Flutter imports.
library;

import 'dates.dart';
import 'repeat.dart';

export 'repeat.dart';

const Object _keep = Object();

/// What a [TaskList] is. Stored as its index: only append.
enum ListKind {
  /// A plain list of tasks.
  list,

  /// A container for other lists / projects (it may hold tasks too).
  folder,

  /// Ongoing work: sections, notes and files.
  project,

  /// A heading inside a project ("Tests to run"); its parent is the project.
  section,
}

/// A category. Lists nest: a list with a [parentId] is a sub-list.
class TaskList {
  const TaskList({
    required this.id,
    required this.name,
    required this.color,
    this.parentId,
    this.sortOrder = 0,
    this.kind = ListKind.list,
    this.archived = false,
  });

  final int id;
  final String name;

  /// Put away (finished project): hidden from Today, the calendar and the
  /// Lists screen, kept under Archived.
  final bool archived;

  /// ARGB color value.
  final int color;
  final int? parentId;
  final int sortOrder;
  final ListKind kind;

  bool get isProject => kind == ListKind.project;
  bool get isSection => kind == ListKind.section;
  bool get isFolder => kind == ListKind.folder;

  TaskList copyWith({
    int? id,
    String? name,
    int? color,
    Object? parentId = _keep,
    int? sortOrder,
    ListKind? kind,
    bool? archived,
  }) => TaskList(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    parentId: identical(parentId, _keep) ? this.parentId : parentId as int?,
    sortOrder: sortOrder ?? this.sortOrder,
    kind: kind ?? this.kind,
    archived: archived ?? this.archived,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'archived': archived ? 1 : 0,
    'name': name,
    'color': color,
    'parent_id': parentId,
    'sort_order': sortOrder,
    'kind': kind.index,
  };

  static TaskList fromRow(Map<String, Object?> r) {
    final k = (r['kind'] as int?) ?? 0;
    return TaskList(
      id: r['id']! as int,
      name: r['name']! as String,
      color: r['color']! as int,
      parentId: r['parent_id'] as int?,
      sortOrder: (r['sort_order'] as int?) ?? 0,
      kind: ListKind.values[k.clamp(0, ListKind.values.length - 1)],
      archived: (r['archived'] as int?) == 1,
    );
  }
}

/// A note. [listId] > 0: it belongs to that project; 0: a Notes note,
/// in [folderId] (null = no folder). [body] is the plain text (search,
/// tags, previews); [content] the rich text as Quill delta JSON ('' = just
/// [body]). [color] tints the card (null = plain).
class ProjectNote {
  const ProjectNote({
    required this.id,
    required this.listId,
    required this.title,
    required this.body,
    required this.updatedAt,
    this.pinned = false,
    this.folderId,
    this.content = '',
    this.color,
    this.locked = false,
  });

  final int id;
  final int listId;
  final String title;
  final String body;
  final bool pinned;
  final DateTime updatedAt;
  final int? folderId;
  final String content;
  final int? color;

  /// Opens only after fingerprint, face or the phone's screen lock; its
  /// words stay out of cards and search.
  final bool locked;

  bool get inProject => listId > 0;

  ProjectNote copyWith({
    int? id,
    int? listId,
    String? title,
    String? body,
    bool? pinned,
    DateTime? updatedAt,
    Object? folderId = _keepNote,
    String? content,
    Object? color = _keepNote,
    bool? locked,
  }) => ProjectNote(
    id: id ?? this.id,
    listId: listId ?? this.listId,
    title: title ?? this.title,
    body: body ?? this.body,
    pinned: pinned ?? this.pinned,
    updatedAt: updatedAt ?? this.updatedAt,
    folderId: identical(folderId, _keepNote) ? this.folderId : folderId as int?,
    content: content ?? this.content,
    color: identical(color, _keepNote) ? this.color : color as int?,
    locked: locked ?? this.locked,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'list_id': listId,
    'title': title,
    'body': body,
    'pinned': pinned ? 1 : 0,
    'updated_at': updatedAt.millisecondsSinceEpoch,
    'folder_id': folderId,
    'content': content,
    'color': color,
    'locked': locked ? 1 : 0,
  };

  static ProjectNote fromRow(Map<String, Object?> r) => ProjectNote(
    id: r['id']! as int,
    listId: r['list_id']! as int,
    title: (r['title'] as String?) ?? '',
    body: (r['body'] as String?) ?? '',
    pinned: (r['pinned'] as int?) == 1,
    updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at']! as int),
    folderId: r['folder_id'] as int?,
    content: (r['content'] as String?) ?? '',
    color: r['color'] as int?,
    locked: (r['locked'] as int?) == 1,
  );
}

const _keepNote = Object();

/// A file attached to a project. [path] is the app's own copy.
class Attachment {
  const Attachment({
    required this.id,
    required this.listId,
    required this.name,
    required this.path,
    required this.size,
    required this.addedAt,
    this.taskId,
  });

  final int id;

  /// The project / list (0 = Inbox, for a file on an Inbox task).
  final int listId;

  /// Set for a file on one task (shown on the task, and in its project's
  /// Files with the task's name).
  final int? taskId;
  final String name;
  final String path;
  final int size;
  final DateTime addedAt;

  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  bool get isImage => const {
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'heic',
    'bmp',
  }.contains(extension);

  Attachment copyWith({int? id, int? listId}) => Attachment(
    id: id ?? this.id,
    listId: listId ?? this.listId,
    taskId: taskId,
    name: name,
    path: path,
    size: size,
    addedAt: addedAt,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'list_id': listId,
    'task_id': taskId,
    'name': name,
    'path': path,
    'size': size,
    'added_at': addedAt.millisecondsSinceEpoch,
  };

  static Attachment fromRow(Map<String, Object?> r) => Attachment(
    id: r['id']! as int,
    listId: r['list_id']! as int,
    taskId: r['task_id'] as int?,
    name: r['name']! as String,
    path: r['path']! as String,
    size: (r['size'] as int?) ?? 0,
    addedAt: DateTime.fromMillisecondsSinceEpoch(r['added_at']! as int),
  );
}

/// "2.4 MB".
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var v = bytes / 1024;
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v < 10 ? v.toStringAsFixed(1) : v.round()} ${units[i]}';
}

/// Priority, lowest to highest.
enum Priority { none, low, medium, high }

/// A task. A task with a [parentId] is a subtask; subtasks nest to any depth.
class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    required this.createdAt,
    this.listId,
    this.parentId,
    this.note = '',
    this.due,
    this.dueMinutes,
    this.priority = Priority.none,
    this.completedAt,
    this.sortOrder = 0,
    this.reminder,
    this.moreReminders = const [],
    this.repeat,
  });

  final int id;

  /// How the task comes back once done (null = once).
  final Repeat? repeat;

  /// Null = Inbox.
  final int? listId;
  final int? parentId;
  final String title;
  final String note;

  /// Due day (local date, time part zero). Null = someday.
  final DateTime? due;

  /// Minutes after midnight, only meaningful with [due].
  final int? dueMinutes;
  final Priority priority;
  final DateTime? completedAt;
  final DateTime createdAt;
  final int sortOrder;

  /// Minutes before the due time to notify; null = no reminder. A task with
  /// a date but no time counts as due at [defaultReminderMinutes].
  final int? reminder;

  /// Further reminders besides [reminder] (minutes before, too).
  final List<int> moreReminders;

  /// Every reminder, earliest first; empty if none.
  List<int> get reminders => reminder == null
      ? const []
      : normalizeReminders([reminder!, ...moreReminders]);

  /// Sets all reminders at once (empty = none).
  TaskItem withReminders(Iterable<int> minutes) {
    final l = normalizeReminders(minutes);
    return copyWith(
      reminder: l.isEmpty ? null : l.first,
      moreReminders: l.length > 1 ? l.sublist(1) : const <int>[],
    );
  }

  bool get isDone => completedAt != null;

  /// When the reminder fires (null if none). Mirrored in ReminderScheduler.kt.
  DateTime? get reminderAt {
    final d = due;
    final r = reminder;
    if (d == null || r == null) return null;
    final m = (dueMinutes ?? defaultReminderMinutes) - r;
    return DateTime(d.year, d.month, d.day, 0, m);
  }

  TaskItem copyWith({
    int? id,
    Object? listId = _keep,
    Object? parentId = _keep,
    String? title,
    String? note,
    Object? due = _keep,
    Object? dueMinutes = _keep,
    Priority? priority,
    Object? completedAt = _keep,
    DateTime? createdAt,
    int? sortOrder,
    Object? reminder = _keep,
    List<int>? moreReminders,
    Object? repeat = _keep,
  }) => TaskItem(
    id: id ?? this.id,
    listId: identical(listId, _keep) ? this.listId : listId as int?,
    parentId: identical(parentId, _keep) ? this.parentId : parentId as int?,
    title: title ?? this.title,
    note: note ?? this.note,
    due: identical(due, _keep) ? this.due : due as DateTime?,
    dueMinutes: identical(dueMinutes, _keep)
        ? this.dueMinutes
        : dueMinutes as int?,
    priority: priority ?? this.priority,
    completedAt: identical(completedAt, _keep)
        ? this.completedAt
        : completedAt as DateTime?,
    createdAt: createdAt ?? this.createdAt,
    sortOrder: sortOrder ?? this.sortOrder,
    reminder: identical(reminder, _keep) ? this.reminder : reminder as int?,
    moreReminders: moreReminders ?? this.moreReminders,
    repeat: identical(repeat, _keep) ? this.repeat : repeat as Repeat?,
  );

  /// Row for the `tasks` table. The Android widget reads the same columns
  /// (see WidgetDb.kt): keep them in step.
  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'list_id': listId,
    'parent_id': parentId,
    'title': title,
    'note': note,
    'due_date': due == null ? null : dateKey(due!),
    'due_minutes': due == null ? null : dueMinutes,
    'priority': priority.index,
    'completed_at': completedAt?.millisecondsSinceEpoch,
    'created_at': createdAt.millisecondsSinceEpoch,
    'sort_order': sortOrder,
    'reminder': due == null ? null : reminder,
    'more_reminders': due == null || reminder == null || moreReminders.isEmpty
        ? null
        : moreReminders.join(','),
    'repeat': repeat?.encode(),
  };

  static TaskItem fromRow(Map<String, Object?> r) {
    final p = (r['priority'] as int?) ?? 0;
    final done = r['completed_at'] as int?;
    final dueText = r['due_date'] as String?;
    return TaskItem(
      id: r['id']! as int,
      listId: r['list_id'] as int?,
      parentId: r['parent_id'] as int?,
      title: r['title']! as String,
      note: (r['note'] as String?) ?? '',
      due: dueText == null ? null : parseDateKey(dueText),
      dueMinutes: r['due_minutes'] as int?,
      priority: Priority.values[p.clamp(0, Priority.values.length - 1)],
      completedAt: done == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(done),
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      sortOrder: (r['sort_order'] as int?) ?? 0,
      reminder: r['reminder'] as int?,
      moreReminders: [
        for (final p in ((r['more_reminders'] as String?) ?? '').split(','))
          ?int.tryParse(p.trim()),
      ],
      repeat: Repeat.decode(r['repeat'] as String?),
    );
  }
}

/// A task with a date but no time is reminded about at 9:00.
const defaultReminderMinutes = 9 * 60;

/// Reminder choices, minutes before.
const reminderChoices = <int>[0, 10, 30, 60, 120, 1440, 2880, 10080];

/// Unique, earliest-firing first (most minutes before first).
List<int> normalizeReminders(Iterable<int> minutes) => ({
  for (final m in minutes)
    if (m >= 0) m,
}.toList()..sort((a, b) => b.compareTo(a)));

String reminderLabel(int? minutes, {bool timed = true}) => switch (minutes) {
  null => 'No reminder',
  0 => timed ? 'At time of task' : 'On the day, 9:00 AM',
  60 => '1 hour before',
  1440 => '1 day before',
  10080 => '1 week before',
  final m when m % 1440 == 0 => '${m ~/ 1440} days before',
  final m when m % 60 == 0 => '${m ~/ 60} hours before',
  final m => '$m min before',
};

/// "1 day before + 2 more" for a pill or card.
String remindersLabel(List<int> minutes, {bool timed = true}) =>
    switch (minutes.length) {
      0 => 'No reminder',
      1 => reminderLabel(minutes.first, timed: timed),
      final n =>
        '${reminderLabel(minutes.first, timed: timed)} + ${n - 1} more',
    };
