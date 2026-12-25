/// Where the next build is on CI (GitHub Actions), from the public runs
/// list. Pure Dart.
library;

import 'dart:convert';

class RunInfo {
  const RunInfo({
    required this.number,
    required this.branch,
    required this.status,
    this.conclusion,
    this.started,
    this.updated,
    this.title = '',
    this.id = 0,
  });

  /// Build 342: GitHub's run id (for its steps).
  final int id;

  /// The commit's first line (GitHub's `display_title`).
  final String title;
  final int number;
  final String branch;
  final String status;
  final String? conclusion;
  final DateTime? started;
  final DateTime? updated;

  bool get done => status == 'completed';
  bool get ok => conclusion == 'success';
  bool get isMain => branch == 'main';

  Duration? get took =>
      started == null || updated == null ? null : updated!.difference(started!);
}

/// The `workflow_runs` of GitHub's runs list, newest first; [] if odd.
List<RunInfo> parseRuns(String body) {
  try {
    final j = jsonDecode(body);
    final runs = j is Map ? j['workflow_runs'] : null;
    if (runs is! List) return const [];
    return [
      for (final r in runs)
        if (r is Map && r['run_number'] is int)
          RunInfo(
            number: r['run_number'] as int,
            branch: '${r['head_branch'] ?? ''}',
            status: '${r['status'] ?? ''}',
            conclusion: r['conclusion'] as String?,
            started: DateTime.tryParse('${r['run_started_at'] ?? ''}'),
            updated: DateTime.tryParse('${r['updated_at'] ?? ''}'),
            title: '${r['display_title'] ?? ''}'.split('\n').first.trim(),
            id: r['id'] is int ? r['id'] as int : 0,
          ),
    ]..sort((a, b) => b.number.compareTo(a.number));
  } catch (_) {
    return const [];
  }
}

/// A build's change list from its commit title, for projects that publish
/// no Test Run cases: "Build 7: a, b; c" → [a, b, c] (a plain title stays
/// one line). Merges and status notes give nothing.
List<String> changesFromTitle(String title) {
  var t = title.trim();
  if (t.isEmpty ||
      t.startsWith('Merge ') ||
      RegExp(
        r'^(Status|Calm Tasks status)\b',
        caseSensitive: false,
      ).hasMatch(t)) {
    return const [];
  }
  t = t.replaceFirst(RegExp(r'^(Build|Update) \d+\s*[:\-–]\s*'), '');
  final parts = t.split(RegExp(r';\s*|,\s+(?=[A-Za-z])'));
  String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  return [
    for (final p in parts)
      if (p.trim().length > 2) cap(p.trim()),
  ];
}

/// A project's public `changelog.json` ({builds: [{build, title,
/// changes: [...]}]}): build → its changes (the title if none). {} if odd.
Map<int, List<String>> parseChangelog(String raw) {
  try {
    final j = jsonDecode(raw);
    final builds = j is Map ? j['builds'] : null;
    if (builds is! List) return const {};
    final out = <int, List<String>>{};
    for (final b in builds) {
      if (b is! Map || b['build'] is! int) continue;
      final changes = [
        if (b['changes'] case final List l)
          for (final c in l)
            if (c is String && c.trim().isNotEmpty) c.trim(),
      ];
      final title = '${b['title'] ?? ''}'.trim();
      out[b['build'] as int] = changes.isNotEmpty
          ? changes
          : [if (title.isNotEmpty) title];
    }
    return out;
  } catch (_) {
    return const {};
  }
}

enum BuildStage {
  idle,

  /// Sent to Claude; the code is being written (no CI run yet).
  working,
  checking,
  building,
  ready,
  failed,
}

class BuildProgress {
  const BuildProgress(
    this.stage, {
    this.build = 0,
    this.fraction = 0,
    this.left = Duration.zero,
  });
  final BuildStage stage;

  /// The build number it will be.
  final int build;

  /// 0..1 of the whole way (check run, then the main build).
  final double fraction;
  final Duration left;

