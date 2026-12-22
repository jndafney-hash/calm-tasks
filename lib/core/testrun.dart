import 'dart:convert';

/// Test run: the user's case log. Cases ship with each build
/// (`assets/testrun/cases.json`); suggestions are anything tagged
/// #testrun, or typed on the Test run screen.
const testrunTag = 'testrun';

class TestCase {
  const TestCase({
    required this.id,
    required this.build,
    required this.area,
    required this.title,
    required this.what,
    required this.expect,
    this.mine = false,
  });

  final String id;

  /// Written by the user (editable), not shipped with a build.
  final bool mine;
  final int build;
  final String area;
  final String title;
  final String what;
  final String expect;

  Map<String, Object?> toJson() => {
    'id': id,
    'area': area,
    'title': title,
    'do': what,
    'expect': expect,
  };

  static TestCase? fromJson(Object? j, {bool mine = false}) {
    if (j is! Map) return null;
    final id = j['id'], title = j['title'];
    if (id is! String || title is! String) return null;
    return TestCase(
      id: id,
      build: (j['build'] as num?)?.toInt() ?? 0,
      area: j['area'] as String? ?? 'Other',
      title: title,
      what: j['do'] as String? ?? '',
      expect: j['expect'] as String? ?? '',
      mine: mine,
    );
  }
}

List<TestCase> parseCases(String raw, {bool mine = false}) {
  try {
    final j = jsonDecode(raw);
    final l = j is Map ? j['cases'] : null;
    return l is List
        ? [for (final c in l) ?TestCase.fromJson(c, mine: mine)]
        : [];
  } on FormatException {
    return [];
  }
}

enum Verdict { works, problem }

/// ✓ / ✗ and notes for one case.
class CaseResult {
  const CaseResult({this.verdict, this.note = '', this.at, this.sentAt});
  final Verdict? verdict;
  final String note;
  final DateTime? at;

  /// When it last went to Claude in a report.
  final DateTime? sentAt;

  bool get isEmpty => verdict == null && note.trim().isEmpty;

  Map<String, Object?> toJson() => {
    if (verdict != null) 'v': verdict!.name,
    if (note.isNotEmpty) 'n': note,
    if (at != null) 'at': at!.millisecondsSinceEpoch,
    if (sentAt != null) 'sent': sentAt!.millisecondsSinceEpoch,
  };

  static CaseResult fromJson(Object? j) {
    if (j is! Map) return const CaseResult();
    DateTime? t(Object? v) =>
        v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    return CaseResult(
      verdict: Verdict.values.where((v) => v.name == j['v']).firstOrNull,
      note: j['n'] as String? ?? '',
      at: t(j['at']),
      sentAt: t(j['sent']),
    );
  }
}

/// One suggestion: from a task, a note, or typed on the screen.
class Suggestion {
  const Suggestion({
    required this.key,
    required this.text,
    required this.from,
    this.sentAt,
  });

  /// `task:12`, `note:4`, `idea:<ms>`
  final String key;
  final String text;

  /// "Task", "Note", "Test run"
  final String from;
  final DateTime? sentAt;
}

/// The text without the #testrun tag.
String withoutTag(String s) => s
    .replaceAll(RegExp('#$testrunTag\\b', caseSensitive: false), '')
    .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
    .trim();

String suggestionReport(List<Suggestion> s, {int? build}) {
  final b = StringBuffer(
    'Calm Tasks feature ideas${build == null || build == 0 ? '' : ' (build $build)'}:\n',
  );
  for (final (i, x) in s.indexed) {
    b.writeln('${i + 1}. ${x.text.replaceAll('\n', '\n   ')}');
  }
  return b.toString().trim();
}

String caseReport(
  List<TestCase> cases,
  Map<String, CaseResult> results, {
  int? build,
}) {
  final ok = cases.where((c) => results[c.id]?.verdict == Verdict.works);
  final bad = cases.where((c) => results[c.id]?.verdict == Verdict.problem);
  final notes = cases.where(
    (c) =>
        results[c.id]?.verdict == Verdict.works &&
        results[c.id]!.note.trim().isNotEmpty,
  );
  final open = cases.length - ok.length - bad.length;
  final b = StringBuffer(
    'Calm Tasks test run${build == null || build == 0 ? '' : ' on build $build'}: '
    '${ok.length} work, ${bad.length} problem${bad.length == 1 ? '' : 's'}, '
    '$open not checked.\n',
  );
  if (bad.isNotEmpty) {
    b.writeln('\nProblems:');
    for (final c in bad) {
      final n = results[c.id]!.note.trim();
      b.writeln('✗ ${c.area} › ${c.title}: ${n.isEmpty ? '(no note)' : n}');
      if (c.mine && c.what.trim().isNotEmpty) {
        b.writeln('   Steps: ${c.what.trim().replaceAll('\n', '\n   ')}');
        if (c.expect.trim().isNotEmpty) {
          b.writeln('   Expected: ${c.expect.trim()}');
        }
      }
    }
  }
  if (notes.isNotEmpty) {
    b.writeln('\nWorks, with notes:');
    for (final c in notes) {
      b.writeln('✓ ${c.area} › ${c.title}: ${results[c.id]!.note.trim()}');
    }
  }
  return b.toString().trim();
}
