import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/notes.dart';
import '../core/tags.dart';
import '../core/testrun.dart';
import 'task_store.dart';

/// The case log (Settings › Test run). Prefs: `testrun_results` (case id
/// → result), `testrun_ideas` (typed suggestions), `testrun_sent`
/// (suggestion key → when sent).
class TestRun extends ChangeNotifier {
  TestRun(this._store, {Future<String> Function()? loadCases}) {
    _store.addListener(notifyListeners);
    (loadCases ?? () => rootBundle.loadString('assets/testrun/cases.json'))()
        .then((raw) {
          _bundled = parseCases(raw);
          notifyListeners();
        })
        .catchError((Object _) {});
  }

  static final _forStore = Expando<TestRun>();
  static TestRun of(TaskStore store) => _forStore[store] ??= TestRun(store);

  /// Tests: the TestRun [of] gives for [store].
  @visibleForTesting
  static void use(TaskStore store, TestRun run) => _forStore[store] = run;

  final TaskStore _store;
  List<TestCase> _bundled = const [];

  /// Your own cases first, then the ones each build ships with.
  List<TestCase> get cases => [...mine, ..._bundled];

  /// Cases you wrote (pref `testrun_my_cases`).
  List<TestCase> get mine =>
      parseCases(_store.pref('testrun_my_cases') ?? '', mine: true);

  Future<void> _saveMine(List<TestCase> l) => _store.setPref(
    'testrun_my_cases',
    jsonEncode({
      'cases': [for (final c in l) c.toJson()],
    }),
  );

