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
    this.added,
    this.priority = 3,
    this.why = '',
  });

  final String id;

  /// When it was added to Test Run (shipped cases: the day the change was
  /// made).
  final DateTime? added;

  /// 1 red (most important), 2 orange, 3 yellow, 4 green (bugs).
  final int priority;

  /// What this checks and why it changed: a reminder before you test.
  final String why;

  /// [area] tidied into one of the app's sections.
  String get section => sectionOf(area);

  /// Everything you can search for.
  String get searchText =>
      [title, area, why, what, expect, ...steps].join('\n').toLowerCase();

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
    if (added != null) 'added': added!.toIso8601String().substring(0, 10),
    if (priority != 3) 'priority': priority,
    if (why.isNotEmpty) 'why': why,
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
      added: j['added'] is String ? DateTime.tryParse(j['added']) : null,
      priority: ((j['priority'] as num?)?.toInt() ?? 3).clamp(1, 4),
      why: j['why'] as String? ?? '',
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

/// The list's revision (`rev`), so a refreshed list only replaces an
/// older one.
int casesRev(String raw) {
  try {
    final j = jsonDecode(raw);
    return j is Map ? (j['rev'] as num?)?.toInt() ?? 0 : 0;
  } on FormatException {
    return 0;
  }
}

/// Importance, most to least: 1 red, 2 orange, 3 yellow, 4 green (bugs).
String priorityName(int p) => switch (p) {
  1 => 'Urgent',
  2 => 'High',
  3 => 'Medium',
  _ => 'Bug',
};

/// The app's sections, for filing ideas and cases.
const appSections = [
  'Today',
  'Tasks',
  'Projects',
  'Appointments',
  'Calendar',
  'Notes',
  'Habits',
  'Food',
  'Water',
  'Shopping',
  'Packages',
  'Plants',
  'Tags',
  'Focus',
  'Trash can',
  'Test Run',
  'Settings',
  'Widgets',
  'Everywhere',
];

/// What you set on an idea or case yourself: priority, section, tags
/// (pref `testrun_meta`, by case id or idea key).
class ItemMeta {
  const ItemMeta({this.priority, this.section, this.tags = const []});
  final int? priority;
  final String? section;
  final List<String> tags;

  ItemMeta copyWith({int? priority, String? section, List<String>? tags}) =>
      ItemMeta(
        priority: priority ?? this.priority,
        section: section ?? this.section,
        tags: tags ?? this.tags,
      );

  bool get isEmpty => priority == null && section == null && tags.isEmpty;

  Map<String, Object?> toJson() => {
    if (priority != null) 'p': priority,
    if (section != null) 's': section,
    if (tags.isNotEmpty) 't': tags,
  };

  static ItemMeta fromJson(Object? j) => j is Map
      ? ItemMeta(
          priority: (j['p'] as num?)?.toInt().clamp(1, 4),
          section: j['s'] as String?,
          tags: [
            if (j['t'] case final List l)
              for (final x in l)
                if (x is String) x,
          ],
        )
      : const ItemMeta();
}

/// Old and odd area names, and idea sources, folded into the app's
/// sections.
String sectionOf(String area) {
  final a = area.toLowerCase();
  if (a.startsWith('project')) return 'Projects';
  if (a.startsWith('appointment') || a.startsWith('all appointments')) {
    return 'Appointments';
  }
  if (a.startsWith('note')) return 'Notes';
  if (a.startsWith('habit')) return 'Habits';
  if (a.startsWith('task') || a.startsWith('all tasks') || a == 'lists') {
    return 'Tasks';
  }
  if (a.startsWith('plant')) return 'Plants';
  if (a.startsWith('package')) return 'Packages';
  if (a.startsWith('all projects')) return 'Projects';
  if (a.startsWith('test run')) return 'Test Run';
  if (a.startsWith('tasks')) return 'Tasks';
  if (a.startsWith('shopping')) return 'Shopping';
  if (a.startsWith('food')) return 'Food';
  if (a.contains('widget')) return 'Widgets';
  if (a.startsWith('hygiene') || a.startsWith('weather')) return 'Today';
  if (a.startsWith('today')) return 'Today';
  if (a.startsWith('backup')) return 'Settings';
  if (a.startsWith('look') || a == 'start here') return 'Everywhere';
  if (a.startsWith('dates')) return 'Appointments';
  return area.isEmpty ? 'Other' : area;
}