  bool get running =>
      stage == BuildStage.working ||
      stage == BuildStage.checking ||
      stage == BuildStage.building;

  /// When it should be ready, for "ready around 3:42 PM".
  DateTime eta(DateTime now) => now.add(left);
}

/// Build 336: what a moving build's live line shows: % done (never 100
/// until GitHub says so), minutes left, when it should be done, and
/// whether it's running past the usual time (the bar holds near the end).
({int percent, int minutesLeft, DateTime doneAt, bool slow}) liveNumbers(
  BuildProgress p,
  DateTime now,
) {
  final pct = (p.fraction * 100).floor().clamp(1, 99);
  final left = p.left.inMinutes.clamp(1, 999);
  return (
    percent: pct,
    minutesLeft: left,
    doneAt: now.add(Duration(minutes: left)),
    slow: p.fraction >= 0.97,
  );
}

/// How long a send usually takes to become a build, from past ones
/// (minutes); 45 min if none known yet.
Duration usualTurnaround(List<int> minutes) {
  final t = [
    for (final m in minutes)
      if (m > 0 && m < 24 * 60) m,
  ];
  if (t.isEmpty) return const Duration(minutes: 45);
  t.sort();
  return Duration(minutes: t[t.length ~/ 2]);
}

Duration _avg(Iterable<RunInfo> runs) {
  final t = [
    for (final r in runs)
      if (r.done && r.ok && r.took != null && r.took! > Duration.zero) r.took!,
  ].take(5).toList();
  if (t.isEmpty) return const Duration(minutes: 9);
  return t.reduce((a, b) => a + b) ~/ t.length;
}

/// Each change runs twice: a check on its branch, then main, whose run
/// number is the build. Times come from recent runs.
///
/// [sentAt] / [sentFor]: the last send to Claude and the build it's for.
/// Before any CI run for it, it's [BuildStage.working], timed by
/// [turnaround] (how long sends usually take, send to ready build).
BuildProgress buildProgress(
  List<RunInfo> runs, {
  required int current,
  required DateTime now,
  DateTime? sentAt,
  int sentFor = 0,
  Duration turnaround = const Duration(minutes: 45),
}) {
  final p = _ci(runs, current: current, now: now);
  if (p.stage != BuildStage.idle && p.stage != BuildStage.ready) return p;
  if (p.stage == BuildStage.ready && p.build >= sentFor) return p;
  final latest = runs.isEmpty ? 0 : runs.first.number;
  if (sentAt == null || sentFor <= current || sentFor <= latest) return p;
  final done = now.difference(sentAt);
  if (done.isNegative || done > const Duration(hours: 12)) return p;
  final f = (done.inSeconds / turnaround.inSeconds).clamp(0.02, 0.6);
  var left = turnaround - done;
  // Taking longer than usual: keep a few minutes ahead, never "0".
  if (left < const Duration(minutes: 5)) left = const Duration(minutes: 5);
  return BuildProgress(
    BuildStage.working,
    build: sentFor,
    fraction: f,
    left: left,
  );
}

BuildProgress _ci(
  List<RunInfo> runs, {
  required int current,
  required DateTime now,
}) {
  final check = _avg(runs.where((r) => !r.isMain));
  final make = _avg(runs.where((r) => r.isMain));
  final total = check + make;
  Duration since(RunInfo r) =>
      r.started == null ? Duration.zero : now.difference(r.started!);
  BuildProgress at(int build, Duration done) {
    final f = (done.inSeconds / total.inSeconds).clamp(0.02, 0.97);
    final left = total - done;
    return BuildProgress(
      BuildStage.checking,
      build: build,
      fraction: f,
      left: left < const Duration(minutes: 1)
          ? const Duration(minutes: 1)
          : left,
    );
  }

  final main = runs.where((r) => r.isMain).firstOrNull;
  final branch = runs.where((r) => !r.isMain).firstOrNull;
  // A newer check than the last main build: that change is on its way.
  if (branch != null &&
      (main == null || branch.number > main.number) &&
      branch.number >= current) {
    if (!branch.done) return at(branch.number + 1, since(branch));
    if (!branch.ok) {
      return BuildProgress(BuildStage.failed, build: branch.number + 1);
    }
    final p = at(branch.number + 1, check);
    return BuildProgress(
      BuildStage.building,
      build: p.build,
      fraction: p.fraction,
      left: p.left,
    );
  }
  if (main != null && main.number > current) {
    if (!main.done) {
      final p = at(main.number, check + since(main));
      return BuildProgress(
        BuildStage.building,
        build: main.number,
        fraction: p.fraction,
        left: p.left,
      );
    }
    return main.ok
        ? BuildProgress(BuildStage.ready, build: main.number, fraction: 1)
        : BuildProgress(BuildStage.failed, build: main.number);
  }
  return const BuildProgress(BuildStage.idle);
}

