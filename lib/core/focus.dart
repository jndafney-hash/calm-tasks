/// The focus timer. Pure Dart: the time on screen is always worked out
/// from wall-clock end times, so it stays right while the app is closed.
library;

import 'dart:convert';

/// One finished stretch of focus, kept for "time focused" totals.
class FocusSession {
  const FocusSession({
    required this.id,
    required this.startedAt,
    required this.minutes,
    this.taskId,
    this.listId,
  });

  final int id;
  final int? taskId;

  /// The task's list (or project) when it ran, so project totals still
  /// count after the task is deleted.
  final int? listId;
  final DateTime startedAt;
  final int minutes;

  FocusSession copyWith({int? id}) => FocusSession(
    id: id ?? this.id,
    taskId: taskId,
    listId: listId,
    startedAt: startedAt,
    minutes: minutes,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'task_id': taskId,
    'list_id': listId,
    'started_at': startedAt.millisecondsSinceEpoch,
    'minutes': minutes,
  };

  static FocusSession fromRow(Map<String, Object?> r) => FocusSession(
    id: r['id']! as int,
    taskId: r['task_id'] as int?,
    listId: r['list_id'] as int?,
    startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at']! as int),
    minutes: (r['minutes'] as int?) ?? 0,
  );
}

/// Focus and break lengths.
class FocusPlan {
  const FocusPlan(this.focus, this.rest);
  final int focus;
  final int rest;

  static const presets = [
    FocusPlan(25, 5),
    FocusPlan(50, 10),
    FocusPlan(15, 3),
  ];

  String get label => '$focus / $rest';
}

enum FocusPhase { focus, rest }

/// A running (or paused) timer. Saved as JSON in prefs so it survives
/// the app being closed.
class FocusRun {
  const FocusRun({
    required this.plan,
    required this.phase,
    required this.phaseStart,
    required this.round,
    this.end,
    this.pausedLeft,
    this.taskId,
    this.focusedBefore = Duration.zero,
  });

  /// Starts a focus phase now.
  factory FocusRun.start(FocusPlan plan, DateTime now, {int? taskId}) =>
      FocusRun(
        plan: plan,
        phase: FocusPhase.focus,
        phaseStart: now,
        end: now.add(Duration(minutes: plan.focus)),
        round: 1,
        taskId: taskId,
      );

  final FocusPlan plan;
  final FocusPhase phase;
  final DateTime phaseStart;

  /// When this phase ends (null while paused).
  final DateTime? end;

  /// Time left, while paused.
  final Duration? pausedLeft;

  /// Focus rounds so far (this one included).
  final int round;
  final int? taskId;

  /// Focus time before the last pause in this phase.
  final Duration focusedBefore;

  bool get paused => end == null;

  Duration get length =>
      Duration(minutes: phase == FocusPhase.focus ? plan.focus : plan.rest);

  Duration left(DateTime now) {
    if (paused) return pausedLeft ?? Duration.zero;
    final d = end!.difference(now);
    return d.isNegative ? Duration.zero : d;
  }

  bool over(DateTime now) => !paused && !now.isBefore(end!);

  /// 0 → 1 through this phase.
  double progress(DateTime now) {
    final total = length.inMilliseconds;
    if (total == 0) return 1;
    return (1 - left(now).inMilliseconds / total).clamp(0.0, 1.0);
  }

  /// Focus time spent in this phase so far (0 in a break).
  Duration focused(DateTime now) =>
      phase == FocusPhase.focus ? length - left(now) : Duration.zero;

  FocusRun pause(DateTime now) =>
      paused ? this : _copy(end: null, pausedLeft: left(now), clearEnd: true);

  FocusRun resume(DateTime now) => !paused
      ? this
      : _copy(end: now.add(pausedLeft ?? Duration.zero), clearPaused: true);

  /// The next phase, starting [now]: focus → break, break → next focus.
  FocusRun next(DateTime now) {
    final toRest = phase == FocusPhase.focus;
    return FocusRun(
      plan: plan,
      phase: toRest ? FocusPhase.rest : FocusPhase.focus,
      phaseStart: now,
      end: now.add(Duration(minutes: toRest ? plan.rest : plan.focus)),
      round: toRest ? round : round + 1,
      taskId: taskId,
    );
  }

  FocusRun _copy({
    DateTime? end,
    Duration? pausedLeft,
    bool clearEnd = false,
    bool clearPaused = false,
  }) => FocusRun(
    plan: plan,
    phase: phase,
    phaseStart: phaseStart,
    end: clearEnd ? null : (end ?? this.end),
    pausedLeft: clearPaused ? null : (pausedLeft ?? this.pausedLeft),
    round: round,
    taskId: taskId,
    focusedBefore: focusedBefore,
  );

  String toJson() => jsonEncode({
    'f': plan.focus,
    'r': plan.rest,
    'phase': phase.name,
    'start': phaseStart.millisecondsSinceEpoch,
    'end': end?.millisecondsSinceEpoch,
    'left': pausedLeft?.inMilliseconds,
    'round': round,
    'task': taskId,
  });

  /// Null for empty or broken text.
  static FocusRun? parse(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map<String, Object?>;
      DateTime? t(Object? v) =>
          v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
      return FocusRun(
        plan: FocusPlan(j['f']! as int, j['r']! as int),
        phase: FocusPhase.values.byName(j['phase']! as String),
        phaseStart: t(j['start'])!,
        end: t(j['end']),
        pausedLeft: j['left'] == null
            ? null
            : Duration(milliseconds: j['left']! as int),
        round: j['round']! as int,
        taskId: j['task'] as int?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// "25:00", "1:05:09".
String formatTimer(Duration d) {
  final s = d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// "1 h 20 min", "45 min".
String formatFocusMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}
