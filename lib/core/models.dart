/// Plain data classes. Pure Dart: no Flutter imports.
library;

import 'dates.dart';

const Object _keep = Object();

/// A category. Lists nest: a list with a [parentId] is a sub-list.
class TaskList {
  const TaskList({
    required this.id,
    required this.name,
    required this.color,
    this.parentId,
    this.sortOrder = 0,
  });

  final int id;
  final String name;

  /// ARGB colour value.
  final int color;
  final int? parentId;
  final int sortOrder;

  TaskList copyWith({
    int? id,
    String? name,
    int? color,
    Object? parentId = _keep,
    int? sortOrder,
  }) =>
      TaskList(
        id: id ?? this.id,
        name: name ?? this.name,
        color: color ?? this.color,
        parentId: identical(parentId, _keep) ? this.parentId : parentId as int?,
        sortOrder: sortOrder ?? this.sortOrder,
      );

  Map<String, Object?> toRow() => {
        if (id != 0) 'id': id,
        'name': name,
        'color': color,
        'parent_id': parentId,
        'sort_order': sortOrder,
      };

  static TaskList fromRow(Map<String, Object?> r) => TaskList(
        id: r['id']! as int,
        name: r['name']! as String,
        color: r['color']! as int,
        parentId: r['parent_id'] as int?,
        sortOrder: (r['sort_order'] as int?) ?? 0,
      );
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
  });

  final int id;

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

  bool get isDone => completedAt != null;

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
  }) =>
      TaskItem(
        id: id ?? this.id,
        listId: identical(listId, _keep) ? this.listId : listId as int?,
        parentId: identical(parentId, _keep) ? this.parentId : parentId as int?,
        title: title ?? this.title,
        note: note ?? this.note,
        due: identical(due, _keep) ? this.due : due as DateTime?,
        dueMinutes:
            identical(dueMinutes, _keep) ? this.dueMinutes : dueMinutes as int?,
        priority: priority ?? this.priority,
        completedAt: identical(completedAt, _keep)
            ? this.completedAt
            : completedAt as DateTime?,
        createdAt: createdAt ?? this.createdAt,
        sortOrder: sortOrder ?? this.sortOrder,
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
      completedAt:
          done == null ? null : DateTime.fromMillisecondsSinceEpoch(done),
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
      sortOrder: (r['sort_order'] as int?) ?? 0,
    );
  }
}