  /// Adds or replaces (same id) one of your cases.
  Future<TestCase> saveCase({
    String? id,
    required String area,
    required String title,
    required String what,
    required String expect,
  }) async {
    final c = TestCase(
      id: id ?? 'my-${_store.now.microsecondsSinceEpoch}',
      build: 0,
      area: area.trim().isEmpty ? 'My cases' : area.trim(),
      title: title.trim(),
      what: what.trim(),
      expect: expect.trim(),
      mine: true,
    );
    final l = mine;
    final i = l.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      l[i] = c;
    } else {
      l.insert(0, c);
    }
    await _saveMine(l);
    return c;
  }

  Future<void> deleteCase(String id) async {
    await _saveMine([
      for (final c in mine)
        if (c.id != id) c,
    ]);
    await setResult(id, const CaseResult());
  }

  /// Text typed but not yet added (kept when you leave the screen).
  String draft(String key) => _store.pref('testrun_draft_$key') ?? '';
  Future<void> setDraft(String key, String v) =>
      _store.setPref('testrun_draft_$key', v);

  Map<String, Object?> _map(String key) {
    final raw = _store.pref(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final j = jsonDecode(raw);
      return j is Map<String, Object?> ? j : {};
    } on FormatException {
      return {};
    }
  }

  /// Queue numbers you gave ideas and cases (key or case id → 1, 2…;
  /// 1 = first). Pref `testrun_queue`.
  Map<String, int> get queue => {
    for (final e in _map('testrun_queue').entries)
      if (e.value is int) e.key: e.value! as int,
  };

  Future<void> setQueue(String key, int? n) async {
    final m = _map('testrun_queue');
    if (n == null || n < 1) {
      m.remove(key);
    } else {
      m[key] = n;
    }
    await _store.setPref('testrun_queue', jsonEncode(m));
  }

  /// How both tabs are ordered (pref `testrun_sort`).
  TestRunSort get sort => TestRunSort.values.firstWhere(
    (v) => v.name == _store.pref('testrun_sort'),
    orElse: () => TestRunSort.queue,
  );

  Future<void> setSort(TestRunSort v) => _store.setPref('testrun_sort', v.name);

  /// [items] in the chosen order. Queue: numbered first (1, 2…), then the
  /// rest as they were. A–Z by [text]. Source: grouped by [source]
  /// (A–Z), queue order inside.
  List<T> ordered<T>(
    List<T> items, {
    required String Function(T) key,
    required String Function(T) text,
    required String Function(T) source,
  }) {
    final q = queue;
    final pos = {for (var i = 0; i < items.length; i++) key(items[i]): i};
    int byQueue(T a, T b) {
      final qa = q[key(a)], qb = q[key(b)];
      if (qa != null && qb != null && qa != qb) return qa.compareTo(qb);
      if ((qa == null) != (qb == null)) return qa != null ? -1 : 1;
      return pos[key(a)]!.compareTo(pos[key(b)]!);
    }

    int byText(T a, T b) =>
        text(a).toLowerCase().compareTo(text(b).toLowerCase());
    final out = [...items];
    switch (sort) {
      case TestRunSort.queue:
        out.sort(byQueue);
      case TestRunSort.az:
        out.sort((a, b) {
          final c = byText(a, b);
          return c != 0 ? c : byQueue(a, b);
        });
      case TestRunSort.source:
        out.sort((a, b) {
          final c = source(a).toLowerCase().compareTo(source(b).toLowerCase());
          return c != 0 ? c : byQueue(a, b);
        });
    }
    return out;
  }

  /// Where an idea came from, by key (`task:12` → "Appointment",
  /// "Project · Garden", "Task"; others as their [Suggestion.from]).
  String sourceOf(String key, String fallback) {
    if (!key.startsWith('task:')) return fallback;
    final t = _store.index.task(int.tryParse(key.substring(5)) ?? -1);
    if (t == null) return fallback;
    if ('${t.listId}' == _store.pref('appt_list')) return 'Appointment';
    final l = _store.index.list(t.listId);
    if (l != null && l.isProject) return 'Project · ${l.name}';
    return 'Task';
  }

  Map<String, CaseResult> get results => {
    for (final e in _map('testrun_results').entries)
      e.key: CaseResult.fromJson(e.value),
  };

  CaseResult resultOf(String id) => results[id] ?? const CaseResult();

  Future<void> setResult(String id, CaseResult r) async {
    final m = _map('testrun_results');
    if (r.isEmpty && r.sentAt == null) {
      m.remove(id);
    } else {
      m[id] = r.toJson();
    }
    await _store.setPref('testrun_results', jsonEncode(m));
  }

  Future<void> mark(String id, Verdict? v) {
    final r = resultOf(id);
    return setResult(
      id,
      CaseResult(
        verdict: v,
        note: r.note,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: r.ticked,
      ),
    );
  }

  Future<void> note(String id, String text) {
    final r = resultOf(id);
    return setResult(
      id,
      CaseResult(
        verdict: r.verdict,
        note: text,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: r.ticked,
      ),
    );
  }

  /// Ticks (or unticks) step [i] of a case's checklist.
  Future<void> tickStep(String id, int i, bool on) {
    final r = resultOf(id);
    final t = {...r.ticked};
    on ? t.add(i) : t.remove(i);
    return setResult(
      id,
      CaseResult(
        verdict: r.verdict,
        note: r.note,
        at: _store.now,
        sentAt: r.sentAt,
        ticked: t,
      ),
    );
  }

  /// Tested (✓ or ✗) and already in a report sent to Claude: these leave
  /// the Testing list and live under Sent, so nothing is reported twice.
  bool isSent(TestCase c) {
    final r = results[c.id];
    return r != null && r.verdict != null && r.sentAt != null;
  }

  // ------------------------------------------------------- trash can

  /// Deleted cases and ideas (case id or idea key → when), pref
  /// `testrun_trash`. They stay hidden until restored.
  Map<String, DateTime> get trashed => {
    for (final e in _map('testrun_trash').entries)
      if (e.value is int)
        e.key: DateTime.fromMillisecondsSinceEpoch(e.value! as int),
  };

  bool isTrashed(String key) => _map('testrun_trash').containsKey(key);

  Future<void> trash(String key) async {
    final m = _map('testrun_trash')..[key] = _store.now.millisecondsSinceEpoch;
    await _store.setPref('testrun_trash', jsonEncode(m));
  }

  Future<void> restore(String key) async {
    final m = _map('testrun_trash')..remove(key);
    await _store.setPref('testrun_trash', jsonEncode(m));
  }

  /// Gone for good: your own case or a typed idea is removed; a case
  /// that shipped with a build, or a #testrun idea, just stays hidden.
  Future<void> deleteForever(String key) async {
    if (key.startsWith('idea:')) {
      await removeIdea(key);
      await restore(key);
    } else if (mine.any((c) => c.id == key)) {
      await deleteCase(key);
      await restore(key);
    }
  }

  /// Deleted cases, newest first.
  List<TestCase> get deletedCases {
    final t = trashed;
    return [
      for (final c in cases)
        if (t.containsKey(c.id)) c,
    ]..sort((a, b) => t[b.id]!.compareTo(t[a.id]!));
  }

  /// Deleted ideas, newest first.
  List<Suggestion> get deletedIdeas {
    final t = trashed;
    return [
      for (final s in _withBriefs)
        if (t.containsKey(s.key)) s,
    ]..sort((a, b) => t[b.key]!.compareTo(t[a.key]!));
  }

  /// Checked off (✓ or ✗), sent or not: Trash can › Finished, newest
  /// first. Restoring one ([testAgain]) puts it back on Testing.
  List<TestCase> get finished {
    final r = results;
    final t = trashed;
    return [
      for (final c in cases)
        if (r[c.id]?.verdict != null && !t.containsKey(c.id)) c,
    ]..sort((a, b) {
      final x = r[b.id]!, y = r[a.id]!;
      return (x.sentAt ?? x.at ?? DateTime(0)).compareTo(
        y.sentAt ?? y.at ?? DateTime(0),
      );
    });
  }

  /// Not sent and not deleted: what the report covers.
  List<TestCase> get active => [
    for (final c in cases)
      if (!isSent(c) && !isTrashed(c.id)) c,
  ];

  /// Still to test.
  List<TestCase> get toTest => [
    for (final c in active)
      if (results[c.id]?.verdict == null) c,
  ];

  /// Sent results, newest report first.
  List<TestCase> get sentCases {
    final r = results;
    return [
      for (final c in cases)
        if (isSent(c)) c,
    ]..sort((a, b) => r[b.id]!.sentAt!.compareTo(r[a.id]!.sentAt!));
  }

  int get checked => active.where((c) => results[c.id]?.verdict != null).length;
  int get problems =>
      active.where((c) => results[c.id]?.verdict == Verdict.problem).length;

  /// After a report: stamps the tested cases that were in it, which moves
  /// them to Sent. Notes without a ✓/✗ stay.
  Future<List<String>> markReportSent() async {
    final m = _map('testrun_results');
    final now = _store.now.millisecondsSinceEpoch;
    final moved = <String>[];
    for (final e in m.entries) {
      final v = e.value;
      if (v is Map && v['v'] != null && v['sent'] == null) {
        v['sent'] = now;
        moved.add(e.key);
      }
    }
    await _store.setPref('testrun_results', jsonEncode(m));
    return moved;
  }

  /// Undo for [markReportSent]: back on the Testing list, results kept.
  Future<void> unsend(Iterable<String> ids) async {
    final m = _map('testrun_results');
    for (final id in ids) {
      final v = m[id];
      if (v is Map) v.remove('sent');
    }
    await _store.setPref('testrun_results', jsonEncode(m));
  }

  /// Back from Sent to the Testing list, untested.
  Future<void> testAgain(String id) async {
    final m = _map('testrun_results')..remove(id);
    await _store.setPref('testrun_results', jsonEncode(m));
  }

  /// Start over: clears the Testing list; Sent keeps its history.
  Future<void> clearResults() async {
    final m = _map('testrun_results')
      ..removeWhere(
        (_, v) => !(v is Map && v['v'] != null && v['sent'] != null),
      );
    await _store.setPref('testrun_results', jsonEncode(m));
  }

  // ------------------------------------------------------- suggestions

  /// Details, steps and files added to an idea (pref `testrun_briefs`).
  IdeaBrief brief(String key) =>
      IdeaBrief.fromJson(_map('testrun_briefs')[key]);

  Future<void> saveBrief(String key, IdeaBrief b) async {
    final m = _map('testrun_briefs');
    if (b.isEmpty) {
      m.remove(key);
    } else {
      m[key] = b.toJson();
    }
    await _store.setPref('testrun_briefs', jsonEncode(m));
  }

  /// The idea's text (for typed ideas; tagged ones live in their task,
  /// note, plant…).
  Future<void> renameIdea(String key, String text) async {
    final id = key.substring('idea:'.length);
    await _store.setPref(
      'testrun_ideas',
      jsonEncode([
        for (final i in _ideas())
          if (i['id'] == id) {...i, 't': text.trim()} else i,
      ]),
    );
  }

  /// Ideas, without deleted ones.
  List<Suggestion> get suggestions => [
    for (final s in _withBriefs)
      if (!isTrashed(s.key)) s,
  ];

  List<Suggestion> get _withBriefs => [
    for (final s in _rawSuggestions)
      Suggestion(
        key: s.key,
        text: s.text,
        from: sourceOf(s.key, s.from),
        sentAt: s.sentAt,
        brief: brief(s.key),
        caseId: _caseFor[s.key],
        bug: s.bug,
      ),
  ];

  Map<String, String> get _caseFor => {
    for (final c in cases)
      if (c.idea != null) c.idea!: c.id,
  };

  List<Suggestion> get _rawSuggestions {
    final sent = _map('testrun_sent');
    DateTime? when(String k) => sent[k] is int
        ? DateTime.fromMillisecondsSinceEpoch(sent[k]! as int)
        : null;
    final out = <Suggestion>[];
    for (final t in _store.index.tasks) {
      if (tagsIn('${t.title}\n${t.note}').contains(testrunTag)) {
        final note = withoutTag(t.note);
        final k = 'task:${t.id}';
        out.add(
          Suggestion(
            key: k,
            text: [withoutTag(t.title), if (note.isNotEmpty) note].join('\n'),
            from: 'Task',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final n in _store.allNotes) {
      if (n.locked) continue;
      final body = n.rich.plainText;
      if (tagsIn('${n.title}\n$body').contains(testrunTag)) {
        final k = 'note:${n.id}';
        out.add(
          Suggestion(
            key: k,
            text: [
              withoutTag(n.title),
              withoutTag(body),
            ].where((s) => s.isNotEmpty).join('\n'),
            from: 'Note',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final o in _store.toolThings) {
      if (tagsIn(o.text).contains(testrunTag)) {
        final k = '${o.kind.name}:${o.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(o.text),
            from: o.kindLabel,
            sentAt: when(k),
          ),
        );
      }
    }
    for (final h in _store.habits.habits) {
      if (tagsIn(h.name).contains(testrunTag)) {
        final k = 'habit:${h.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(h.name),
            from: 'Habit',
            sentAt: when(k),
          ),
        );
      }
    }
    for (final e in _store.allEntries) {
      if (tagsIn(e.note).contains(testrunTag)) {
        final k = 'log:${e.id}';
        out.add(
          Suggestion(
            key: k,
            text: withoutTag(e.note),
            from: 'Habit log',
            sentAt: when(k),
          ),
        );
      }
    }
    final ideas = _store.pref('testrun_ideas');
    if (ideas != null && ideas.isNotEmpty) {
      try {
        for (final i in jsonDecode(ideas) as List) {
          if (i is! Map || i['t'] is! String || i['id'] is! String) continue;
          final k = 'idea:${i['id']}';
          out.add(
            Suggestion(
              key: k,
              text: i['t'] as String,
              from: i['p'] is String ? i['p'] as String : 'Test Run',
              bug: i['b'] == true,
              sentAt: when(k),
            ),
          );
        }
      } catch (_) {}
    }
    return out..sort((a, b) {
      // Unsent first.
      if ((a.sentAt == null) != (b.sentAt == null)) {
        return a.sentAt == null ? -1 : 1;
      }
      return 0;
    });
  }

  /// Ideas already sent to Claude (not yet a test case).
  List<Suggestion> get sentIdeaList => [
    for (final s in suggestions)
      if (s.sentAt != null && s.caseId == null) s,
  ]..sort((a, b) => b.sentAt!.compareTo(a.sentAt!));
  int get sentIdeas => sentIdeaList.length;

  int get unsent =>
      suggestions.where((s) => s.sentAt == null && s.caseId == null).length;

  List<Map<String, Object?>> _ideas() {
    final raw = _store.pref('testrun_ideas');
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final i in jsonDecode(raw) as List)
          if (i is Map<String, Object?>) i,
      ];
    } catch (_) {
      return [];
    }
  }

  /// Adds a typed idea; its key (`idea:<id>`), or null if empty.
  /// [page] is where it was added from ("Shopping", "Project · Garden");
  /// [bug] marks a bug report.
  Future<String?> addIdea(
    String text, {
    IdeaBrief? brief,
    String? page,
    bool bug = false,
  }) async {
    final t = withoutTag(text);
    if (t.isEmpty) return null;
    final id = '${_store.now.microsecondsSinceEpoch}';
    await _store.setPref(
      'testrun_ideas',
      jsonEncode([
        ..._ideas(),
        {
          'id': id,
          't': t,
          if (page != null && page.isNotEmpty) 'p': page,
          if (bug) 'b': true,
        },
      ]),
    );
    if (brief != null) await saveBrief('idea:$id', brief);
    return 'idea:$id';
  }

  /// Typed ideas are deleted; tagged tasks and notes stay where they are
  /// (take the tag off to remove them).
  Future<void> removeIdea(String key) async {
    final id = key.substring('idea:'.length);
    await saveBrief(key, const IdeaBrief());
    await _store.setPref(
      'testrun_ideas',
      jsonEncode([
        for (final i in _ideas())
          if (i['id'] != id) i,
      ]),
    );
  }

  Future<void> markSent(Iterable<String> keys, {bool sent = true}) async {
    final m = _map('testrun_sent');
    for (final k in keys) {
      if (sent) {
        m[k] = _store.now.millisecondsSinceEpoch;
      } else {
        m.remove(k);
      }
    }
    await _store.setPref('testrun_sent', jsonEncode(m));
  }

  @override
  void dispose() {
    _store.removeListener(notifyListeners);
    super.dispose();
  }
}
