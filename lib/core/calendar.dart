/// Calendar maths and per-day task lookups. Pure Dart, unit-tested.
library;

import 'dates.dart';
import 'models.dart';
import 'task_logic.dart';

enum CalendarView { day, week, month }

extension CalendarViewLabel on CalendarView {
  String get label => switch (this) {
    CalendarView.day => 'Day',
    CalendarView.week => 'Week',
    CalendarView.month => 'Month',
  };
}

/// [firstWeekday] uses DateTime.weekday numbering (1 = Monday … 7 = Sunday).
DateTime weekStart(DateTime d, int firstWeekday) {
  final day = dayOf(d);
  final back = (day.weekday - firstWeekday) % 7;
  return DateTime(day.year, day.month, day.day - back);
}

/// The 7 days of the week holding [d].
List<DateTime> weekDays(DateTime d, int firstWeekday) {
  final s = weekStart(d, firstWeekday);
  return [for (var i = 0; i < 7; i++) DateTime(s.year, s.month, s.day + i)];
}

/// Whole weeks covering [month]'s month: 5 rows, or 6 when it needs them.
List<DateTime> monthGrid(DateTime month, int firstWeekday) {
  final first = DateTime(month.year, month.month, 1);
  final length = DateTime(month.year, month.month + 1, 0).day;
  final start = weekStart(first, firstWeekday);
  final lead = daysBetween(start, first);
  final rows = ((lead + length) / 7).ceil().clamp(5, 6);
  return [
    for (var i = 0; i < rows * 7; i++)
      DateTime(start.year, start.month, start.day + i),
  ];
}

/// [d] moved by [months], day clamped to the target month's length.
DateTime addMonths(DateTime d, int months) {
  final target = DateTime(d.year, d.month + months, 1);
  final len = DateTime(target.year, target.month + 1, 0).day;
  return DateTime(target.year, target.month, d.day > len ? len : d.day);
}

/// The day [view] lands on after one step forward (+1) or back (-1).
DateTime stepCalendar(DateTime d, CalendarView view, int dir) => switch (view) {
  CalendarView.day => DateTime(d.year, d.month, d.day + dir),
  CalendarView.week => DateTime(d.year, d.month, d.day + 7 * dir),
  CalendarView.month => addMonths(d, dir),
};

/// Heading for the period around [d]: "Monday, Dec 21", "Dec 21 – 27",
/// "Dec 28 – Jan 3", "December 2026".
String periodLabel(
  DateTime d,
  CalendarView view,
  int firstWeekday,
  DateTime now,
) {
  switch (view) {
    case CalendarView.day:
      final base = '${weekdayName(d)}, ${monthShort(d)} ${d.day}';
      return d.year == now.year ? base : '$base, ${d.year}';
    case CalendarView.week:
      final days = weekDays(d, firstWeekday);
      final a = days.first, b = days.last;
      final end = a.month == b.month ? '${b.day}' : '${monthShort(b)} ${b.day}';
      final range = '${monthShort(a)} ${a.day} – $end';
      return b.year == now.year && a.year == now.year
          ? range
          : '$range, ${b.year}';
    case CalendarView.month:
      return '${monthName(d)} ${d.year}';
  }
}

/// Every task (subtasks too) with a due date, by `yyyy-MM-dd`, each day
/// sorted. Finished tasks stay on their day.
Map<String, List<TaskItem>> tasksByDay(TaskIndex index) {
  final out = <String, List<TaskItem>>{};
  for (final t in index.tasks) {
    final due = t.due;
    if (due == null || index.isArchived(t)) continue;
    (out[dateKey(due)] ??= []).add(t);
  }
  for (final l in out.values) {
    l.sort(compareTasks);
  }
  return out;
}
