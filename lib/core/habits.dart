/// Habits: models and rules (what's due on a day, done, streaks, day
/// progress). Pure Dart. The Android reminder code (Reminders.kt /
/// WidgetDb.kt) repeats [HabitIndex.dueOn]: change both together.
library;

import 'calendar.dart';
import 'dates.dart';
import 'habit_log.dart';

/// Stored as its index: only append.
enum HabitKind {
  /// Done or not ("Meditate").
  check,

  /// Reach an amount ("Drink 8 glasses").
  amount,
}

/// Stored as its index: only append.
enum HabitRepeat {
  daily,

  /// On chosen weekdays ([Habit.weekdays]).
  weekdays,

  /// [Habit.times] times a week, any days.
  perWeek,

  /// [Habit.times] times a month, any days.
  perMonth,
}

class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.color,
    required this.createdAt,
    this.icon = 0,
    this.kind = HabitKind.check,
    this.target = 1,
    this.unit = '',
    this.repeat = HabitRepeat.daily,
    this.weekdays = 0x7F,
    this.times = 3,
    this.reminderMinutes,
    this.sortOrder = 0,
    this.archived = false,
    this.categoryId,
    this.measures = const [],
    this.step = 1,
    this.glass = false,
  });

  final int id;
  final String name;
  final int color;
  final int icon;
  final HabitKind kind;

  /// Amount that counts as done (1 for check habits).
  final double target;
  final String unit;
  final HabitRepeat repeat;

  /// Bit 0 = Monday … bit 6 = Sunday (for [HabitRepeat.weekdays]).
  final int weekdays;

  /// For [HabitRepeat.perWeek] / [HabitRepeat.perMonth].
  final int times;

  /// Reminder time of day in minutes, or null for none.
  final int? reminderMinutes;
  final int sortOrder;
  final bool archived;
  final DateTime createdAt;

  /// [HabitCategory] id, or null for none.
  final int? categoryId;

  /// Fields asked for when logging (distance, time, pages…).
  final List<Measure> measures;

  /// How much one tap adds to an amount habit (1 glass, 8 oz…).
  final double step;

  /// Shown as a glass that fills up (water).
  final bool glass;

  /// Logging means filling in fields, not just a tap.
  bool get hasMeasures => measures.isNotEmpty;

  bool get isAmount => kind == HabitKind.amount;
  double get goal => isAmount ? target : 1;

  bool onWeekday(int weekday) => weekdays & (1 << (weekday - 1)) != 0;

  Habit copyWith({
    int? id,
    String? name,
    int? color,
    int? icon,
    HabitKind? kind,
    double? target,
    String? unit,
    HabitRepeat? repeat,
    int? weekdays,
    int? times,
    Object? reminderMinutes = _keep,
    int? sortOrder,
    DateTime? createdAt,
    bool? archived,
    Object? categoryId = _keep,
    List<Measure>? measures,
    double? step,
    bool? glass,
  }) => Habit(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    icon: icon ?? this.icon,
    kind: kind ?? this.kind,
    target: target ?? this.target,
    unit: unit ?? this.unit,
    repeat: repeat ?? this.repeat,
    weekdays: weekdays ?? this.weekdays,
    times: times ?? this.times,
    reminderMinutes: identical(reminderMinutes, _keep)
        ? this.reminderMinutes
        : reminderMinutes as int?,
    sortOrder: sortOrder ?? this.sortOrder,
    archived: archived ?? this.archived,
    createdAt: createdAt ?? this.createdAt,
    categoryId: identical(categoryId, _keep)
        ? this.categoryId
        : categoryId as int?,
    measures: measures ?? this.measures,
    step: step ?? this.step,
    glass: glass ?? this.glass,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'kind': kind.index,
    'target': target,
    'unit': unit,
    'repeat': repeat.index,
    'weekdays': weekdays,
    'times': times,
    'reminder_minutes': reminderMinutes,
    'sort_order': sortOrder,
    'archived': archived ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
    'category_id': categoryId,
    'measures': encodeMeasures(measures),
    'step': step,
    'glass': glass ? 1 : 0,
  };

  static Habit fromRow(Map<String, Object?> r) => Habit(
    id: r['id']! as int,
    name: r['name']! as String,
    color: r['color']! as int,
    icon: (r['icon'] as int?) ?? 0,
    kind: HabitKind.values[(r['kind'] as int?) ?? 0],
    target: ((r['target'] as num?) ?? 1).toDouble(),
    unit: (r['unit'] as String?) ?? '',
    repeat: HabitRepeat.values[(r['repeat'] as int?) ?? 0],
    weekdays: (r['weekdays'] as int?) ?? 0x7F,
    times: (r['times'] as int?) ?? 3,
    reminderMinutes: r['reminder_minutes'] as int?,
    sortOrder: (r['sort_order'] as int?) ?? 0,
    archived: (r['archived'] as int?) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
    categoryId: r['category_id'] as int?,
    measures: decodeMeasures(r['measures'] as String?),
    step: ((r['step'] as num?) ?? 1).toDouble(),
    glass: (r['glass'] as int?) == 1,
  );
}

