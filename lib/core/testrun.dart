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
    this.steps = const [],
    this.idea,
  });

  final String id;

  /// A checklist of actions, done in order (cases made from your ideas,
  /// or your own case with one step per line).
  final List<String> steps;

  /// The idea it came from (`task:12`, `idea:<id>`…), if any.
  final String? idea;

  /// [steps], or for your own cases the lines of [what].
  List<String> get checklist {
    if (steps.isNotEmpty) return steps;
    if (!mine) return const [];
    final l = stepLines(what);
    return l.length >= 2 ? l : const [];
  }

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
    if (steps.isNotEmpty) 'steps': steps,
    if (idea != null) 'idea': idea,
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
      steps: [
        if (j['steps'] case final List l)
          for (final x in l)
            if (x is String && x.trim().isNotEmpty) x.trim(),
      ],
      idea: j['idea'] as String?,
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
  const CaseResult({
    this.verdict,
    this.note = '',
    this.at,
    this.sentAt,
    this.ticked = const {},
  });

  /// Steps of the checklist done (by index).
  final Set<int> ticked;
  final Verdict? verdict;
  final String note;
  final DateTime? at;

  /// When it last went to Claude in a report.
  final DateTime? sentAt;

  bool get isEmpty => verdict == null && note.trim().isEmpty && ticked.isEmpty;

  Map<String, Object?> toJson() => {
    if (verdict != null) 'v': verdict!.name,
    if (note.isNotEmpty) 'n': note,
    if (at != null) 'at': at!.millisecondsSinceEpoch,
    if (sentAt != null) 'sent': sentAt!.millisecondsSinceEpoch,
    if (ticked.isNotEmpty) 's': (ticked.toList()..sort()),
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
      ticked: {
        if (j['s'] case final List l)
          for (final x in l)
            if (x is int) x,
      },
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
    this.brief = const IdeaBrief(),
    this.caseId,
    this.bug = false,
  });

  /// A bug report rather than a suggestion.
  final bool bug;

  /// Details, steps and files added on the idea's page.
  final IdeaBrief brief;

  /// The test case it became, once Claude made one.
  final String? caseId;

  /// `task:12`, `note:4`, `idea:<ms>`
  final String key;
  final String text;

  /// "Task", "Note", "Test run"
  final String from;
  final DateTime? sentAt;
}

/// What you add to an idea for Claude: more detail, steps, files
/// (screenshots and the like, kept in the app's `testrun_files`).
class IdeaBrief {
  const IdeaBrief({this.details = '', this.steps = '', this.files = const []});
  final String details;

  /// One per line.
  final String steps;
  final List<String> files;

  bool get isEmpty =>
      details.trim().isEmpty && steps.trim().isEmpty && files.isEmpty;

  List<String> get stepList => stepLines(steps);

  IdeaBrief copyWith({String? details, String? steps, List<String>? files}) =>
      IdeaBrief(
        details: details ?? this.details,
        steps: steps ?? this.steps,
        files: files ?? this.files,
      );

  Map<String, Object?> toJson() => {
    if (details.isNotEmpty) 'd': details,
    if (steps.isNotEmpty) 's': steps,
    if (files.isNotEmpty) 'f': files,
  };

  static IdeaBrief fromJson(Object? j) {
    if (j is! Map) return const IdeaBrief();
    return IdeaBrief(
      details: j['d'] as String? ?? '',
      steps: j['s'] as String? ?? '',
      files: [
        if (j['f'] case final List l)
          for (final x in l)
            if (x is String) x,
      ],
    );
  }
}

/// Lines of [text] as steps: blank lines dropped, "1." / "-" / "•" taken off.
List<String> stepLines(String text) => [
  for (final l in text.split('\n'))
    if (l.replaceFirst(RegExp(r'^\s*(\d+[.)]|[-•*])\s*'), '').trim()
        case final x when x.isNotEmpty)
      x,
];

String _fileName(String path) {
  final n = path.split('/').last;
  // Stored as <micros>_<name>.
  final m = RegExp(r'^\d+_(.+)$').firstMatch(n);
  return m?.group(1) ?? n;
}

/// The text without the #testrun tag.
String withoutTag(String s) => s
    .replaceAll(RegExp('#$testrunTag\\b', caseSensitive: false), '')
    .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
    .trim();

String suggestionReport(List<Suggestion> s, {int? build}) {
  final b = StringBuffer(
    'Calm Tasks ideas and bug reports${build == null || build == 0 ? '' : ' (build $build)'}:\n',
  );
  for (final (i, x) in s.indexed) {
    final what = x.bug ? 'Bug' : 'Idea';
    b.writeln(
      '${i + 1}. [$what · ${x.from}] ${x.text.replaceAll('\n', '\n   ')}',
    );
    final d = x.brief.details.trim();
    if (d.isNotEmpty) b.writeln('   Details: ${d.replaceAll('\n', '\n   ')}');
    final steps = x.brief.stepList;
    if (steps.isNotEmpty) {
      b.writeln('   Steps:');
      for (final (j, st) in steps.indexed) {
        b.writeln('   ${j + 1}) $st');
      }
    }
    if (x.brief.files.isNotEmpty) {
      b.writeln('   Attached: ${x.brief.files.map(_fileName).join(', ')}');
    }
    b.writeln('   (ref ${x.key})');
  }
  b.writeln(
    '\nPlease make each one a Test Run case with a checklist of steps '
    '("steps") and its ref as "idea".',
  );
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
      final list = c.checklist;
      if (list.isNotEmpty) {
        final t = results[c.id]!.ticked;
        for (final (j, st) in list.indexed) {
          b.writeln('   ${t.contains(j) ? '☑' : '☐'} ${j + 1}) $st');
        }
      }
      if (c.mine && list.isEmpty && c.what.trim().isNotEmpty) {
        b.writeln('   Steps: ${c.what.trim().replaceAll('\n', '\n   ')}');
      }
      if (c.mine && c.expect.trim().isNotEmpty) {
        b.writeln('   Expected: ${c.expect.trim()}');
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

/// Test Run's sort menu.
enum TestRunSort {
  queue('Queue order'),
  az('A–Z'),
  source('Source');

  const TestRunSort(this.label);
  final String label;
}
