/// Vibe code projects: what GitHub says about each repo (public data
/// only, no login), turned into one thing to show on the project. Pure
/// Dart; fetching lives in data/vibe_sync.dart.
library;

import 'dart:convert';

import 'build_progress.dart';
import 'renders.dart';

export 'renders.dart';

/// One of your public repos.
class VibeRepo {
  const VibeRepo({
    required this.fullName,
    required this.name,
    this.branch = 'main',
    this.description = '',
    this.pushed,
  });

  /// owner/name
  final String fullName;
  final String name;

  /// The default branch.
  final String branch;
  final String description;
  final DateTime? pushed;
}

/// GitHub's `users/<you>/repos` answer: yours, not forks or archived.
List<VibeRepo> parseRepos(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! List) return const [];
    return [
      for (final r in j)
        if (r is Map &&
            r['full_name'] is String &&
            r['fork'] != true &&
            r['archived'] != true)
          VibeRepo(
            fullName: r['full_name'] as String,
            name: '${r['name'] ?? ''}',
            branch: '${r['default_branch'] ?? 'main'}',
            description: '${r['description'] ?? ''}',
            pushed: DateTime.tryParse('${r['pushed_at'] ?? ''}'),
          ),
    ];
  } catch (_) {
    return const [];
  }
}

/// "calm-tasks" → "Calm Tasks".
String repoTitle(String name) => name
    .split(RegExp(r'[-_\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// For matching a repo to a project you already have.
String nameKey(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Where an app's icon usually is, best first.
const iconPaths = [
  'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
  'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png',
  'assets/icon.png',
  'assets/icon/icon.png',
  'assets/logo.png',
  'assets/images/icon.png',
  'web/icons/Icon-512.png',
  'icon.png',
  'logo.png',
  'web/favicon.png',
];

/// Branches pushed lately, newest first, from `repos/x/activity`.
List<String> parseActivityRefs(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! List) return const [];
    final out = <String>[];
    for (final a in j) {
      if (a is! Map) continue;
      final ref = '${a['ref'] ?? ''}'.replaceFirst('refs/heads/', '');
      if (ref.isNotEmpty && !out.contains(ref)) out.add(ref);
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// `.calm/status.json`, written by Claude in the repo:
/// {"state": "question" | "working" | "idle", "question": "…",
///  "build": 157, "session": "https://claude.ai/code/…",
///  "updated": "2026-12-23T10:00:00Z",
///  "coming": [{"build": 225, "stage": "planned", "eta": "~1 h",
///              "items": ["Hobby page themes", "…"]}]}
class VibeNote {
  const VibeNote({
    this.state = 'idle',
    this.question = '',
    this.build = 0,
    this.session = '',
    this.updated,
    this.coming = const [],
    this.renders = const [],
  });

  /// Build 318: pictures for you to review (not saved with the note).
  final List<VibeRender> renders;

  /// What's in the next builds (Claude's plan), soonest first.
  final List<ComingBuild> coming;
  final String state;
  final String question;
  final int build;
  final String session;
  final DateTime? updated;

  bool get asks => state == 'question' && question.trim().isNotEmpty;

  static VibeNote? parse(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final s = '${j['session'] ?? ''}';
      return VibeNote(
        state: '${j['state'] ?? 'idle'}',
        question: '${j['question'] ?? ''}',
        build: (j['build'] as num?)?.toInt() ?? 0,
        // Only Claude links open from here.
        session: s.startsWith('https://claude.ai/') ? s : '',
        updated: DateTime.tryParse('${j['updated'] ?? ''}'),
        coming: [
          if (j['coming'] case final List l)
            for (final c in l) ?ComingBuild.parse(c),
        ]..sort((a, b) => a.build.compareTo(b.build)),
        renders: parseRenders(j['renders']),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> toJson() => {
    'state': state,
    if (question.isNotEmpty) 'question': question,
    if (build > 0) 'build': build,
    if (session.isNotEmpty) 'session': session,
    if (updated != null) 'updated': updated!.toUtc().toIso8601String(),
    if (coming.isNotEmpty) 'coming': [for (final c in coming) c.toJson()],
  };
}

/// One upcoming build and what's in it.
class ComingBuild {
  const ComingBuild({
    required this.build,
    this.stage = 'planned',
    this.eta = '',
    this.items = const [],
  });
  final int build;

  /// planned, testing, queued, building (live runs can move it along).
  final String stage;
  final String eta;
  final List<String> items;

  static ComingBuild? parse(Object? j) {
    if (j is! Map) return null;
    final b = (j['build'] as num?)?.toInt() ?? 0;
    if (b <= 0) return null;
    return ComingBuild(
      build: b,
      stage: '${j['stage'] ?? 'planned'}'.toLowerCase(),
      eta: '${j['eta'] ?? ''}',
      items: [
        if (j['items'] case final List l)
          for (final s in l)
            if ('$s'.trim().isNotEmpty) '$s'.trim(),
      ],
    );
  }

  ComingBuild withStage(String s) =>
      ComingBuild(build: build, stage: s, eta: eta, items: items);

  Map<String, Object?> toJson() => {
    'build': build,
    'stage': stage,
    if (eta.isNotEmpty) 'eta': eta,
    'items': items,
  };
}

/// The builds still to come: Claude's plan, minus what's out already,
/// with the stage taken from the live runs where they say more.
List<ComingBuild> comingBuilds(VibeSnapshot s) {
  final out = <ComingBuild>[];
  for (final c in s.note?.coming ?? const <ComingBuild>[]) {
    if (s.release > 0 && c.build <= s.release) continue;
    final main = s.runs
        .where((r) => r.isMain && r.number == c.build)
        .firstOrNull;
    final check = s.runs
        .where((r) => !r.isMain && r.number + 1 == c.build && !r.done)
        .firstOrNull;
    if (main != null && main.done && main.ok) continue;
    final stage = main != null && !main.done
        ? (main.status == 'queued' ? 'queued' : 'building')
        : check != null
        ? 'testing'
        : c.stage;
    out.add(c.withStage(stage));
  }
  return out;
}

/// The newest of several notes (one per branch).
VibeNote? newestNote(Iterable<VibeNote?> notes) {
  VibeNote? best;
  for (final n in notes) {
    if (n == null) continue;
    final a = n.updated ?? DateTime(0);
    final b = best?.updated ?? DateTime(0);
    if (best == null || a.isAfter(b)) best = n;
  }
  return best;
}

/// The `build` in a release's version.json; 0 if none.
int releaseBuild(String body) {
  try {
    final j = jsonDecode(body);
    if (j is! Map) return 0;
    final b = j['build'];
    return b is num ? b.toInt() : int.tryParse('$b') ?? 0;
  } catch (_) {
    return 0;
  }
}

/// What a vibe project needs, most pressing first.
enum VibeKind {
  /// Claude asked you something and is waiting.
  question,

  /// Build 318: a render (mockup) is waiting for you to look at.
  render,

  /// The last build failed.
  failed,

  /// A build you haven't tested is out.
  ready,

  /// A build is on its way.
  building,

  /// Claude is writing code.
  working,

  /// Nothing waiting.
  quiet,
}

/// Everything fetched for one repo (kept between syncs).
class VibeSnapshot {
  const VibeSnapshot({
    required this.repo,
    this.note,
    this.runs = const [],
    this.release = 0,
    this.at,
    this.commitDays = const [],
  });
  final String repo;
  final VibeNote? note;
  final List<RunInfo> runs;

  /// Newest released build (version.json), 0 = none.
  final int release;
  final DateTime? at;

  /// Days (yyyy-mm-dd) with commits lately, for momentum.
  final List<String> commitDays;

  Map<String, Object?> toJson() => {
    'r': repo,
    if (note != null) 'n': note!.toJson(),
    'u': [
      for (final r in runs.take(12))
        {
          'run_number': r.number,
          'head_branch': r.branch,
          'status': r.status,
          'conclusion': r.conclusion,
          'run_started_at': r.started?.toIso8601String(),
          'updated_at': r.updated?.toIso8601String(),
          if (r.title.isNotEmpty) 'display_title': r.title,
          if (r.id > 0) 'id': r.id,
        },
    ],
    if (release > 0) 'b': release,
    if (at != null) 'a': at!.toIso8601String(),
    if (commitDays.isNotEmpty) 'c': commitDays,
  };

  static VibeSnapshot? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      if (j is! Map || j['r'] is! String) return null;
      return VibeSnapshot(
        repo: j['r'] as String,
        note: j['n'] == null ? null : VibeNote.parse(jsonEncode(j['n'])),
        runs: parseRuns(jsonEncode({'workflow_runs': j['u'] ?? []})),
        release: (j['b'] as num?)?.toInt() ?? 0,
        at: DateTime.tryParse('${j['a'] ?? ''}'),
        commitDays: [
          if (j['c'] case final List l)
            for (final d in l) '$d',
        ],
      );
    } catch (_) {
      return null;
    }
  }
}

/// What to show for a vibe project now.
class VibeState {
  const VibeState(
    this.kind, {
    this.text = '',
    this.build = 0,
    this.fraction = 0,
    this.left = Duration.zero,
  });
  final VibeKind kind;

  /// The question, or e.g. "Build 157 ready to test".
  final String text;
  final int build;

  /// Building: how far along (0..1) and about how long is left.
  final double fraction;
  final Duration left;

  /// Needs you (turns the light yellow).
  bool get needsYou =>
      kind == VibeKind.question ||
      kind == VibeKind.render ||
      kind == VibeKind.failed ||
      kind == VibeKind.ready;
}

/// [tested]: the newest build you said you tried (or have installed).
/// [renders]: how many renders wait for you ([renderTitle] the newest).
VibeState vibeState(
  VibeSnapshot s, {
  required int tested,
  DateTime? now,
  int renders = 0,
  String renderTitle = '',
}) {
  final note = s.note;
  if (note != null && note.asks) {
    return VibeState(VibeKind.question, text: note.question.trim());
  }
  if (renders > 0) {
    return VibeState(VibeKind.render, text: renderTitle, build: renders);
  }
  final runs = s.runs;
  // A failure counts until a newer run works. A branch check that failed
  // is skipped once a newer main build exists (build 273).
  bool superseded(RunInfo r) =>
      !r.isMain && runs.any((m) => m.isMain && m.number > r.number);
  final latest = runs.where((r) => !superseded(r)).firstOrNull;
  if (latest != null && latest.done && latest.conclusion == 'failure') {
    return VibeState(
      VibeKind.failed,
      text: 'Build failed (run ${latest.number})',
      build: latest.number,
    );
  }
  // A build to test comes first; its live bar shows beside it.
  if (s.release > 0 && s.release > tested) {
    return VibeState(
      VibeKind.ready,
      text: 'Build ${s.release} ready to test',
      build: s.release,
    );
  }
  final running = runs.where((r) => !r.done).toList();
  if (running.isNotEmpty) {
    final r = running.last;
    final past = [
      for (final x in runs)
        if (x.done && x.ok && x.took != null) x.took!,
    ];
    final usual = past.isEmpty
        ? const Duration(minutes: 8)
        : past.reduce((a, b) => a + b) ~/ past.length;
    final t = now ?? DateTime.now();
    final gone = r.started == null ? Duration.zero : t.difference(r.started!);
    final f = usual.inSeconds == 0
        ? 0.0
        : (gone.inSeconds / usual.inSeconds).clamp(0.02, 0.95);
    final left = usual - gone;
    return VibeState(
      VibeKind.building,
      text: 'Building',
      build: r.number,
      fraction: f.toDouble(),
      left: left.isNegative ? Duration.zero : left,
    );
  }
  if (note != null && note.state == 'working') {
    return const VibeState(VibeKind.working, text: 'Claude is working on it');
  }
  return const VibeState(VibeKind.quiet);
}