/// Every build newer than [current] that's on its way or out, newest
/// first (Claude often has a few going at once): each branch check is
/// build number + 1, then main makes it. A failure only shows if it's
/// the newest.
List<BuildProgress> buildsInFlight(
  List<RunInfo> runs, {
  required int current,
  required DateTime now,
}) {
  final check = _avg(runs.where((r) => !r.isMain));
  final make = _avg(runs.where((r) => r.isMain));
  final total = check + make;
  Duration since(RunInfo r) =>
      r.started == null ? Duration.zero : now.difference(r.started!);
  BuildProgress at(BuildStage st, int b, Duration done) {
    final f = total.inSeconds == 0
        ? 0.02
        : (done.inSeconds / total.inSeconds).clamp(0.02, 0.97);
    final left = total - done;
    return BuildProgress(
      st,
      build: b,
      fraction: f.toDouble(),
      left: left < const Duration(minutes: 1)
          ? const Duration(minutes: 1)
          : left,
    );
  }

  final mains = {for (final r in runs.where((r) => r.isMain)) r.number: r};
  final out = <int, BuildProgress>{};
  for (final r in runs) {
    final b = r.isMain ? r.number : r.number + 1;
    if (b <= current || out.containsKey(b)) continue;
    if (!r.isMain && mains.containsKey(b)) continue;
    // A passed branch check is only "on its way" for a few minutes: some
    // projects run checks that never go to main, or main takes another
    // number (a newer main run means it already went). Else it would
    // show "Building" for good.
    // Build 273: a branch check that failed doesn't count once a newer
    // build went to main (Claude's test runs aren't your builds).
    if (!r.isMain && r.done && !r.ok && mains.keys.any((m) => m > r.number)) {
      continue;
    }
    if (!r.isMain &&
        r.done &&
        r.ok &&
        (mains.keys.any((m) => m > r.number) ||
            (r.updated ?? r.started) == null ||
            now.difference((r.updated ?? r.started)!) >
                const Duration(minutes: 10))) {
      continue;
    }
    final BuildProgress p;
    if (r.isMain) {
      p = !r.done
          ? at(BuildStage.building, b, check + since(r))
          : r.ok
          ? BuildProgress(BuildStage.ready, build: b, fraction: 1)
          : BuildProgress(BuildStage.failed, build: b);
    } else {
      p = !r.done
          ? at(BuildStage.checking, b, since(r))
          : r.ok
          ? at(BuildStage.building, b, check)
          : BuildProgress(BuildStage.failed, build: b);
    }
    out[b] = p;
  }
  final list = out.values.toList()..sort((a, b) => b.build.compareTo(a.build));
  return [
    for (final (i, p) in list.indexed)
      if (p.stage != BuildStage.failed || i == 0) p,
  ];
}

/// The build a change sent now would come in, from the runs list (newest
/// first): every change makes two runs, its branch check then main, and
/// main's number is the build. A check still running (or passed and not
/// yet on main) has the next main number taken already. 0 = not known.
int nextBuildFromRuns(List<RunInfo> runs) {
  if (runs.isEmpty) return 0;
  final latest = runs.first;
  if (!latest.isMain && (!latest.done || latest.ok)) return latest.number + 3;
  return latest.number + 2;
}
