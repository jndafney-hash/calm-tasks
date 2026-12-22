import 'package:calm_tasks/core/calendar.dart';
import 'package:calm_tasks/core/dates.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/task_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 21, 9); // a Monday

  test('week start for Monday- and Sunday-first weeks', () {
    expect(
      weekStart(DateTime(2026, 12, 23, 15), DateTime.monday),
      DateTime(2026, 12, 21),
    );
    expect(
      weekStart(DateTime(2026, 12, 23), DateTime.sunday),
      DateTime(2026, 12, 20),
    );
    expect(
      weekStart(DateTime(2026, 12, 20), DateTime.sunday),
      DateTime(2026, 12, 20),
    );
    expect(
      weekDays(DateTime(2026, 12, 31), DateTime.monday).last,
      DateTime(2027, 1, 3),
    );
  });

  test('month grid covers the month in whole weeks', () {
    final dec = monthGrid(DateTime(2026, 12, 21), DateTime.monday);
    expect(dec.length % 7, 0);
    expect(dec.first, DateTime(2026, 11, 30));
    expect(dec.contains(DateTime(2026, 12, 31)), isTrue);
    expect(dec.length, 35);
    // Feb 2026 starts on a Sunday: Sunday-first fits it in 4 rows, but we
    // always show at least 5.
    final feb = monthGrid(DateTime(2026, 2, 1), DateTime.sunday);
    expect(feb.first, DateTime(2026, 2, 1));
    expect(feb.length, 35);
    // A month needing 6 rows (Aug 2026, Monday-first: starts Saturday).
    final aug = monthGrid(DateTime(2026, 8, 1), DateTime.monday);
    expect(aug.length, 42);
    expect(aug.last, DateTime(2026, 9, 6));
  });

  test('stepping and month clamping', () {
    expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(addMonths(DateTime(2026, 12, 15), 1), DateTime(2027, 1, 15));
    expect(
      stepCalendar(DateTime(2026, 12, 31), CalendarView.day, 1),
      DateTime(2027, 1, 1),
    );
    expect(
      stepCalendar(DateTime(2026, 12, 21), CalendarView.week, -1),
      DateTime(2026, 12, 14),
    );
  });

  test('period labels', () {
    expect(
      periodLabel(
        DateTime(2026, 12, 21),
        CalendarView.day,
        DateTime.monday,
        now,
      ),
      'Monday, Dec 21',
    );
    expect(
      periodLabel(
        DateTime(2026, 12, 23),
        CalendarView.week,
        DateTime.monday,
        now,
      ),
      'Dec 21 – 27',
    );
    expect(
      periodLabel(
        DateTime(2026, 12, 30),
        CalendarView.week,
        DateTime.monday,
        now,
      ),
      'Dec 28 – Jan 3, 2027',
    );
    expect(
      periodLabel(
        DateTime(2026, 12, 5),
        CalendarView.month,
        DateTime.monday,
        now,
      ),
      'December 2026',
    );
  });

  test('tasks by day include subtasks and finished tasks', () {
    TaskItem t(int id, {int? parent, DateTime? due, DateTime? done, int? m}) =>
        TaskItem(
          id: id,
          title: 't$id',
          parentId: parent,
          due: due,
          dueMinutes: m,
          completedAt: done,
          createdAt: now,
        );
    final index = TaskIndex(const [], [
      t(1, due: DateTime(2026, 12, 21)),
      t(2, parent: 1, due: DateTime(2026, 12, 21), m: 600),
      t(3, due: DateTime(2026, 12, 21), done: now),
      t(4),
      t(5, due: DateTime(2026, 12, 24)),
    ]);
    final byDay = tasksByDay(index);
    expect(byDay.keys.toSet(), {'2026-12-21', '2026-12-24'});
    expect(byDay[dateKey(DateTime(2026, 12, 21))]!.map((x) => x.id), [2, 1, 3]);
  });
}
