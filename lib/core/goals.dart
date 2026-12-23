/// Habit goals: a measurable target ("Weigh 180 lb") reached through
/// habit categories (Nutrition, Exercise) and single habits. Pure Dart.
library;

import 'calendar.dart';
import 'dates.dart';
import 'habits.dart';

/// One reading toward a goal ("192 lb on Dec 20").
class CheckIn {
  const CheckIn(this.day, this.value);
  final DateTime day;
  final double value;

  Map<String, Object?> toJson() => {'d': dateKey(day), 'v': value};

  static CheckIn? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = parseDateKey(j['d'] as String? ?? '');
    final v = j['v'];
    if (d == null || v is! num) return null;
    return CheckIn(d, v.toDouble());
  }
}

/// A regular check-in on a goal: how it's going, in words, pictures,
/// videos or files, with an optional reading.
class GoalLog {
  const GoalLog({
    required this.at,
    this.note = '',
    this.files = const [],
    this.value,
  });
  final DateTime at;
  final String note;
  final List<String> files;
  final double? value;

  DateTime get day => dayOf(at);

  Map<String, Object?> toJson() => {
    'at': at.millisecondsSinceEpoch,
    if (note.isNotEmpty) 'n': note,
    if (files.isNotEmpty) 'f': files,
    'v': ?value,
  };

  static GoalLog? fromJson(Object? j) {
    if (j is! Map || j['at'] is! int) return null;
    return GoalLog(
      at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      note: j['n'] as String? ?? '',
      files: [
        if (j['f'] case final List l)
          for (final x in l)
            if (x is String) x,
      ],
      value: (j['v'] as num?)?.toDouble(),
    );
  }
}

/// How often to check in: days apart (7 = weekly), 0 = never. Months
/// count as 30 days.
const checkInChoices = <(int, String)>[
  (0, 'Off'),
  (1, 'Daily'),
  (7, 'Weekly'),
  (14, 'Every 2 weeks'),
  (30, 'Monthly'),
];

String everyLabel(int days) {
  for (final (d, l) in checkInChoices) {
    if (d == days) return l;
  }
  return days % 7 == 0 ? 'Every ${days ~/ 7} weeks' : 'Every $days days';
}

/// A smaller win on the way ("195 lb · First 5 down").
class Milestone {
  const Milestone(this.value, [this.name = '']);
  final double value;
  final String name;

  Map<String, Object?> toJson() => {'v': value, if (name.isNotEmpty) 'n': name};

  static Milestone? fromJson(Object? j) {
    if (j is! Map || j['v'] is! num) return null;
    return Milestone((j['v'] as num).toDouble(), j['n'] as String? ?? '');
  }
}

class HabitGoal {
  const HabitGoal({
    required this.id,
    required this.name,
    this.unit = '',
    this.start,
    this.target,
    this.due,
    this.categoryIds = const [],
    this.habitIds = const [],
    this.checkIns = const [],
    this.milestones = const [],
    this.done = false,
    this.created,
    this.every = 0,
    this.logs = const [],
    this.inspiration = const [],
  });

  /// Check in every this many days (0 = no check-ins).
  final int every;

  /// Check-ins, oldest first.
  final List<GoalLog> logs;

  /// Pictures that keep you going.
  final List<String> inspiration;

  /// When the next check-in is due: [every] days after the last one;
  /// the first one is due right away. Null if check-ins are off.
  DateTime? nextCheckIn(DateTime today) {
    if (every <= 0 || done) return null;
    if (logs.isEmpty) return dayOf(today);
    return logs.last.day.add(Duration(days: every));
  }

  /// A check-in is due today (or overdue).
  bool checkInDue(DateTime today) {
    final n = nextCheckIn(today);
    return n != null && !n.isAfter(dayOf(today));
  }

  /// Check-ins made on [day].
  List<GoalLog> logsOn(DateTime day) => [
    for (final l in logs)
      if (l.day == dayOf(day)) l,
  ];

  /// Smaller wins between start and target, in the order you reach them.
  final List<Milestone> milestones;

  final String id;
  final String name;
  final String unit;

  /// Where you began and where you're headed. Either way round: losing
  /// (200 → 180) or gaining (5 → 10).
  final double? start;
  final double? target;

  /// Optional "by" date.
  final DateTime? due;

  /// Whole categories: new habits in them count too.
  final List<int> categoryIds;

  /// Single habits from anywhere.
  final List<int> habitIds;

  /// Oldest first.
  final List<CheckIn> checkIns;
  final bool done;
  final DateTime? created;

  bool get measurable => start != null && target != null && start != target;

  /// The latest reading, else where you started.
  double? get current => checkIns.isNotEmpty ? checkIns.last.value : start;

  /// 0…1 of the way from [start] to [target], from your check-ins.
  double get progress {
    if (!measurable || current == null) return 0;
    final p = (current! - start!) / (target! - start!);
    return p.clamp(0.0, 1.0);
  }

  /// "192 of 180 lb" style: how far is left.
  double? get left =>
      measurable && current != null ? (target! - current!).abs() : null;

  bool get _down => start != null && target != null && target! < start!;

  /// Whether [value] has got as far as [v] (works losing or gaining).
  bool _past(double value, double v) => _down ? value <= v : value >= v;

  /// Milestones sorted from first to reach to last.
  List<Milestone> get sortedMilestones => [...milestones]
    ..sort(
      (a, b) => _down ? b.value.compareTo(a.value) : a.value.compareTo(b.value),
    );

  bool reached(Milestone m) => current != null && _past(current!, m.value);

  /// The next milestone not yet reached, if any.
  Milestone? get nextMilestone =>
      sortedMilestones.where((m) => !reached(m)).firstOrNull;

