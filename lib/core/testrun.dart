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
      priority: ((j['priority'] as num?)?.toInt() ?? 3).clamp(1, 5),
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
/// Whether case list [a] is at least as new as [b]: by format (rev),
/// then the newest build it covers, then how many cases. (Build 157:
/// rev alone never changed, so a list saved by Refresh at build 135 kept
/// hiding every build the updates brought.)
bool casesAtLeastAsNew(String a, String b) {
  final ra = casesRev(a), rb = casesRev(b);
  if (ra != rb) return ra > rb;
  final ca = parseCases(a), cb = parseCases(b);
  int top(List<TestCase> l) => l.fold(0, (m, c) => c.build > m ? c.build : m);
  if (top(ca) != top(cb)) return top(ca) > top(cb);
  return ca.length >= cb.length;
}

int casesRev(String raw) {
  try {
    final j = jsonDecode(raw);
    return j is Map ? (j['rev'] as num?)?.toInt() ?? 0 : 0;
  } on FormatException {
    return 0;
  }
}

/// Importance, most to least: 1 red, 2 orange, 3 yellow, 5 white (low),
/// 4 green (bugs). Low is 5 so older saved values keep their meaning.
String priorityName(int p) => switch (p) {
  1 => 'Urgent',
  2 => 'High',
  3 => 'Medium',
  5 => 'Low',
  _ => 'Bug',
};

/// Every priority, in the order they're shown and sorted.
const priorityOrder = [1, 2, 3, 5, 4];

/// Where [p] sorts: Low before Bug.
int priorityRank(int p) => switch (p) {
  urgentLevel => 0,
  5 => 4,
  4 => 5,
  _ => p,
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
  const ItemMeta({
    this.priority,
    this.section,
    this.tags = const [],
    this.level,
  });
  final int? priority;
  final String? section;
  final List<String> tags;

  /// Build 347: an idea's priority: [urgentLevel], 1 High or 3 Medium;
  /// null = Low (was None). Kept apart from [priority] so every priority
  /// set before this system starts over at None.
  final int? level;

  ItemMeta copyWith({int? priority, String? section, List<String>? tags}) =>
      ItemMeta(
        priority: priority ?? this.priority,
        section: section ?? this.section,
        tags: tags ?? this.tags,
        level: level,
      );

  /// The same, with idea priority [l] (1, 3, or anything else for None).
  ItemMeta withLevel(int l) => ItemMeta(
    priority: priority,
    section: section,
    tags: tags,
    level: l == urgentLevel || l == 1 || l == 3 ? l : null,
  );

  bool get isEmpty =>
      priority == null && section == null && tags.isEmpty && level == null;

  Map<String, Object?> toJson() => {
    if (priority != null) 'p': priority,
    if (section != null) 's': section,
    if (tags.isNotEmpty) 't': tags,
    if (level != null) 'l': level,
  };

  static ItemMeta fromJson(Object? j) => j is Map
      ? ItemMeta(
          priority: (j['p'] as num?)?.toInt().clamp(1, 5),
          section: j['s'] as String?,
          tags: [
            if (j['t'] case final List l)
              for (final x in l)
                if (x is String) x,
          ],
          level: switch ((j['l'] as num?)?.toInt()) {
            urgentLevel => urgentLevel,
            1 => 1,
            3 => 3,
            _ => null,
          },
        )
      : const ItemMeta();
}

/// Build 378: ASAP. A new number, so saved Highs stay High.
const urgentLevel = 6;

/// An idea's priority, most to least important (build 378, the user's
/// four): Urgent (ASAP, red !!), 1 High (can wait a bit, not much
/// longer), 3 Medium (nice when it publishes), 5 Low (get around to it;
/// was None).
const ideaLevels = [urgentLevel, 1, 3, 5];

String ideaLevelName(int p) => switch (p) {
  urgentLevel => 'Urgent',
  1 => 'High',
  3 => 'Medium',
  _ => 'Low',
};

/// The Test Run filter's color (1 Urgent, 2 High…) as an idea's level.
int levelForFilter(int p) => switch (p) {
  1 => urgentLevel,
  2 => 1,
  _ => p,
};

/// Idea keys look like `idea:123` / `task:4`; case ids have no colon.
bool isIdeaKey(String key) => key.contains(':');