enum Verdict { works, problem }

/// What the Testing tab shows.
enum CaseFilter {
  toTest('To test'),
  works('Worked'),
  problem('Problem'),
  all('All');

  const CaseFilter(this.label);
  final String label;
}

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
/// The idea's card title: the one you gave it, else its first line, cut
/// to a few words.
String ideaTitle(Suggestion s) {
  final t = s.brief.title.trim();
  if (t.isNotEmpty) return t;
  final first = s.text.trim().split('\n').first.trim();
  if (first.length <= 48) return first;
  final words = first.split(RegExp(r'\s+'));
  return '${words.take(6).join(' ')}…';
}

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
  const IdeaBrief({
    this.details = '',
    this.steps = '',
    this.files = const [],
    this.title = '',
  });
  final String details;

  /// A short name for the card ("Places shortcut in address boxes").
  final String title;

  /// One per line.
  final String steps;
  final List<String> files;

  bool get isEmpty =>
      details.trim().isEmpty &&
      steps.trim().isEmpty &&
      files.isEmpty &&
      title.trim().isEmpty;

  List<String> get stepList => stepLines(steps);

  IdeaBrief copyWith({
    String? details,
    String? steps,
    List<String>? files,
    String? title,
  }) => IdeaBrief(
    details: details ?? this.details,
    steps: steps ?? this.steps,
    files: files ?? this.files,
    title: title ?? this.title,
  );

  Map<String, Object?> toJson() => {
    if (details.isNotEmpty) 'd': details,
    if (steps.isNotEmpty) 's': steps,
    if (files.isNotEmpty) 'f': files,
    if (title.isNotEmpty) 't': title,
  };

  static IdeaBrief fromJson(Object? j) {
    if (j is! Map) return const IdeaBrief();
    return IdeaBrief(
      details: j['d'] as String? ?? '',
      steps: j['s'] as String? ?? '',
      title: j['t'] as String? ?? '',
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

void _ideaBlock(
  StringBuffer b,
  int n,
  Suggestion x,
  String Function(Suggestion)? about,
) {
  String quote(String t) =>
      t.trim().split('\n').map((l) => '   > $l').join('\n');
  final kind = x.bug ? 'Bug fix' : 'Feature';
  b.writeln('\n$n. ${ideaTitle(x)}');
  b.writeln(
    '   [$kind${about == null ? '' : ' · ${about(x)}'}] · seen on: ${x.from}',
  );
  b.writeln(
    x.bug
        ? '   What goes wrong (my words, exactly):'
        : '   What I want (my words, exactly):',
  );
  b.writeln(quote(x.text));
  final d = x.brief.details.trim();
  if (d.isNotEmpty) {
    b.writeln('   More detail (exactly as I wrote it):');
    b.writeln(quote(d));
  }
  final steps = x.brief.stepList;
  if (steps.isNotEmpty) {
    b.writeln(x.bug ? '   How to make it happen:' : '   How it should work:');
    for (final (j, st) in steps.indexed) {
      b.writeln('   ${j + 1}) $st');
    }
  }
  if (x.brief.files.isNotEmpty) {
    b.writeln(
      '   Attached: ${x.brief.files.map(_fileName).join(', ')} '
      '(look at these: they show what I mean)',
    );
  }
  b.writeln('   ref ${x.key}');
}

/// One message for the whole build batch (the cart's checkout): a
/// summary line, then New features, Bug fixes, Problems to fix (with
/// their steps), What worked, and Look again, then what to do.
String batchReport({
  required List<Suggestion> ideas,
  required List<TestCase> cases,
  required Map<String, CaseResult> results,
  int? build,
  int? next,
  String Function(Suggestion)? about,
  bool Function(Suggestion)? isBug,
}) {
  bool bug(Suggestion x) => isBug?.call(x) ?? x.bug;
  final features = [
    for (final x in ideas)
      if (!bug(x)) x,
  ];
  final bugs = [
    for (final x in ideas)
      if (bug(x)) x,
  ];
  Verdict? v(TestCase c) => results[c.id]?.verdict;
  final bad = [
    for (final c in cases)
      if (v(c) == Verdict.problem) c,
  ];
  final ok = [
    for (final c in cases)
      if (v(c) == Verdict.works) c,
  ];
  final again = [
    for (final c in cases)
      if (v(c) == null) c,
  ];
  String count(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : (many ?? '${one}s')}';
  final b = StringBuffer(
    'Calm Tasks build batch'
    '${next == null || next == 0 ? '' : ' for build $next'}'
    '${build == null || build == 0 ? '' : ' (I\'m on build $build)'}:\n'
    '${[if (features.isNotEmpty) count(features.length, 'new feature'), if (bugs.isNotEmpty) count(bugs.length, 'bug fix', 'bug fixes'), if (bad.isNotEmpty) '${count(bad.length, 'problem')} to fix', if (ok.isNotEmpty) '${ok.length} worked', if (again.isNotEmpty) '${again.length} to look at again'].join(' · ')}\n',
  );
  var n = 0;
  if (features.isNotEmpty) {
    b.writeln('\n== New features ==');
    for (final x in features) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  if (bugs.isNotEmpty) {
    b.writeln('\n== Bug fixes ==');
    for (final x in bugs) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  void caseBlock(TestCase c) {
    final r = results[c.id] ?? const CaseResult();
    final note = r.note.trim();
    b.writeln(
      '\n${++n}. ${c.area} › ${c.title}'
      '${c.build > 0 ? ' (build ${c.build})' : ''}',
    );
    b.writeln(
      note.isEmpty
          ? '   (no note)'
          : '   What I saw (my words, exactly):\n'
                '${note.split('\n').map((l) => '   > $l').join('\n')}',
    );
    final list = c.checklist;
    for (final (j, st) in list.indexed) {
      b.writeln('   ${r.ticked.contains(j) ? '☑' : '☐'} ${j + 1}) $st');
    }
    if (c.expect.trim().isNotEmpty) {
      b.writeln('   Expected: ${c.expect.trim()}');
    }
    if (c.idea != null) b.writeln('   idea ${c.idea}');
  }

  if (bad.isNotEmpty) {
    b.writeln('\n== Problems to fix (tested, didn\'t work) ==');
    bad.forEach(caseBlock);
  }
  if (again.isNotEmpty) {
    b.writeln('\n== Look at again ==');
    again.forEach(caseBlock);
  }
  if (ok.isNotEmpty) {
    b.writeln('\n== Worked ✓ ==');
    for (final c in ok) {
      final note = results[c.id]!.note.trim();
      b.writeln('✓ ${c.area} › ${c.title}${note.isEmpty ? '' : ': $note'}');
    }
  }
  b.writeln(
    '\nFor this build:\n'
    '- Say back in one line per item what you understood, then build them '
    'all in one build, matching how the app looks now.\n'
    '- My words are the source of truth. If they could mean two things, '
    'pick the likelier one and tell me which.\n'
    '- Fix every problem; leave what worked alone.\n'
    '- Add a Test Run case for each change (title, what it checks, steps, '
    'what I should see, its build, and "idea": its ref when it has one).\n'
    '- Tell me which build to test.',
  );
  return b.toString().trim();
}

/// What Send gives Claude: one clear build request per idea. Your own
/// words come first and are quoted exactly (nothing paraphrased away),
/// then where it is, the steps and files, and how to file it back as a
/// linked Test Run case. [about] adds importance, section and tags.
String suggestionReport(
  List<Suggestion> s, {
  int? build,
  String Function(Suggestion)? about,
}) {
  final b = StringBuffer(
    'Calm Tasks: please build ${s.length == 1 ? 'this' : 'these ${s.length}'}'
    '${build == null || build == 0 ? '' : ' (I\'m on build $build)'}.\n',
  );
  for (final (i, x) in s.indexed) {
    _ideaBlock(b, i + 1, x, about);
  }
  b.writeln(
    '\nFor each one:\n'
    '- Say back in one line what you understood, then build it in Calm '
    'Tasks, matching how the app looks now.\n'
    '- My words are the source of truth. If they could mean two things, '
    'pick the likelier one and tell me which; ask only if truly stuck.\n'
    '- Add a Test Run case: a short title, what it checks, a checklist of '
    'steps, what I should see, the build it ships in, and "idea": its ref.\n'
    '- Tell me which build to test.',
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
  newest('Date added'),
  az('A–Z'),
  source('Section'),
  priority('Your queue'),
  build('Build number');

  const TestRunSort(this.label);
  final String label;
}
