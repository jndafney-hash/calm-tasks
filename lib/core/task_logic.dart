/// Grouping, ordering and tree helpers over an in-memory task set.
/// Pure Dart, fully unit-tested.
library;

import 'dates.dart';
import 'models.dart';

/// Home screen sections, in display order (like Any.do).
/// A list or project at a glance (Projects mode on Today).
class ListSummary {
  const ListSummary({
    required this.list,
    required this.open,
    required this.done,
    required this.overdue,
    required this.dueSoon,
    required this.next,
  });

  /// null = Inbox.
  final TaskList? list;
  final int open;
  final int done;
  final int overdue;

  /// Due today or within a week (not overdue).
  final int dueSoon;

  /// The first open task, in Today's order.
  final TaskItem? next;

  double get progress => open + done == 0 ? 0 : done / (open + done);
}

enum Bucket { overdue, today, tomorrow, upcoming, someday }

extension BucketLabel on Bucket {
  String get label => switch (this) {
    Bucket.overdue => 'Overdue',
    Bucket.today => 'Today',
    Bucket.tomorrow => 'Tomorrow',
    Bucket.upcoming => 'Upcoming',
    Bucket.someday => 'Backlog',
  };
}

/// Undated tasks grouped by where they live: a project section's tasks
/// go with the project. Groups follow the Lists order; tasks with no list
/// (Inbox) come last, under null.
List<(TaskList?, List<TaskItem>)> groupByHome(
  TaskIndex index,
  List<TaskItem> tasks,
) {
  TaskList? home(TaskItem t) {
    var l = index.list(t.listId);
    if (l != null && l.isSection) l = index.list(l.parentId) ?? l;
    return l;
  }

  final by = <int?, List<TaskItem>>{};
  for (final t in tasks) {
    (by[home(t)?.id] ??= []).add(t);
  }
  return [
    for (final (l, _) in index.listTree())
      if (by[l.id] case final ts?) (l, ts),
    if (by[null] case final ts?) (null, ts),
  ];
}

Bucket bucketFor(TaskItem t, DateTime now) {
  final due = t.due;
  if (due == null) return Bucket.someday;
  final diff = daysBetween(now, due);
  if (diff < 0) {
    // Finished late today: show it with today's, not as overdue.
    return t.isDone ? Bucket.today : Bucket.overdue;
  }
  if (diff == 0) return Bucket.today;
  if (diff == 1) return Bucket.tomorrow;
  return Bucket.upcoming;
}

/// Open tasks first; then by date, time (untimed last), priority, order.
int compareTasks(TaskItem a, TaskItem b) {
  if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
  final ad = a.due, bd = b.due;
  if (ad != null && bd != null) {
    final c = ad.compareTo(bd);
    if (c != 0) return c;
  } else if (ad != null || bd != null) {
    return ad != null ? -1 : 1;
  }
  final am = a.dueMinutes, bm = b.dueMinutes;
  if (am != bm) {
    if (am == null) return 1;
    if (bm == null) return -1;
    return am.compareTo(bm);
  }
  final p = b.priority.index.compareTo(a.priority.index);
  if (p != 0) return p;
  final s = a.sortOrder.compareTo(b.sortOrder);
  if (s != 0) return s;
  return a.id.compareTo(b.id);
}

/// A ticked task stays just long enough for its check to pop, then
/// leaves the list (it's in Trash › Finished). The tick's animation
/// ending asks for the redraw that hides it (build 155).
const doneLinger = Duration(milliseconds: 400);

/// Whether a finished task should still be shown: only while its check
/// animation plays.
bool visibleDone(TaskItem t, DateTime now) =>
    !t.isDone || now.difference(t.completedAt!) < doneLinger;

