import 'dart:convert';

import '../core/vibe.dart';
import 'task_store.dart';
import 'vibe_sync.dart';

/// A link or finding saved while researching (a how-to, a part, a
/// review). [url] is optional.
class ResearchItem {
  const ResearchItem({
    required this.id,
    required this.title,
    this.url = '',
    this.note = '',
    this.done = false,
  });

  final String id;
  final String title;
  final String url;
  final String note;

  /// Read / looked into.
  final bool done;

  ResearchItem copyWith({bool? done}) => ResearchItem(
    id: id,
    title: title,
    url: url,
    note: note,
    done: done ?? this.done,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    't': title,
    if (url.isNotEmpty) 'u': url,
    if (note.isNotEmpty) 'n': note,
    if (done) 'd': true,
  };

  static ResearchItem? fromJson(Object? j) => j is Map && j['id'] is String
      ? ResearchItem(
          id: j['id'] as String,
          title: '${j['t'] ?? ''}',
          url: '${j['u'] ?? ''}',
          note: '${j['n'] ?? ''}',
          done: j['d'] == true,
        )
      : null;
}

/// A cost: planned, or [paid].
class Expense {
  const Expense({
    required this.id,
    required this.label,
    required this.amount,
    this.paid = false,
  });

  final String id;
  final String label;
  final double amount;
  final bool paid;

  Expense copyWith({bool? paid}) =>
      Expense(id: id, label: label, amount: amount, paid: paid ?? this.paid);

  Map<String, Object?> toJson() => {
    'id': id,
    'l': label,
    'a': amount,
    if (paid) 'p': true,
  };

  static Expense? fromJson(Object? j) => j is Map && j['id'] is String
      ? Expense(
          id: j['id'] as String,
          label: '${j['l'] ?? ''}',
          amount: (j['a'] as num?)?.toDouble() ?? 0,
          paid: j['p'] == true,
        )
      : null;
}

/// A dated progress note ("Primed the body", "First 5K run").
class LogEntry {
  const LogEntry({required this.id, required this.at, required this.text});

  final String id;
  final DateTime at;
  final String text;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    't': text,
  };

  static LogEntry? fromJson(Object? j) => j is Map && j['id'] is String
      ? LogEntry(
          id: j['id'] as String,
          at: DateTime.fromMillisecondsSinceEpoch(
            (j['at'] as num?)?.toInt() ?? 0,
          ),
          text: '${j['t'] ?? ''}',
        )
      : null;
}

/// Totals for the Budget section.
({double planned, double paid, double? cap}) budgetTotals(
  List<Expense> l,
  double? cap,
) {
  var planned = 0.0, paid = 0.0;
  for (final e in l) {
    planned += e.amount;
    if (e.paid) paid += e.amount;
  }
  return (planned: planned, paid: paid, cap: cap);
}

/// "$1,234.50" / "$12".
String money(double v) {
  final neg = v < 0;
  final cents = (v.abs() * 100).round();
  final whole = cents ~/ 100;
  final s = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final c = cents % 100;
  return '${neg ? '-' : ''}\$$s${c == 0 ? '' : '.${c.toString().padLeft(2, '0')}'}';
}

/// A project's Research, Budget and Progress log (prefs
/// `proj.research.<id>`, `proj.budget.<id>`, `proj.budgetcap.<id>`,
/// `proj.log.<id>`).
/// One line in a simple project list: an idea, a contact, a measurement.
class ProjectEntry {
  const ProjectEntry({
    required this.id,
    required this.text,
    this.detail = '',
    this.answers = const {},
    this.stars = 0,
    this.effort = '',
    this.stage = '',
    this.files = const [],
  });

  final String id;

  /// Ideas: screenshots shared to it (the app's Test Run files).
  final List<String> files;

  /// Ideas: brainstorm answers by question key (see ideaQuestions).
  final Map<String, String> answers;

  /// Ideas: how excited you are, 0–5.
  final int stars;

  /// Ideas: 'quick', 'weekend', 'big' or ''.
  final String effort;

