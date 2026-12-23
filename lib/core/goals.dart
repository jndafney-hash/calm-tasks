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
    this.done = false,
    this.created,
  });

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
    bool? done,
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
    done: done ?? this.done,
    created: created,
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
    if (done) 'done': true,
    if (created != null) 'at': dateKey(created!),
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
          for (final x in l)
            ?CheckIn.fromJson(x),
      ]..sort((a, b) => a.day.compareTo(b.day)),
      done: j['done'] == true,
      created: parseDateKey(j['at'] as String? ?? ''),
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