class TaskIndex {
  TaskIndex(this.lists, this.tasks) {
    for (final t in tasks) {
      _byId[t.id] = t;
      (_children[t.parentId] ??= []).add(t);
    }
    for (final l in lists) {
      _listById[l.id] = l;
      (_subLists[l.parentId] ??= []).add(l);
    }
    for (final c in _children.values) {
      c.sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        return s != 0 ? s : a.id.compareTo(b.id);
      });
    }
    for (final c in _subLists.values) {
      c.sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        return s != 0 ? s : a.id.compareTo(b.id);
      });
    }
  }

  final List<TaskList> lists;
  final List<TaskItem> tasks;
  final _byId = <int, TaskItem>{};
  final _children = <int?, List<TaskItem>>{};
  final _listById = <int, TaskList>{};
  final _subLists = <int?, List<TaskList>>{};

  TaskItem? task(int id) => _byId[id];
  TaskList? list(int? id) => id == null ? null : _listById[id];

  /// Direct subtasks, in order.
  List<TaskItem> childrenOf(int taskId) => _children[taskId] ?? const [];

  /// Top-level tasks.
  List<TaskItem> get roots => _children[null] ?? const [];

  /// In an archived project (or list): kept, but out of Today, the
  /// calendar and the widgets. Archiving marks the sections too.
  bool isArchived(TaskItem t) => list(t.listId)?.archived ?? false;

  /// Top-level tasks not put away in an archived project.
  Iterable<TaskItem> get _activeRoots => roots.where((t) => !isArchived(t));

  /// Every subtask below [taskId], depth first.
  List<TaskItem> descendantsOf(int taskId) {
    final out = <TaskItem>[];
    void walk(int id) {
      for (final c in childrenOf(id)) {
        out.add(c);
        walk(c.id);
      }
    }

    walk(taskId);
    return out;
  }

  /// Parents from the top down to (not including) [taskId].
  List<TaskItem> ancestorsOf(int taskId) {
    final out = <TaskItem>[];
    var cur = task(taskId)?.parentId;
    while (cur != null) {
      final t = task(cur);
      if (t == null || out.contains(t)) break;
      out.insert(0, t);
      cur = t.parentId;
    }
    return out;
  }

  /// (done, total) over direct subtasks.
  (int, int) progress(int taskId) {
    final c = childrenOf(taskId);
    return (c.where((t) => t.isDone).length, c.length);
  }

  /// Sub-lists of [parentId] (null = top level), in order.
  List<TaskList> subLists(int? parentId) => _subLists[parentId] ?? const [];

  /// [listId] and every list nested inside it.
  Set<int> listAndDescendants(int listId) {
    final out = <int>{listId};
    void walk(int id) {
      for (final l in subLists(id)) {
        if (out.add(l.id)) walk(l.id);
      }
    }

    walk(listId);
    return out;
  }

  /// "Personal › Home" style path.
  List<TaskList> listPath(int? listId) {
    final out = <TaskList>[];
    var cur = list(listId);
    while (cur != null && !out.contains(cur)) {
      out.insert(0, cur);
      cur = list(cur.parentId);
    }
    return out;
  }

  /// Depth-first list tree: (list, depth). Project sections only with
  /// [sections].
  List<(TaskList, int)> listTree({
    bool sections = false,
    bool archived = false,
  }) {
    final out = <(TaskList, int)>[];
    final seen = <int>{};
    void walk(int? parent, int depth) {
      for (final l in subLists(parent)) {
        if (!sections && l.isSection) continue;
        if (!archived && l.archived) continue;
        if (!seen.add(l.id)) continue;
        out.add((l, depth));
        walk(l.id, depth + 1);
      }
    }

    walk(null, 0);
    return out;
  }

  /// Archived projects and lists (the top of each archived branch).
  List<TaskList> get archivedLists => [
    for (final l in lists)
      if (l.archived && !(list(l.parentId)?.archived ?? false)) l,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// A project's sections, in order.
  List<TaskList> sectionsOf(int projectId) =>
      subLists(projectId).where((l) => l.isSection).toList();

  /// Lists inside [parentId] that aren't project sections.
  List<TaskList> childLists(int? parentId) =>
      subLists(parentId).where((l) => !l.isSection).toList();

  /// The project [listId] is, or sits in (via its sections), if any.
  TaskList? projectOf(int? listId) {
    for (final l in listPath(listId).reversed) {
      if (l.isProject) return l;
    }
    return null;
  }

  /// (done, total) over a list's top-level tasks, sub-lists included.
  (int, int) listProgress(int listId) {
    final ids = listAndDescendants(listId);
    final mine = roots.where((t) => ids.contains(t.listId));
    return (mine.where((t) => t.isDone).length, mine.length);
  }

  /// Open top-level tasks in [listId] and its sub-lists.
  int openCount(int? listId) {
    final ids = listId == null ? null : listAndDescendants(listId);
    return roots
        .where((t) => !t.isDone)
        .where((t) => ids == null ? t.listId == null : ids.contains(t.listId))
        .length;
  }

  /// Projects mode on Today: one summary per top-level list or project
  /// (Lists order), plus the Inbox if it has tasks.
  /// Open / done counts and the next task for [l] (null = Inbox) and
  /// everything inside it.
  ListSummary summaryOf(TaskList? l, DateTime now) {
    final ids = l == null ? null : listAndDescendants(l.id);
    final mine = roots
        .where((t) => ids == null ? t.listId == null : ids.contains(t.listId))
        .toList();
    final open = mine.where((t) => !t.isDone).toList()..sort(compareTasks);
    var overdue = 0, soon = 0;
    for (final t in open) {
      if (t.due == null) continue;
      final d = daysBetween(now, t.due!);
      if (d < 0) {
        overdue++;
      } else if (d <= 7) {
        soon++;
      }
    }
    return ListSummary(
      list: l,
      open: open.length,
      done: mine.length - open.length,
      overdue: overdue,
      dueSoon: soon,
      next: open.firstOrNull,
    );
  }

  List<ListSummary> summaries(DateTime now) {
    ListSummary sum(TaskList? l) => summaryOf(l, now);

    final inbox = sum(null);
    return [
      for (final l in subLists(null))
        if (!l.archived) sum(l),
      if (inbox.open + inbox.done > 0) inbox,
    ];
  }

  /// The home screen: top-level tasks grouped into buckets, empty buckets
  /// left out. [listId] narrows to a list and its sub-lists.
  /// [without]: lists kept out (appointments, projects…).
  Map<Bucket, List<TaskItem>> home(
    DateTime now, {
    int? listId,
    Set<int> without = const {},
  }) {
    final ids = listId == null ? null : listAndDescendants(listId);
    final skip = without;
    final out = <Bucket, List<TaskItem>>{};
    for (final t in _activeRoots) {
      if (ids != null && !ids.contains(t.listId)) continue;
      if (skip.contains(t.listId)) continue;
      if (!visibleDone(t, now)) continue;
      (out[bucketFor(t, now)] ??= []).add(t);
    }
    for (final l in out.values) {
      l.sort(compareTasks);
    }
    return {
      for (final b in Bucket.values)
        if (out[b] != null) b: out[b]!,
    };
  }

  /// Open tasks due today or earlier (top level).
  int leftToday(DateTime now, {Set<int> without = const {}}) {
    final skip = without;
    return _activeRoots
        .where(
          (t) =>
              !t.isDone &&
              t.due != null &&
              daysBetween(now, t.due!) <= 0 &&
              !skip.contains(t.listId),
        )
        .length;
  }

  /// Top-level tasks directly in [listId] (not sub-lists), sorted.
  List<TaskItem> tasksInList(
    int? listId,
    DateTime now, {
    bool showDone = false,
  }) {
    final out =
        roots
            .where((t) => t.listId == listId)
            .where((t) => showDone || visibleDone(t, now))
            .toList()
          ..sort(compareTasks);
    return out;
  }

  /// Case-insensitive search over titles and notes, subtasks included.
  /// [extra] adds tasks matched elsewhere (e.g. by their details).
  List<TaskItem> search(String query, {Set<int> extra = const {}}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final out =
        tasks
            .where(
              (t) =>
                  t.title.toLowerCase().contains(q) ||
                  t.note.toLowerCase().contains(q) ||
                  extra.contains(t.id),
            )
            .toList()
          ..sort(compareTasks);
    return out;
  }
}
