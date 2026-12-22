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
      CaseResult(verdict: v, note: r.note, at: _store.now, sentAt: r.sentAt),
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
      ),
    );
  }

  int get checked => cases.where((c) => results[c.id]?.verdict != null).length;
  int get problems =>
      cases.where((c) => results[c.id]?.verdict == Verdict.problem).length;

  Future<void> markReportSent() async {
    final m = _map('testrun_results');
    final now = _store.now.millisecondsSinceEpoch;
    for (final e in m.entries) {
      if (e.value is Map) (e.value as Map)['sent'] = now;
    }
    await _store.setPref('testrun_results', jsonEncode(m));
  }

  Future<void> clearResults() => _store.setPref('testrun_results', '');

  // ------------------------------------------------------- suggestions

  List<Suggestion> get suggestions {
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
              from: 'Test run',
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

  int get unsent => suggestions.where((s) => s.sentAt == null).length;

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

  Future<void> addIdea(String text) async {
    final t = withoutTag(text);
    if (t.isEmpty) return;
    await _store.setPref(
      'testrun_ideas',
      jsonEncode([
        ..._ideas(),
        {'id': '${_store.now.microsecondsSinceEpoch}', 't': t},
      ]),
    );
  }

  /// Typed ideas are deleted; tagged tasks and notes stay where they are
  /// (take the tag off to remove them).
  Future<void> removeIdea(String key) async {
    final id = key.substring('idea:'.length);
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