  /// Ideas: 'maybe', 'love', 'doing', 'dropped' or ''.
  final String stage;

  ProjectEntry copyWith({
    String? text,
    String? detail,
    Map<String, String>? answers,
    int? stars,
    String? effort,
    String? stage,
  }) => ProjectEntry(
    id: id,
    text: text ?? this.text,
    detail: detail ?? this.detail,
    answers: answers ?? this.answers,
    stars: stars ?? this.stars,
    effort: effort ?? this.effort,
    stage: stage ?? this.stage,
    files: files,
  );

  /// The idea / name / what was measured.
  final String text;

  /// More about it / phone, email or link / the value.
  final String detail;

  Map<String, Object?> toJson() => {
    'id': id,
    't': text,
    if (detail.isNotEmpty) 'd': detail,
    if (answers.values.any((v) => v.trim().isNotEmpty))
      'q': {
        for (final e in answers.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value,
      },
    if (stars > 0) 's': stars,
    if (effort.isNotEmpty) 'e': effort,
    if (stage.isNotEmpty) 'g': stage,
    if (files.isNotEmpty) 'f': files,
  };

  static ProjectEntry? fromJson(Object? j) => j is Map && j['id'] is String
      ? ProjectEntry(
          id: j['id'] as String,
          text: '${j['t'] ?? ''}',
          detail: '${j['d'] ?? ''}',
          answers: {
            if (j['q'] is Map)
              for (final e in (j['q'] as Map).entries) '${e.key}': '${e.value}',
          },
          stars: ((j['s'] as num?)?.toInt() ?? 0).clamp(0, 5),
          effort: '${j['e'] ?? ''}',
          stage: '${j['g'] ?? ''}',
          files: [
            if (j['f'] case final List l)
              for (final x in l)
                if (x is String) x,
          ],
        )
      : null;
}

/// How a project is going: green on track, yellow waiting on one of its
/// own tasks, red held up by something outside your control.
enum ProjectStatus { green, yellow, red }

/// What's holding a project up (pref `proj.status.<id>`).
class ProjectHold {
  const ProjectHold(
    this.status, {
    this.reason = '',
    this.taskId,
    this.since,
    this.back,
    this.auto,
  });
  static const none = ProjectHold(ProjectStatus.green);

  final ProjectStatus status;

  /// Why it's paused (optional for yellow).
  final String reason;

  /// Yellow: the task it's waiting on.
  final int? taskId;

  /// When it turned this color.
  final DateTime? since;

  /// Red: when to check if it's still blocked.
  final DateTime? back;

  /// Set by a vibe code project's GitHub (a question from Claude, a
  /// build to test, a failed build), not by you. Not stored.
  final VibeState? auto;

  ProjectHold copyWith({DateTime? since}) => ProjectHold(
    status,
    reason: reason,
    taskId: taskId,
    since: since ?? this.since,
    back: back,
    auto: auto,
  );

  Map<String, Object?> toJson() => {
    's': status.name,
    if (reason.isNotEmpty) 'r': reason,
    't': ?taskId,
    if (since != null) 'at': since!.toIso8601String(),
    if (back != null) 'b': back!.toIso8601String(),
  };

  static ProjectHold parse(String? raw) {
    try {
      final j = jsonDecode(raw ?? '');
      if (j is! Map) return none;
      final st = ProjectStatus.values
          .where((v) => v.name == j['s'])
          .firstOrNull;
      if (st == null) return none;
      return ProjectHold(
        st,
        reason: '${j['r'] ?? ''}',
        taskId: (j['t'] as num?)?.toInt(),
        since: DateTime.tryParse('${j['at'] ?? ''}'),
        back: DateTime.tryParse('${j['b'] ?? ''}'),
      );
    } catch (_) {
      return none;
    }
  }
}

class ProjectExtras {
  ProjectExtras(this._store, this.listId);
  final TaskStore _store;
  final int listId;

