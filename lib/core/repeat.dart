import 'dates.dart';

/// How often a repeating task comes back.
enum RepeatUnit { day, week, month, year }

/// A repeating task's rule. Stored in `tasks.repeat` as compact text:
/// `d1` every day, `d3` every 3 days, `w1:1,3` every week on Mon + Wed
/// (ISO weekdays, Mon = 1), `w2` every 2 weeks, `m1:15` every month on
/// the 15th, `m1:-1` on the last day, `y1` every year (on the due date).
class Repeat {
  const Repeat(this.unit, {this.every = 1, this.weekdays = const {}, this.day});

  const Repeat.daily() : this(RepeatUnit.day);
  const Repeat.weekdaysOnly()
    : this(RepeatUnit.week, weekdays: const {1, 2, 3, 4, 5});

  final RepeatUnit unit;

  /// Every [every] units (≥ 1).
  final int every;

  /// Weekly only: which weekdays (1 = Mon … 7 = Sun). Empty = the due
  /// date's weekday.
  final Set<int> weekdays;

  /// Monthly only: day of the month (1–31), -1 = last day. Null = the due
  /// date's day.
  final int? day;

  String encode() {
    final u = switch (unit) {
      RepeatUnit.day => 'd',
      RepeatUnit.week => 'w',
      RepeatUnit.month => 'm',
      RepeatUnit.year => 'y',
    };
    final extra = switch (unit) {
      RepeatUnit.week when weekdays.isNotEmpty =>
        ':${(weekdays.toList()..sort()).join(',')}',
      RepeatUnit.month when day != null => ':$day',
      _ => '',
    };
    return '$u$every$extra';
  }

  /// Null for empty or broken text (a broken rule never stops a task
  /// loading: it just doesn't repeat).
  static Repeat? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    final m = RegExp(r'^([dwmy])(\d+)(?::(.*))?$').firstMatch(text);
    if (m == null) return null;
    final every = int.parse(m[2]!).clamp(1, 999);
    final rest = m[3];
    switch (m[1]) {
      case 'd':
        return Repeat(RepeatUnit.day, every: every);
      case 'w':
        final days = rest == null || rest.isEmpty
            ? <int>{}
            : rest
                  .split(',')
                  .map(int.tryParse)
                  .whereType<int>()
                  .where((d) => d >= 1 && d <= 7)
                  .toSet();
        return Repeat(RepeatUnit.week, every: every, weekdays: days);
      case 'm':
        final d = int.tryParse(rest ?? '');
        return Repeat(
          RepeatUnit.month,
          every: every,
          day: d == null || d == 0 || d < -1 || d > 31 ? null : d,
        );
      default:
        return Repeat(RepeatUnit.year, every: every);
    }
  }

  /// The occurrence after [from] (a day).
  DateTime nextAfter(DateTime from) {
    final f = dayOf(from);
    switch (unit) {
      case RepeatUnit.day:
        return addDays(f, every);
      case RepeatUnit.week:
        if (weekdays.isEmpty) return addDays(f, 7 * every);
        final days = weekdays.toList()..sort();
        for (final d in days) {
          if (d > f.weekday) return addDays(f, d - f.weekday);
        }
        final monday = addDays(f, 1 - f.weekday);
        return addDays(monday, 7 * every + days.first - 1);
      case RepeatUnit.month:
        final want = day ?? f.day;
        final m = DateTime(f.year, f.month + every);
        return _onDay(m.year, m.month, want);
      case RepeatUnit.year:
        return _onDay(f.year + every, f.month, f.day);
    }
  }

  /// The next occurrence strictly after [due] that is also after [today]:
  /// an overdue repeating task done late comes back in the future, not
  /// in the past.
  DateTime nextFrom(DateTime? due, DateTime today) {
    final t = dayOf(today);
    var d = nextAfter(due ?? t);
    var guard = 0;
    while (!d.isAfter(t) && guard++ < 5000) {
      d = nextAfter(d);
    }
    return d;
  }

  /// The first occurrence on or after [from]: where a new repeating task
  /// with no date (or a date the rule skips) starts.
  DateTime firstOnOrAfter(DateTime from) {
    final f = dayOf(from);
    return switch (unit) {
      RepeatUnit.week
          when weekdays.isNotEmpty && !weekdays.contains(f.weekday) =>
        nextAfter(f),
      RepeatUnit.month when day != null && _onDay(f.year, f.month, day!) != f =>
        _onDay(f.year, f.month, day!).isAfter(f)
            ? _onDay(f.year, f.month, day!)
            : nextAfter(f),
      _ => f,
    };
  }

  String label({DateTime? due}) {
    final n = every;
    String each(String one, String many) =>
        n == 1 ? 'Every $one' : 'Every $n $many';
    switch (unit) {
      case RepeatUnit.day:
        return each('day', 'days');
      case RepeatUnit.week:
        final days = weekdays.toList()..sort();
        if (n == 1 && days.length == 5 && days.last == 5) {
          return 'Every weekday';
        }
        if (n == 1 && days.length == 2 && days.first == 6) {
          return 'Every weekend';
        }
        if (n == 1 && days.length == 7) return 'Every day';
        final base = each('week', 'weeks');
        if (days.isEmpty) return base;
        return '$base on ${days.map((d) => _wd[d - 1]).join(', ')}';
      case RepeatUnit.month:
        final base = each('month', 'months');
        final d = day ?? due?.day;
        if (d == null) return base;
        return d == -1 ? '$base on the last day' : '$base on the ${ordinal(d)}';
      case RepeatUnit.year:
        final base = each('year', 'years');
        if (due == null) return base;
        return '$base on ${monthShort(due)} ${due.day}';
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Repeat && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// [d] plus [n] days, by calendar (safe across clock changes).
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

String ordinal(int n) {
  final t = n % 100;
  if (t >= 11 && t <= 13) return '${n}th';
  return '$n${switch (n % 10) {
    1 => 'st',
    2 => 'nd',
    3 => 'rd',
    _ => 'th',
  }}';
}

int _daysIn(int y, int m) => DateTime(y, m + 1, 0).day;

/// [day] of month y/m, clamped to the month's length (-1 = last day).
DateTime _onDay(int y, int m, int day) {
  final n = _daysIn(y, m);
  return DateTime(y, m, day == -1 ? n : day.clamp(1, n));
}