/// What kind of thought an idea is (Add an idea's "What kind?").
const ideaKinds = {
  'feature': '✨ New feature',
  'change': '🔧 Change',
  'bug': '🐞 Bug',
  'thought': '💭 Just a thought',
  // Build 351: you know the problem, not the fix; Claude renders ideas.
  'problem': '🧩 Problem: I need ideas',
};

/// Where an idea is: Idea → Discussion → Planned → Finished.
enum IdeaStage { idea, discussion, planned, finished }

const ideaStageNames = ['Idea', 'Discussion', 'Planned', 'Finished'];

/// One line of an idea's Discussion log: what happened, when.
/// [kind]: added, note (what we talked about or decided), changed,
/// planned, sent, finished, render.
class IdeaLogEntry {
  const IdeaLogEntry(this.at, this.kind, this.text);
  final DateTime at;
  final String kind;
  final String text;

  Map<String, Object?> toJson() => {
    't': at.millisecondsSinceEpoch,
    'k': kind,
    'x': text,
  };

  static IdeaLogEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'], x = j['x'];
    if (t is! int || x is! String) return null;
    return IdeaLogEntry(
      DateTime.fromMillisecondsSinceEpoch(t),
      j['k'] as String? ?? 'note',
      x,
    );
  }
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

enum Verdict {
  works,

  /// Works, but didn't meet expectations (yellow minus).
  partly,
  problem;

