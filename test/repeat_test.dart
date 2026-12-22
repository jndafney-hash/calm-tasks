import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime d(int m, int day, [int y = 2026]) => DateTime(y, m, day);

  test('encode / decode round trip, broken text is null', () {
    for (final r in [
      const Repeat.daily(),
      const Repeat(RepeatUnit.day, every: 3),
      const Repeat.weekdaysOnly(),
      const Repeat(RepeatUnit.week, every: 2),
      const Repeat(RepeatUnit.month, day: -1),
      const Repeat(RepeatUnit.month, every: 3, day: 15),
      const Repeat(RepeatUnit.year),
    ]) {
      expect(Repeat.decode(r.encode()), r);
    }
    expect(Repeat.decode('x1'), isNull);
    expect(Repeat.decode(''), isNull);
    expect(Repeat.decode('w1:9,1')!.weekdays, {1});
  });

  test('next dates', () {
    // Dec 21 2026 is a Monday.
    expect(const Repeat.daily().nextAfter(d(12, 31)), DateTime(2027, 1, 1));
    expect(const Repeat.weekdaysOnly().nextAfter(d(12, 25)), d(12, 28));
    expect(const Repeat.weekdaysOnly().nextAfter(d(12, 21)), d(12, 22));
    expect(
      const Repeat(
        RepeatUnit.week,
        every: 2,
        weekdays: {1, 4},
      ).nextAfter(d(12, 24)),
      DateTime(2027, 1, 4),
    );
    expect(const Repeat(RepeatUnit.week).nextAfter(d(12, 21)), d(12, 28));
    expect(
      const Repeat(RepeatUnit.month, day: 31).nextAfter(d(1, 31)),
      d(2, 28),
    );
    expect(
      const Repeat(RepeatUnit.month, day: 31).nextAfter(d(2, 28)),
      d(3, 31),
    );
    expect(
      const Repeat(RepeatUnit.month, day: -1).nextAfter(d(3, 31)),
      d(4, 30),
    );
    expect(
      const Repeat(RepeatUnit.year).nextAfter(DateTime(2028, 2, 29)),
      DateTime(2029, 2, 28),
    );
    // Done late: comes back after today.
    expect(const Repeat.daily().nextFrom(d(12, 10), d(12, 21)), d(12, 22));
    // Done early: from its own date.
    expect(const Repeat.daily().nextFrom(d(12, 25), d(12, 21)), d(12, 26));
    expect(
      const Repeat(RepeatUnit.month, day: 1).firstOnOrAfter(d(12, 21)),
      DateTime(2027, 1, 1),
    );
    expect(const Repeat.weekdaysOnly().firstOnOrAfter(d(12, 26)), d(12, 28));
  });

  test('labels', () {
    expect(const Repeat.daily().label(), 'Every day');
    expect(const Repeat.weekdaysOnly().label(), 'Every weekday');
    expect(
      const Repeat(RepeatUnit.week, every: 2, weekdays: {1, 4}).label(),
      'Every 2 weeks on Mon, Thu',
    );
    expect(
      const Repeat(RepeatUnit.month, day: 1).label(),
      'Every month on the 1st',
    );
    expect(
      const Repeat(RepeatUnit.month, day: -1).label(),
      'Every month on the last day',
    );
    expect(
      const Repeat(RepeatUnit.year).label(due: d(3, 3)),
      'Every year on Mar 3',
    );
  });

  test('ticking a repeating task keeps a record and moves it on', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: false);
    final t = await store.addTask(
      title: 'Pay rent',
      repeat: const Repeat(RepeatUnit.month, day: 1),
    );
    expect(t.due, DateTime(2027, 1, 1));
    final sub = await store.addTask(title: 'Check bank', parentId: t.id);
    await store.toggleDone(sub.id);
    await store.toggleDone(t.id);
    final moved = store.index.task(t.id)!;
    expect(moved.isDone, isFalse);
    expect(moved.due, DateTime(2027, 2, 1));
    expect(store.index.task(sub.id)!.isDone, isFalse);
    final roll = store.rolls.value!;
    final record = store.index.task(roll.record)!;
    expect(
      (record.isDone, record.due, record.repeat),
      (true, DateTime(2027, 1, 1), null),
    );
    await store.undoRoll(roll);
    expect(store.index.task(roll.record), isNull);
    expect(store.index.task(t.id)!.due, DateTime(2027, 1, 1));
    expect(store.index.task(sub.id)!.isDone, isTrue);
  });

  test('a repeating task ticked elsewhere (widget) rolls on load', () async {
    final repo = MemoryTaskRepository();
    final store = TaskStore(repo, clock: () => DateTime(2026, 12, 21, 9));
    await store.load(seed: false);
    final t = await store.addTask(
      title: 'Water plants',
      repeat: const Repeat.daily(),
    );
    await repo.updateTasks([
      t.copyWith(completedAt: DateTime(2026, 12, 21, 8)),
    ]);
    await store.load();
    expect(store.index.task(t.id)!.due, DateTime(2026, 12, 22));
    expect(store.index.tasks.where((x) => x.isDone).length, 1);
  });
}