  /// 0…1 along the way from start to target where [m] sits.
  double placeOf(Milestone m) => !measurable
      ? 0
      : ((m.value - start!) / (target! - start!)).clamp(0.0, 1.0);

  /// The day [m] was first reached, from the check-ins.
  DateTime? reachedOn(Milestone m) =>
      checkIns.where((c) => _past(c.value, m.value)).firstOrNull?.day;

  /// What going from [before] to [after] newly passes: milestones, and
  /// whether the target itself was reached.
  ({List<Milestone> milestones, bool target}) passed(
    double? before,
    double after,
  ) {
    bool newly(double v) =>
        _past(after, v) && (before == null || !_past(before, v));
    return (
      milestones: [
        for (final m in sortedMilestones)
          if (newly(m.value)) m,
      ],
      target: target != null && newly(target!),
    );
  }

  /// The habits that count: those in its categories plus the single ones.
  List<Habit> habitsIn(HabitIndex index) => [
    for (final h in index.active)
      if (categoryIds.contains(h.categoryId) || habitIds.contains(h.id)) h,
  ];

  HabitGoal copyWith({
    String? name,
    String? unit,
    double? start,
    double? target,
    DateTime? due,
    bool clearDue = false,
    List<int>? categoryIds,
    List<int>? habitIds,
    List<CheckIn>? checkIns,
    List<Milestone>? milestones,
    bool? done,
    int? every,
    List<GoalLog>? logs,
    List<String>? inspiration,
  }) => HabitGoal(
    id: id,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    start: start ?? this.start,
    target: target ?? this.target,
    due: clearDue ? null : (due ?? this.due),
    categoryIds: categoryIds ?? this.categoryIds,
    habitIds: habitIds ?? this.habitIds,
    checkIns: checkIns ?? this.checkIns,
    milestones: milestones ?? this.milestones,
    done: done ?? this.done,
    created: created,
    every: every ?? this.every,
    logs: logs ?? this.logs,
    inspiration: inspiration ?? this.inspiration,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    if (unit.isNotEmpty) 'u': unit,
    'start': ?start,
    'target': ?target,
    if (due != null) 'due': dateKey(due!),
    if (categoryIds.isNotEmpty) 'c': categoryIds,
    if (habitIds.isNotEmpty) 'h': habitIds,
    if (checkIns.isNotEmpty) 'ci': [for (final c in checkIns) c.toJson()],
    if (milestones.isNotEmpty) 'ms': [for (final m in milestones) m.toJson()],
    if (done) 'done': true,
    if (created != null) 'at': dateKey(created!),
    if (every > 0) 'ev': every,
    if (logs.isNotEmpty) 'lg': [for (final l in logs) l.toJson()],
    if (inspiration.isNotEmpty) 'insp': inspiration,
  };

  static HabitGoal? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    double? num_(Object? x) => x is num ? x.toDouble() : null;
    List<int> ints(Object? x) => [
      if (x is List)
        for (final v in x)
          if (v is int) v,
    ];
    return HabitGoal(
      id: j['id'] as String,
      name: j['n'] as String? ?? '',
      unit: j['u'] as String? ?? '',
      start: num_(j['start']),
      target: num_(j['target']),
      due: parseDateKey(j['due'] as String? ?? ''),
      categoryIds: ints(j['c']),
      habitIds: ints(j['h']),
      checkIns: [
        if (j['ci'] case final List l)
          for (final x in l) ?CheckIn.fromJson(x),
      ]..sort((a, b) => a.day.compareTo(b.day)),
      milestones: [
        if (j['ms'] case final List l)
          for (final x in l) ?Milestone.fromJson(x),
      ],
      done: j['done'] == true,
      created: parseDateKey(j['at'] as String? ?? ''),
      every: j['ev'] is int ? j['ev'] as int : 0,
      logs: [
        if (j['lg'] case final List l)
          for (final x in l) ?GoalLog.fromJson(x),
      ]..sort((a, b) => a.at.compareTo(b.at)),
      inspiration: [
        if (j['insp'] case final List l)
          for (final x in l)
            if (x is String) x,
      ],
    );
  }
}

/// This week for one group of a goal's habits: days with at least one
/// done, out of the days so far.
class WeekLine {
  const WeekLine(this.label, this.color, this.daysDone, this.daysSoFar);
  final String label;
  final int color;
  final int daysDone;
  final int daysSoFar;
}

/// "Nutrition 5/7 days · Exercise 3/4": per category (and one line for the
/// single habits), this week so far.
List<WeekLine> weekSummary(
  HabitGoal g,
  HabitIndex index,
  List<({int id, String name, int color})> categories,
  DateTime today, {
  int firstWeekday = DateTime.monday,
}) {
  final start = weekStart(today, firstWeekday);
  final days = [
    for (var d = start; !d.isAfter(today); d = d.add(const Duration(days: 1)))
      dayOf(d),
  ];
  WeekLine line(String label, int color, List<Habit> hs) => WeekLine(
    label,
    color,
    days.where((d) => hs.any((h) => index.doneOn(h, d))).length,
    days.length,
  );
  final out = <WeekLine>[];
  for (final c in categories) {
    if (!g.categoryIds.contains(c.id)) continue;
    final hs = [
      for (final h in index.active)
        if (h.categoryId == c.id) h,
    ];
    if (hs.isNotEmpty) out.add(line(c.name, c.color, hs));
  }
  final singles = [
    for (final h in index.active)
      if (g.habitIds.contains(h.id) && !g.categoryIds.contains(h.categoryId)) h,
  ];
  for (final h in singles) {
    out.add(line(h.name, h.color, [h]));
  }
  return out;
}