  /// Needs Claude's attention (not quite or failed).
  bool get bad => this != works;
}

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
    this.expect = '',
    this.now = '',
    this.examples = '',
    this.areas = const [],
    this.why = '',
    this.kind = '',
    this.render = '',
    this.doneWhen = '',
    this.must = '',
    this.nice = '',
    this.keep = '',
    this.avoid = '',
    this.ideas = 0,
  });
  final String details;

  /// Build 351, a Problem: what you don't want or already tried, and how
  /// many ideas to render (0 = not a problem).
  final String avoid;
  final int ideas;

  /// Build 349, Plan it: how you'll know it's done; must have and nice
  /// to have (one per line); what must stay as it is.
  final String doneWhen;
  final String must;
  final String nice;
  final String keep;

  bool get hasPlan =>
      doneWhen.trim().isNotEmpty ||
      must.trim().isNotEmpty ||
      nice.trim().isNotEmpty ||
      keep.trim().isNotEmpty;

  /// Build 347: why it matters (one line).
  final String why;

  /// feature, change, bug or thought ([ideaKinds]); empty = not said.
  final String kind;

  /// A render you asked for: what it should show. Empty = none.
  final String render;

  /// Examples of what you mean ("like Todoist's…", a case to try).
  final String examples;

  /// The parts of the app the change should touch (Test Run sections);
  /// empty = all relevant areas.
  final List<String> areas;

  /// What you want the end result to be.
  final String expect;

  /// A bug: what's happening now that shouldn't.
  final String now;

  /// A short name for the card ("Places shortcut in address boxes").
  final String title;

  /// One per line.
  final String steps;
  final List<String> files;

  bool get isEmpty =>
      details.trim().isEmpty &&
      steps.trim().isEmpty &&
      files.isEmpty &&
      title.trim().isEmpty &&
      expect.trim().isEmpty &&
      now.trim().isEmpty &&
      examples.trim().isEmpty &&
      areas.isEmpty &&
      why.trim().isEmpty &&
      kind.isEmpty &&
      render.trim().isEmpty &&
      avoid.trim().isEmpty &&
      ideas == 0 &&
      !hasPlan;

  List<String> get stepList => stepLines(steps);

  IdeaBrief copyWith({
    String? details,
    String? steps,
    List<String>? files,
    String? title,
    String? expect,
    String? now,
    String? examples,
    List<String>? areas,
    String? why,
    String? kind,
    String? render,
    String? doneWhen,
    String? must,
    String? nice,
    String? keep,
    String? avoid,
    int? ideas,
  }) => IdeaBrief(
    details: details ?? this.details,
    steps: steps ?? this.steps,
    files: files ?? this.files,
    title: title ?? this.title,
    expect: expect ?? this.expect,
    now: now ?? this.now,
    examples: examples ?? this.examples,
    areas: areas ?? this.areas,
    why: why ?? this.why,
    kind: kind ?? this.kind,
    render: render ?? this.render,
    doneWhen: doneWhen ?? this.doneWhen,
    must: must ?? this.must,
    nice: nice ?? this.nice,
    keep: keep ?? this.keep,
    avoid: avoid ?? this.avoid,
    ideas: ideas ?? this.ideas,
  );

  Map<String, Object?> toJson() => {
    if (details.isNotEmpty) 'd': details,
    if (steps.isNotEmpty) 's': steps,
    if (files.isNotEmpty) 'f': files,
    if (title.isNotEmpty) 't': title,
    if (expect.isNotEmpty) 'e': expect,
    if (now.isNotEmpty) 'n': now,
    if (examples.isNotEmpty) 'x': examples,
    if (areas.isNotEmpty) 'a': areas,
    if (why.isNotEmpty) 'w': why,
    if (kind.isNotEmpty) 'k': kind,
    if (render.isNotEmpty) 'r': render,
    if (doneWhen.isNotEmpty) 'dw': doneWhen,
    if (must.isNotEmpty) 'mh': must,
    if (nice.isNotEmpty) 'nh': nice,
    if (keep.isNotEmpty) 'ka': keep,
    if (avoid.isNotEmpty) 'av': avoid,
    if (ideas > 0) 'ni': ideas,
  };

  static IdeaBrief fromJson(Object? j) {
    if (j is! Map) return const IdeaBrief();
    return IdeaBrief(
      details: j['d'] as String? ?? '',
      steps: j['s'] as String? ?? '',
      title: j['t'] as String? ?? '',
      expect: j['e'] as String? ?? '',
      now: j['n'] as String? ?? '',
      examples: j['x'] as String? ?? '',
      why: j['w'] as String? ?? '',
      kind: j['k'] as String? ?? '',
      render: j['r'] as String? ?? '',
      doneWhen: j['dw'] as String? ?? '',
      must: j['mh'] as String? ?? '',
      nice: j['nh'] as String? ?? '',
      keep: j['ka'] as String? ?? '',
      avoid: j['av'] as String? ?? '',
      ideas: (j['ni'] as num?)?.toInt() ?? 0,
      areas: [
        if (j['a'] case final List l)
          for (final x in l)
            if (x is String) x,
      ],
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

/// One idea exactly as you wrote it: the words, details, steps, file
/// names and its ref. Nothing added.
void _ideaBlock(
  StringBuffer b,
  int n,
  Suggestion x, [
  String Function(Suggestion)? about,
]) {
  String indent(String t) => t.trim().split('\n').join('\n   ');
  final title = x.brief.title.trim();
  b.writeln('\n$n. ${title.isEmpty ? indent(x.text) : title}');
  if (title.isNotEmpty) b.writeln('   ${indent(x.text)}');
  final a = about?.call(x).trim() ?? '';
  if (a.isNotEmpty) b.writeln('   $a');
  b.writeln(
    '   Areas affected: '
    '${x.brief.areas.isEmpty ? 'All relevant areas' : x.brief.areas.join(', ')}',
  );
  final now = x.brief.now.trim();
  if (now.isNotEmpty) b.writeln('   Happening now: ${indent(now)}');
  final exp = x.brief.expect.trim();
  if (exp.isNotEmpty) b.writeln('   Expected: ${indent(exp)}');
  final ex = x.brief.examples.trim();
  if (ex.isNotEmpty) b.writeln('   Examples: ${indent(ex)}');
  final d = x.brief.details.trim();
  if (d.isNotEmpty) b.writeln('   Notes: ${indent(d)}');
  // Build 349: the Add and Plan it fields.
  final br = x.brief;
  if (br.kind.isNotEmpty) {
    b.writeln(
      '   Kind: ${(ideaKinds[br.kind] ?? br.kind).replaceFirst(RegExp(r'^\S+ '), '')}',
    );
  }
  for (final (label, v) in [
    ('Why it matters', br.why),
    ('Render wanted', br.render),
    ('Done when', br.doneWhen),
    ('Must have', br.must),
    ('Nice to have', br.nice),
    ('Keep as is', br.keep),
    ("Don't want / already tried", br.avoid),
  ]) {
    if (v.trim().isNotEmpty) b.writeln('   $label: ${indent(v)}');
  }
  if (br.kind == 'problem') {
    final n = br.ideas < 2 ? 3 : br.ideas;
    b.writeln(
      '   I know the problem but not the fix: please render $n different '
      'ways to solve it as one render with options '
      '${[for (var i = 0; i < n; i++) 'ABCDEFGHIJ'[i]].join(', ')}.',
    );
  }
  if (br.render.trim().isNotEmpty || br.kind == 'problem') {
    b.writeln('   (Put "idea": "${x.key}" on the render in the status note.)');
  }
  if (x.brief.stepList.isNotEmpty) b.writeln('   Steps:');
  for (final (j, st) in x.brief.stepList.indexed) {
    b.writeln('   ${j + 1}) $st');
  }
  if (x.brief.files.isNotEmpty) {
    b.writeln('   Files: ${x.brief.files.map(_fileName).join(', ')}');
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
  String app = 'Calm Tasks',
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
      if (v(c)?.bad == true) c,
  ];
  final ok = [
    for (final c in cases)
      if (v(c) == Verdict.works) c,
  ];
  final again = [
    for (final c in cases)
      if (v(c) == null) c,
  ];
  final b = StringBuffer(
    '$app'
    '${next == null || next == 0 ? '' : ' build $next'}'
    '${build == null || build == 0 ? '' : ' (I\'m on $build)'}\n',
  );
  var n = 0;
  if (features.isNotEmpty) {
    b.writeln('\nFeatures:');
    for (final x in features) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  if (bugs.isNotEmpty) {
    b.writeln('\nBugs:');
    for (final x in bugs) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  void caseBlock(TestCase c) {
    final note = (results[c.id]?.note ?? '').trim();
    b.writeln(
      '\n${++n}. ${c.area} › ${c.title}'
      '${note.isEmpty ? '' : ': ${note.split('\n').join('\n   ')}'}',
    );
    if (c.idea != null) b.writeln('   ref ${c.idea}');
  }

  if (bad.isNotEmpty) {
    b.writeln('\nDidn\'t work:');
    bad.forEach(caseBlock);
  }
  if (again.isNotEmpty) {
    b.writeln('\nLook at again:');
    again.forEach(caseBlock);
  }
  if (ok.isNotEmpty) {
    b.writeln('\nWorked:');
    for (final c in ok) {
      final note = results[c.id]!.note.trim();
      b.writeln('✓ ${c.area} › ${c.title}${note.isEmpty ? '' : ': $note'}');
    }
  }
  return b.toString().trim();
}

/// What Send gives Claude: just your words (and details, steps, files),
/// numbered, with each idea's ref. No added instructions.
String suggestionReport(
  List<Suggestion> s, {
  int? build,
  String Function(Suggestion)? about,
  bool Function(Suggestion)? isBug,
  String app = 'Calm Tasks',
}) {
  final b = StringBuffer(
    '$app${build == null || build == 0 ? '' : ' (I\'m on $build)'}\n',
  );
  bool bug(Suggestion x) => isBug?.call(x) ?? x.bug;
  final features = [
    for (final x in s)
      if (!bug(x)) x,
  ];
  final bugs = [
    for (final x in s)
      if (bug(x)) x,
  ];
  var n = 0;
  // Headed only when there's both kinds.
  final both = features.isNotEmpty && bugs.isNotEmpty;
  if (features.isNotEmpty) {
    if (both) b.writeln('\nFeatures:');
    for (final x in features) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  if (bugs.isNotEmpty) {
    b.writeln('\nBugs:');
    for (final x in bugs) {
      _ideaBlock(b, ++n, x, about);
    }
  }
  return b.toString().trim();
}

String caseReport(
  List<TestCase> cases,
  Map<String, CaseResult> results, {
  int? build,
  String app = 'Calm Tasks',
}) {
  final ok = cases.where((c) => results[c.id]?.verdict == Verdict.works);
  final bad = cases.where((c) => results[c.id]?.verdict?.bad == true);
  final notes = cases.where(
    (c) =>
        results[c.id]?.verdict == Verdict.works &&
        results[c.id]!.note.trim().isNotEmpty,
  );
  final open = cases.length - ok.length - bad.length;
  final b = StringBuffer(
    '$app test run${build == null || build == 0 ? '' : ' on build $build'}: '
    '${ok.length} work, ${bad.length} problem${bad.length == 1 ? '' : 's'}, '
    '$open not checked.\n',
  );
  if (bad.isNotEmpty) {
    b.writeln('\nProblems:');
    for (final c in bad) {
      final n = results[c.id]!.note.trim();
      final meh = results[c.id]!.verdict == Verdict.partly;
      b.writeln(
        '${meh ? '− Not quite:' : '✗'} ${c.area} › ${c.title}: '
        '${n.isEmpty ? '(no note)' : n}',
      );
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

/// "#change", "#changes" or "#changelog" at the start of a search: look
/// only in the changelog. Returns the words after it, or null.
String? changelogQuery(String q) {
  final m = RegExp(
    r'^#change(?:log|s)?\b\s*',
    caseSensitive: false,
  ).firstMatch(q.trimLeft());
  return m == null ? null : q.trimLeft().substring(m.end);
}

/// Changelog entries (shipped cases) matching every word of [query],
/// newest build first. A number finds that build ("155", "build 155").
List<TestCase> searchChanges(List<TestCase> cases, String query) {
  final words = [
    for (final w in query.toLowerCase().split(RegExp(r'\s+')))
      if (w.isNotEmpty && w != 'build') w,
  ];
  bool hit(TestCase c) {
    if (c.build <= 0) return false;
    final text = c.searchText;
    return words.every((w) => c.build == int.tryParse(w) || text.contains(w));
  }

  return [
    for (final c in cases)
      if (hit(c)) c,
  ]..sort((a, b) => b.build.compareTo(a.build));
}

/// Your verdict on a whole build of a project ("Tested it"): how it went,
/// notes, what you expected and what happened, quick tags.
class BuildVerdict {
  const BuildVerdict({
    required this.verdict,
    this.note = '',
    this.expected = '',
    this.happened = '',
    this.tags = const [],
    this.at,
  });

  final Verdict verdict;
  final String note;
  final String expected;
  final String happened;
  final List<String> tags;
  final DateTime? at;

  Map<String, Object?> toJson() => {
    'v': verdict.name,
    if (note.isNotEmpty) 'n': note,
    if (expected.isNotEmpty) 'e': expected,
    if (happened.isNotEmpty) 'h': happened,
    if (tags.isNotEmpty) 't': tags,
    if (at != null) 'at': at!.millisecondsSinceEpoch,
  };

  static BuildVerdict? fromJson(Object? j) {
    if (j is! Map) return null;
    final v = Verdict.values.where((x) => x.name == j['v']).firstOrNull;
    if (v == null) return null;
    return BuildVerdict(
      verdict: v,
      note: j['n'] is String ? j['n'] as String : '',
      expected: j['e'] is String ? j['e'] as String : '',
      happened: j['h'] is String ? j['h'] as String : '',
      tags: [
        if (j['t'] is List)
          for (final t in j['t'] as List)
            if (t is String) t,
      ],
      at: j['at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(j['at'] as int)
          : null,
    );
  }
}

/// Quick tags for a build verdict.
const buildVerdictTags = [
  'Crash',
  'Didn’t open',
  'Looks off',
  'Slow',
  'Wrong info',
  'Confusing',
  'Love it',
];

/// What Send gives Claude for a build verdict.
String buildVerdictReport(String app, int build, BuildVerdict v) {
  final mark = switch (v.verdict) {
    Verdict.works => '✓ Works',
    Verdict.partly => '− Not quite as expected',
    Verdict.problem => '✗ Failed',
  };
  return [
    '$app build $build: $mark',
    if (v.tags.isNotEmpty) 'Tags: ${v.tags.join(', ')}',
    if (v.expected.trim().isNotEmpty) 'What I expected: ${v.expected.trim()}',
    if (v.happened.trim().isNotEmpty) 'What happened: ${v.happened.trim()}',
    if (v.note.trim().isNotEmpty) 'Notes: ${v.note.trim()}',
  ].join('\n');
}
