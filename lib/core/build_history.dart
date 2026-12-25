/// Build 342: a CI run's steps (for the build rings) and every finished
/// build of an app (for History and revert). Pure Dart.
library;

import 'dart:convert';

import 'build_progress.dart';

class JobStep {
  const JobStep(
    this.name,
    this.status, {
    this.conclusion,
    this.started,
    this.completed,
  });
  final String name;
  final String status;
  final String? conclusion;
  final DateTime? started;
  final DateTime? completed;

  bool get done => status == 'completed';
  bool get ok => done && (conclusion == 'success' || conclusion == 'skipped');
  bool get failed => done && conclusion == 'failure';
  bool get running => status == 'in_progress';

  /// How long it took (so far, if [now] and still running).
  Duration? took({DateTime? now}) {
    final s = started;
    if (s == null) return null;
    final e = completed ?? (running ? now : null);
    return e?.difference(s);
  }
}

/// The steps of a run's jobs (GitHub's `/actions/runs/<id>/jobs`), the
/// housekeeping ones left out. [] if odd.
List<JobStep> parseSteps(String body) {
  try {
    final j = jsonDecode(body);
    final jobs = j is Map ? j['jobs'] : null;
    if (jobs is! List) return const [];
    return [
      for (final job in jobs)
        if (job is Map && job['steps'] is List)
          for (final st in job['steps'] as List)
            if (st is Map &&
                st['name'] is String &&
                !_noise(st['name'] as String))
              JobStep(
                (st['name'] as String).trim(),
                '${st['status'] ?? ''}',
                conclusion: st['conclusion'] as String?,
                started: DateTime.tryParse('${st['started_at'] ?? ''}'),
                completed: DateTime.tryParse('${st['completed_at'] ?? ''}'),
              ),
    ];
  } catch (_) {
    return const [];
  }
}

bool _noise(String n) =>
    n == 'Set up job' || n == 'Complete job' || n.startsWith('Post ');

/// "1:02" / "12:40" / "1:05:00".
String stepTime(Duration d) {
  final s = d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// One finished build on main.
class BuildRecord {
  const BuildRecord(this.build, {this.at, this.ok = true, this.title = ''});
  final int build;
  final DateTime? at;
  final bool ok;
  final String title;

  Map<String, Object?> toJson() => {
    'b': build,
    if (at != null) 'a': at!.toIso8601String(),
    if (!ok) 'x': 1,
    if (title.isNotEmpty) 't': title,
  };

  static BuildRecord? fromJson(Object? j) => j is Map && j['b'] is num
      ? BuildRecord(
          (j['b'] as num).toInt(),
          at: DateTime.tryParse('${j['a'] ?? ''}'),
          ok: j['x'] != 1,
          title: '${j['t'] ?? ''}',
        )
      : null;
}

/// [old] plus the finished main runs in [runs], newest first, at most
/// [keep].
List<BuildRecord> mergeBuildRecords(
  List<BuildRecord> old,
  List<RunInfo> runs, {
  int keep = 200,
}) {
  final by = {for (final r in old) r.build: r};
  for (final r in runs) {
    if (!r.isMain || !r.done || r.number <= 0) continue;
    if (r.conclusion == 'cancelled') continue;
    by[r.number] = BuildRecord(
      r.number,
      at: r.updated ?? r.started,
      ok: r.ok,
      title: r.title,
    );
  }
  final out = by.values.toList()..sort((a, b) => b.build - a.build);
  return out.length > keep ? out.sublist(0, keep) : out;
}

List<BuildRecord> decodeBuildRecords(Object? j) => [
  if (j is List)
    for (final e in j) ?BuildRecord.fromJson(e),
];

/// What Claude is asked to do to go back to [build].
String revertPrompt({
  required String app,
  required String repo,
  required int build,
  required int current,
  required Map<int, List<String>> undone,
}) {
  final lines = [
    'Revert $app ($repo) to build $build, please.',
    '',
    'Make a new build whose app works exactly like build $build did '
        '(Android can\'t install an older build number, so this has to be '
        'a new build). I\'m on build $current now.',
    'Keep any database/schema migrations and saved-data formats added '
        'since $build so my data still opens. Keep the .calm files and '
        'Test Run cases.',
  ];
  if (undone.isNotEmpty) {
    lines
      ..add('')
      ..add('This undoes:');
    for (final e in undone.entries) {
      lines.add(
        '- ${e.key}: ${e.value.isEmpty ? '(no notes)' : e.value.join('; ')}',
      );
    }
  }
  return lines.join('\n');
}
