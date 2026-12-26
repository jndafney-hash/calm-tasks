import 'dart:convert';

import 'task_store.dart';

/// Build 378: a bug report you haven't sent yet, with everything on it.
/// Saved by itself when you leave the page, or with Save for later.
class BugDraft {
  const BugDraft({
    required this.id,
    required this.at,
    this.files = const [],
    this.project,
    this.screen = '',
    this.section = '',
    this.note = '',
    this.change = false,
    this.level = 5,
    this.marks = const [],
  });
  final String id;
  final DateTime at;

  /// The screenshots (kept in the app's Test Run files).
  final List<String> files;

  /// Which app it's about (null = Calm Tasks).
  final int? project;
  final String screen;
  final String section;
  final String note;

  /// "Works, but not as intended" (else a bug).
  final bool change;
  final int level;

  /// The marks as JSON (`Mark.toJson`).
  final List<Object?> marks;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    'f': files,
    if (project != null) 'a': project,
    if (screen.isNotEmpty) 's': screen,
    if (section.isNotEmpty) 'p': section,
    if (note.isNotEmpty) 'n': note,
    if (change) 'c': true,
    'l': level,
    if (marks.isNotEmpty) 'm': marks,
  };

  static BugDraft? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    return BugDraft(
      id: j['id'] as String,
      at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num?)?.toInt() ?? 0),
      files: [
        if (j['f'] case final List l)
          for (final x in l)
            if (x is String) x,
      ],
      project: (j['a'] as num?)?.toInt(),
      screen: '${j['s'] ?? ''}',
      section: '${j['p'] ?? ''}',
      note: '${j['n'] ?? ''}',
      change: j['c'] == true,
      level: (j['l'] as num?)?.toInt() ?? 5,
      marks: [if (j['m'] case final List l) ...l],
    );
  }

  /// A line for the Drafts list.
  String get title => note.trim().isNotEmpty
      ? note.trim().split('\n').first
      : '${change ? 'Change' : 'Bug'} on '
            '${section.isNotEmpty
                ? section
                : screen.isNotEmpty
                ? screen
                : 'a screenshot'}';
}

/// Pref `bug.drafts`, newest first, at most [limit].
class BugDrafts {
  BugDrafts(this._store);
  final TaskStore _store;
  static const pref = 'bug.drafts';
  static const limit = 20;

  List<BugDraft> get all {
    try {
      final j = jsonDecode(_store.pref(pref) ?? '[]');
      return [
        if (j is List)
          for (final d in j) ?BugDraft.fromJson(d),
      ];
    } on Object {
      return const [];
    }
  }

  Future<void> _write(List<BugDraft> l, {bool quiet = false}) {
    final v = jsonEncode([for (final d in l.take(limit)) d.toJson()]);
    return quiet ? _store.setQuietPref(pref, v) : _store.setPref(pref, v);
  }

  /// [quiet]: while you're still on the page (no redraw of the app).
  Future<void> save(BugDraft d, {bool quiet = true}) => _write([
    d,
    for (final x in all)
      if (x.id != d.id) x,
  ], quiet: quiet);

  Future<void> remove(String id, {bool quiet = true}) => _write([
    for (final x in all)
      if (x.id != id) x,
  ], quiet: quiet);
}
