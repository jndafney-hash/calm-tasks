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

  /// The Testing list: everything not yet sent.
  List<TestCase> get active => [
    for (final c in cases)
      if (!isSent(c)) c,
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

  List<Suggestion> get suggestions => [
    for (final s in _rawSuggestions)
      Suggestion(
        key: s.key,
        text: s.text,
        from: s.from,
        sentAt: s.sentAt,
        brief: brief(s.key),
        caseId: _caseFor[s.key],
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
              from: 'Test Run',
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
  Future<String?> addIdea(String text, {IdeaBrief? brief}) async {
    final t = withoutTag(text);
    if (t.isEmpty) return null;
    final id = '${_store.now.microsecondsSinceEpoch}';
    await _store.setPref(
      'testrun_ideas',
      jsonEncode([
        ..._ideas(),
        {'id': id, 't': t},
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