const Object _keep = Object();

/// How much of a habit was done on a day.
class HabitLog {
  const HabitLog(this.habitId, this.day, this.value);
  final int habitId;
  final DateTime day;
  final double value;

  Map<String, Object?> toRow() => {
    'habit_id': habitId,
    'day': dateKey(day),
    'value': value,
  };

  static HabitLog fromRow(Map<String, Object?> r) => HabitLog(
    r['habit_id']! as int,
    parseDateKey(r['day']! as String) ?? DateTime(2000),
    ((r['value'] as num?) ?? 0).toDouble(),
  );
}

/// "Every day", "Mon, Wed, Fri", "3 times a week"…
String repeatLabel(Habit h) => switch (h.repeat) {
  HabitRepeat.daily => 'Every day',
  HabitRepeat.weekdays => switch (h.weekdays & 0x7F) {
    0x7F => 'Every day',
    0x1F => 'Weekdays',
    0x60 => 'Weekends',
    final m => [
      for (var d = 1; d <= 7; d++)
        if (m & (1 << (d - 1)) != 0) weekdayShort(DateTime(2024, 1, d)),
    ].join(', '),
  },
  HabitRepeat.perWeek => '${h.times} time${h.times == 1 ? '' : 's'} a week',
  HabitRepeat.perMonth => '${h.times} time${h.times == 1 ? '' : 's'} a month',
};