  List<T> _read<T>(String key, T? Function(Object?) parse) {
    try {
      final j = jsonDecode(_store.pref(key) ?? '[]');
      return [
        if (j is List)
          for (final x in j) ?parse(x),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(String key, List<Object?> l) =>
      _store.setPref(key, jsonEncode(l));

  String _newId() => '${_store.now.microsecondsSinceEpoch}';

  // Summary: a line or two under the name (also on Today).
  String get summary => _store.pref('proj.summary.$listId') ?? '';
  Future<void> setSummary(String v) =>
      _store.setPref('proj.summary.$listId', v.trim());

  // Status / holdup
  String get _hKey => 'proj.status.$listId';

  /// As set. See [status] for how it reads now.
  ProjectHold get hold => ProjectHold.parse(_store.pref(_hKey));

  /// Yellow clears by itself once the task it waits on is done (or gone).
  /// A vibe code project turns yellow while Claude waits on you (a
  /// question, a build to test, a failed build); red you set stays red.
  ProjectHold get status {
    var h = hold;
    if (h.status == ProjectStatus.yellow && h.taskId != null) {
      final t = _store.index.task(h.taskId!);
      if (t == null || t.isDone) {
        h = ProjectHold(ProjectStatus.green, reason: h.reason);
      }
    }
    // A task you marked yellow / red colors the project while it's open.
    if (h.status != ProjectStatus.red) {
      final f = worstFlag(_store, listId);
      if (f != null &&
          (h.status == ProjectStatus.green || f.$2 == ProjectStatus.red)) {
        final t = _store.index.task(f.$1)!;
        h = ProjectHold(
          f.$2,
          taskId: f.$1,
          reason: [
            if (f.$2 == ProjectStatus.red) 'Blocked: ${t.title}',
            if (f.$3.isNotEmpty) f.$3,
            if (h.reason.isNotEmpty) h.reason,
          ].join(' · '),
          since: h.since,
        );
      }
    }
    if (h.status != ProjectStatus.red) {
      final v = VibeSync.of(_store).stateOf(listId);
      if (v != null && v.needsYou) {
        return ProjectHold(
          ProjectStatus.yellow,
          reason: v.kind == VibeKind.question
              ? 'Claude asks: ${v.text}'
              : v.text,
          auto: v,
        );
      }
    }
    return h;
  }

  /// Every color change (pref `proj.statuslog.<id>`): [(status, when)].
  List<(ProjectStatus, DateTime)> get statusLog {
    try {
      final j = jsonDecode(_store.pref('proj.statuslog.$listId') ?? '[]');
      return [
        if (j is List)
          for (final e in j)
            if (e is Map)
              if (ProjectStatus.values
                      .where((v) => v.name == e['s'])
                      .firstOrNull
                  case final s?)
                if (DateTime.tryParse('${e['at']}') case final at?) (s, at),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The color of each of the last [days] days, oldest first (the color
  /// it had at the end of that day; green before anything was set).
  List<ProjectStatus> statusDays(int days) {
    final log = statusLog;
    final today = DateTime(_store.now.year, _store.now.month, _store.now.day);
    return [
      for (var i = days - 1; i >= 0; i--)
        () {
          final end = today.subtract(Duration(days: i - 1));
          var s = ProjectStatus.green;
          for (final (st, at) in log) {
            if (at.isBefore(end)) s = st;
          }
          return s;
        }(),
    ];
  }

  Future<void> setHold(ProjectHold h) async {
    final old = hold;
    final changed = old.status != h.status;
    final stamped = changed || old.since == null
        ? h.copyWith(since: _store.now)
        : h.copyWith(since: old.since);
    await _store.setPref(
      _hKey,
      h.status == ProjectStatus.green && h.reason.isEmpty
          ? ''
          : jsonEncode(stamped.toJson()),
    );
    if (changed) {
      final log = [
        for (final (s, at) in statusLog.reversed.take(199).toList().reversed)
          {'s': s.name, 'at': at.toIso8601String()},
        {'s': h.status.name, 'at': _store.now.toIso8601String()},
      ];
      await _store.setPref('proj.statuslog.$listId', jsonEncode(log));
    }
    if (VibeSync.of(_store).repoOf(listId) != null) {
      await VibeSync.of(_store).writeWidget();
    }
  }

  // Simple lists: ideas, contacts, specs ([kind] = BlockKind name).
  String _eKey(String kind) => 'proj.$kind.$listId';

  List<ProjectEntry> entries(String kind) =>
      _read(_eKey(kind), ProjectEntry.fromJson);

  Future<void> addEntry(
    String kind,
    String text, {
    String detail = '',
    List<String> files = const [],
  }) => _write(_eKey(kind), [
    ...entries(kind).map((e) => e.toJson()),
    ProjectEntry(
      id: _newId(),
      text: text.trim(),
      detail: detail.trim(),
      files: files,
    ).toJson(),
  ]);

  Future<void> updateEntry(
    String kind,
    String id, {
    required String text,
    String detail = '',
  }) => _write(_eKey(kind), [
    for (final e in entries(kind))
      (e.id == id
              ? ProjectEntry(id: id, text: text.trim(), detail: detail.trim())
              : e)
          .toJson(),
  ]);

  /// Adds [e], or replaces the entry with its id.
  Future<void> saveEntry(String kind, ProjectEntry e) {
    final l = entries(kind);
    final i = l.indexWhere((x) => x.id == e.id);
    return _write(_eKey(kind), [
      for (final x in l) (x.id == e.id ? e : x).toJson(),
      if (i < 0) e.toJson(),
    ]);
  }

  String newEntryId() => _newId();

  Future<void> removeEntry(String kind, String id) => _write(_eKey(kind), [
    for (final e in entries(kind))
      if (e.id != id) e.toJson(),
  ]);

  // Research
  String get _rKey => 'proj.research.$listId';
  List<ResearchItem> get research => _read(_rKey, ResearchItem.fromJson);

  Future<void> addResearch(String title, {String url = '', String note = ''}) =>
      _write(_rKey, [
        ...research.map((r) => r.toJson()),
        ResearchItem(
          id: _newId(),
          title: title.trim().isEmpty ? url.trim() : title.trim(),
          url: url.trim(),
          note: note.trim(),
        ).toJson(),
      ]);

  Future<void> toggleResearch(String id) => _write(_rKey, [
    for (final r in research)
      (r.id == id ? r.copyWith(done: !r.done) : r).toJson(),
  ]);

  /// Edits an item; writing what you found ticks it off.
  Future<void> updateResearch(
    String id, {
    required String title,
    String url = '',
    String note = '',
  }) => _write(_rKey, [
    for (final r in research)
      (r.id == id
              ? ResearchItem(
                  id: r.id,
                  title: title.trim(),
                  url: url.trim(),
                  note: note.trim(),
                  done: r.done || (note.trim().isNotEmpty && r.note.isEmpty),
                )
              : r)
          .toJson(),
  ]);

  Future<void> removeResearch(String id) => _write(_rKey, [
    for (final r in research)
      if (r.id != id) r.toJson(),
  ]);

  // Budget
  String get _bKey => 'proj.budget.$listId';
  List<Expense> get expenses => _read(_bKey, Expense.fromJson);

  double? get cap =>
      double.tryParse(_store.pref('proj.budgetcap.$listId') ?? '');

  Future<void> setCap(double? v) =>
      _store.setPref('proj.budgetcap.$listId', v == null ? '' : '$v');

  Future<void> addExpense(String label, double amount) => _write(_bKey, [
    ...expenses.map((e) => e.toJson()),
    Expense(id: _newId(), label: label.trim(), amount: amount).toJson(),
  ]);

  Future<void> togglePaid(String id) => _write(_bKey, [
    for (final e in expenses)
      (e.id == id ? e.copyWith(paid: !e.paid) : e).toJson(),
  ]);

  Future<void> removeExpense(String id) => _write(_bKey, [
    for (final e in expenses)
      if (e.id != id) e.toJson(),
  ]);

  // Progress log (newest first)
  String get _lKey => 'proj.log.$listId';
  List<LogEntry> get log =>
      _read(_lKey, LogEntry.fromJson)..sort((a, b) => b.at.compareTo(a.at));

  Future<void> addLog(String text) => _write(_lKey, [
    LogEntry(id: _newId(), at: _store.now, text: text.trim()).toJson(),
    ...log.map((e) => e.toJson()),
  ]);

  Future<void> removeLog(String id) => _write(_lKey, [
    for (final e in log)
      if (e.id != id) e.toJson(),
  ]);
}

/// Questions that help an idea grow, in order. (key, question, hint)
const ideaQuestions = [
  ('why', 'Why does this excite you?', 'It would make mornings easier'),
  ('problem', 'What problem does it solve?', 'Clutter on the desk'),
  ('look', 'What would "done" look like?', 'Picture it finished'),
  ('need', 'What would it take?', 'Time, money, tools, skills'),
  ('first', 'What is the smallest first step?', 'Measure the wall'),
  ('risk', 'What could go wrong, and a way around it?', ''),
  ('help', 'Who or what could help or inspire?', 'A video, a friend, a store'),
  ('twist', 'A wild twist: what if…', 'It cost nothing? It was twice as big?'),
];

/// Quick sparks for when you're stuck.
const ideaSparks = [
  'What if you had to finish it this weekend?',
  'How would a kid do it?',
  'What if it cost nothing at all?',
  'What would make it twice as fun?',
  'What could you borrow instead of buy?',
  'How could you do it with only what you have?',
  'What would the opposite idea be?',
  'Who would love to see this happen?',
  'What part could you try out in 10 minutes?',
  'If it had to be beautiful, what would change?',
  'What would you do with ten times the budget?',
  'Combine it with another project: what happens?',
];

// Task flags --------------------------------------------------------------

/// The project a task belongs to (its list, or the project above its
/// section), or null for tasks outside projects.
int? projectOfTask(TaskStore store, int taskId) {
  final t = store.index.task(taskId);
  if (t == null) return null;
  final path = store.index.listPath(t.listId);
  return path.isNotEmpty && path.first.isProject ? path.first.id : null;
}

Map<String, Object?> _flags(TaskStore store) {
  try {
    final j = jsonDecode(store.pref('task.flags') ?? '{}');
    return j is Map ? j.cast<String, Object?>() : {};
  } catch (_) {
    return {};
  }
}

/// A project task marked as waiting (yellow) or blocked (red), with a note.
(ProjectStatus, String)? taskFlag(TaskStore store, int taskId) {
  final f = _flags(store)['$taskId'];
  if (f is! Map) return null;
  final s = ProjectStatus.values.where((v) => v.name == f['s']).firstOrNull;
  if (s == null || s == ProjectStatus.green) return null;
  return (s, '${f['n'] ?? ''}');
}

/// Marks [taskId] yellow / red (null or green clears it).
Future<void> setTaskFlag(
  TaskStore store,
  int taskId,
  ProjectStatus? s, {
  String note = '',
}) {
  final all = {..._flags(store)};
  if (s == null || s == ProjectStatus.green) {
    all.remove('$taskId');
  } else {
    all['$taskId'] = {
      's': s.name,
      if (note.trim().isNotEmpty) 'n': note.trim(),
    };
  }
  return store.setPref('task.flags', jsonEncode(all));
}

/// The open flagged task that matters most in a project: red first.
(int, ProjectStatus, String)? worstFlag(TaskStore store, int projectId) {
  (int, ProjectStatus, String)? best;
  for (final e in _flags(store).entries) {
    final id = int.tryParse(e.key);
    if (id == null) continue;
    final t = store.index.task(id);
    if (t == null || t.isDone) continue;
    if (projectOfTask(store, id) != projectId) continue;
    final f = taskFlag(store, id);
    if (f == null) continue;
    if (best == null ||
        (f.$1 == ProjectStatus.red && best.$2 != ProjectStatus.red)) {
      best = (id, f.$1, f.$2);
    }
  }
  return best;
}