/// "3", "2.5": amounts without a pointless ".0".
String formatAmount(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

/// Lookups over every habit and log.
class HabitIndex {
  HabitIndex(this.habits, List<HabitLog> logs) {
    for (final l in logs) {
      (_logs[l.habitId] ??= {})[dateKey(l.day)] = l.value;
    }
  }

  final List<Habit> habits;
  final _logs = <int, Map<String, double>>{};

  /// Active habits, in order.
  List<Habit> get active => habits.where((h) => !h.archived).toList()
    ..sort(
      (a, b) => a.sortOrder != b.sortOrder
          ? a.sortOrder.compareTo(b.sortOrder)
          : a.id.compareTo(b.id),
    );

  Habit? habit(int id) {
    for (final h in habits) {
      if (h.id == id) return h;
    }
    return null;
  }

  double valueOn(int habitId, DateTime day) =>
      _logs[habitId]?[dateKey(day)] ?? 0;

  bool doneOn(Habit h, DateTime day) => valueOn(h.id, day) >= h.goal;

  /// Days done in [from]..[to] (inclusive).
  int doneBetween(Habit h, DateTime from, DateTime to) {
    final m = _logs[h.id];
    if (m == null) return 0;
    final a = dateKey(from), b = dateKey(to);
    var n = 0;
    for (final MapEntry(:key, :value) in m.entries) {
      if (key.compareTo(a) >= 0 && key.compareTo(b) <= 0 && value >= h.goal) {
        n++;
      }
    }
    return n;
  }

  /// Whether [h] belongs on [day]'s list. Weekly / monthly habits show
  /// every day until the period's count is reached (and on the days they
  /// were done). Nothing before the habit was made.
  bool dueOn(Habit h, DateTime day, {int firstWeekday = DateTime.monday}) {
    if (h.archived || daysBetween(h.createdAt, day) < 0) return false;
    switch (h.repeat) {
      case HabitRepeat.daily:
        return true;
      case HabitRepeat.weekdays:
        return h.onWeekday(day.weekday);
      case HabitRepeat.perWeek:
      case HabitRepeat.perMonth:
        if (doneOn(h, day)) return true;
        final (from, to) = _period(h, day, firstWeekday);
        return doneBetween(h, from, to) < h.times;
    }
  }

  (DateTime, DateTime) _period(Habit h, DateTime day, int firstWeekday) {
    if (h.repeat == HabitRepeat.perMonth) {
      return (
        DateTime(day.year, day.month, 1),
        DateTime(day.year, day.month + 1, 0),
      );
    }
    final s = weekStart(day, firstWeekday);
    return (s, s.add(const Duration(days: 6)));
  }

  /// Habits for [day], in order.
  List<Habit> dueList(DateTime day, {int firstWeekday = DateTime.monday}) => [
    for (final h in active)
      if (dueOn(h, day, firstWeekday: firstWeekday)) h,
  ];

  /// (done, due) for [day]'s habits.
  (int, int) dayProgress(DateTime day, {int firstWeekday = DateTime.monday}) {
    final due = dueList(day, firstWeekday: firstWeekday);
    return (due.where((h) => doneOn(h, day)).length, due.length);
  }

  /// Current streak: days in a row (daily / weekday habits, counting only
  /// scheduled days) or periods in a row (weekly / monthly). Today, or the
  /// current period, counts once done but doesn't break the streak yet.
  int streak(Habit h, DateTime today, {int firstWeekday = DateTime.monday}) {
    final start = dayOf(h.createdAt);
    switch (h.repeat) {
      case HabitRepeat.daily:
      case HabitRepeat.weekdays:
        var n = 0;
        var d = dayOf(today);
        if (!doneOn(h, d)) d = d.subtract(const Duration(days: 1));
        for (var guard = 0; guard < 3660; guard++) {
          if (daysBetween(start, d) < 0) break;
          final scheduled =
              h.repeat == HabitRepeat.daily || h.onWeekday(d.weekday);
          if (scheduled) {
            if (!doneOn(h, d)) break;
            n++;
          } else if (doneOn(h, d)) {
            n++;
          }
          d = DateTime(d.year, d.month, d.day - 1);
        }
        return n;
      case HabitRepeat.perWeek:
      case HabitRepeat.perMonth:
        var n = 0;
        var (from, to) = _period(h, dayOf(today), firstWeekday);
        if (doneBetween(h, from, to) < h.times) {
          (from, to) = _period(
            h,
            from.subtract(const Duration(days: 1)),
            firstWeekday,
          );
        }
        for (var guard = 0; guard < 600; guard++) {
          if (daysBetween(start, to) < 0) break;
          if (doneBetween(h, from, to) < h.times) break;
          n++;
          (from, to) = _period(
            h,
            from.subtract(const Duration(days: 1)),
            firstWeekday,
          );
        }
        return n;
    }
  }

  /// How much of the goal [day] got, 0–1 (amounts count partly).
  double share(Habit h, DateTime day) {
    final v = valueOn(h.id, day);
    if (v <= 0) return 0;
    return (v / h.goal).clamp(0.0, 1.0);
  }

  /// Habit strength, 0–1: a slow average of recent due days (or weeks /
  /// months), so one missed day dips it a little instead of resetting it.
  /// Today (or this period) counts once done but never pulls it down.
  double strength(
    Habit h,
    DateTime today, {
    int firstWeekday = DateTime.monday,
  }) {
    final end = dayOf(today);
    var d = dayOf(h.createdAt);
    final earliest = DateTime(end.year - 2, end.month, end.day);
    if (d.isBefore(earliest)) d = earliest;
    var score = 0.0;
    switch (h.repeat) {
      case HabitRepeat.daily:
      case HabitRepeat.weekdays:
        const k = 0.93;
        while (!d.isAfter(end)) {
          final scheduled =
              h.repeat == HabitRepeat.daily || h.onWeekday(d.weekday);
          final got = share(h, d);
          final isToday = daysBetween(d, end) == 0;
          if ((scheduled && !isToday) || got > 0) {
            final next = score * k + got * (1 - k);
            // An extra (unscheduled) day only helps.
            if (scheduled || next > score) score = next;
          }
          d = DateTime(d.year, d.month, d.day + 1);
        }
      case HabitRepeat.perWeek:
      case HabitRepeat.perMonth:
        final k = h.repeat == HabitRepeat.perWeek ? 0.82 : 0.6;
        var (from, to) = _period(h, d, firstWeekday);
        while (!from.isAfter(end)) {
          final got = (doneBetween(h, from, to) / h.times).clamp(0.0, 1.0);
          final current = !to.isBefore(end);
          final next = score * k + got * (1 - k);
          if (!current || next > score) score = next;
          (from, to) = _period(
            h,
            to.add(const Duration(days: 1)),
            firstWeekday,
          );
        }
    }
    return score.clamp(0.0, 1.0);
  }

  /// The longest streak ever (same units as [streak]).
  int bestStreak(
    Habit h,
    DateTime today, {
    int firstWeekday = DateTime.monday,
  }) {
    final end = dayOf(today);
    var d = dayOf(h.createdAt);
    var best = 0, run = 0;
    switch (h.repeat) {
      case HabitRepeat.daily:
      case HabitRepeat.weekdays:
        for (var guard = 0; guard < 3660 && !d.isAfter(end); guard++) {
          final scheduled =
              h.repeat == HabitRepeat.daily || h.onWeekday(d.weekday);
          if (doneOn(h, d)) {
            run++;
          } else if (scheduled && daysBetween(d, end) != 0) {
            run = 0;
          }
          if (run > best) best = run;
          d = DateTime(d.year, d.month, d.day + 1);
        }
      case HabitRepeat.perWeek:
      case HabitRepeat.perMonth:
        var (from, to) = _period(h, d, firstWeekday);
        for (var guard = 0; guard < 600 && !from.isAfter(end); guard++) {
          if (doneBetween(h, from, to) >= h.times) {
            run++;
          } else if (to.isBefore(end)) {
            run = 0;
          }
          if (run > best) best = run;
          (from, to) = _period(
            h,
            to.add(const Duration(days: 1)),
            firstWeekday,
          );
        }
    }
    return best;
  }

  /// Share done for each weekday (index 0 = Monday) over the last
  /// [weeks] weeks: of the days it was scheduled (every day for weekly /
  /// monthly habits). Null where it never came up.
  List<double?> weekdayRates(Habit h, DateTime today, {int weeks = 26}) {
    final end = dayOf(today);
    var d = end.subtract(Duration(days: weeks * 7 - 1));
    final created = dayOf(h.createdAt);
    if (d.isBefore(created)) d = created;
    final due = List.filled(7, 0.0);
    final got = List.filled(7, 0.0);
    while (!d.isAfter(end)) {
      final w = d.weekday - 1;
      final scheduled = switch (h.repeat) {
        HabitRepeat.weekdays => h.onWeekday(d.weekday),
        _ => true,
      };
      final isToday = daysBetween(d, end) == 0;
      final s = share(h, d);
      if ((scheduled && !isToday) || s > 0) {
        due[w]++;
        got[w] += s;
      }
      d = DateTime(d.year, d.month, d.day + 1);
    }
    return [for (var i = 0; i < 7; i++) due[i] == 0 ? null : got[i] / due[i]];
  }

  /// Done count per week for the last [weeks] weeks, oldest first.
  List<int> weeklyCounts(
    Habit h,
    DateTime today, {
    int weeks = 12,
    int firstWeekday = DateTime.monday,
  }) {
    final start = weekStart(dayOf(today), firstWeekday);
    return [
      for (var i = weeks - 1; i >= 0; i--)
        doneBetween(
          h,
          start.subtract(Duration(days: 7 * i)),
          start.subtract(Duration(days: 7 * i - 6)),
        ),
    ];
  }

  /// "day", "week" or "month": what a streak counts.
  String streakUnit(Habit h) => switch (h.repeat) {
    HabitRepeat.perWeek => 'week',
    HabitRepeat.perMonth => 'month',
    _ => 'day',
  };

  /// "12 days", "3 weeks"…
  String streakLabel(Habit h, int n) {
    final unit = streakUnit(h);
    return '$n $unit${n == 1 ? '' : 's'}';
  }
}
