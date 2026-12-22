import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Tue 22 Dec 2026.
  final now = DateTime(2026, 12, 22, 9);
  final made = DateTime(2026, 11, 1);
  Habit h(
    int id, {
    HabitRepeat repeat = HabitRepeat.daily,
    int weekdays = 0x7F,
    int times = 3,
    HabitKind kind = HabitKind.check,
    double target = 1,
  }) => Habit(
    id: id,
    name: 'h$id',
    color: 0,
    createdAt: made,
    repeat: repeat,
    weekdays: weekdays,
    times: times,
    kind: kind,
    target: target,
  );
  DateTime d(int day) => DateTime(2026, 12, day);

  test('face mask on Mondays shows only on Mondays', () {
    final mask = h(1, repeat: HabitRepeat.weekdays, weekdays: 1); // Monday
    final face = h(2);
    final ix = HabitIndex([mask, face], const []);
    expect(ix.dueList(d(21)).map((x) => x.id), [1, 2]); // Monday
    expect(ix.dueList(d(22)).map((x) => x.id), [2]); // Tuesday
    expect(repeatLabel(mask), 'Mon');
    expect(
      repeatLabel(h(3, repeat: HabitRepeat.weekdays, weekdays: 0x1F)),
      'Weekdays',
    );
  });

  test('weekly habits drop off once the week is done', () {
    final gym = h(1, repeat: HabitRepeat.perWeek, times: 2);
    final logs = [HabitLog(1, d(21), 1), HabitLog(1, d(22), 1)];
    final ix = HabitIndex([gym], logs);
    expect(ix.dueOn(gym, d(22)), isTrue); // done that day, still shown
    expect(ix.dueOn(gym, d(23)), isFalse); // 2 of 2 this week
    expect(ix.dueOn(gym, d(28)), isTrue); // next week
  });

  test('not shown before it was made', () {
    final ix = HabitIndex([h(1)], const []);
    expect(ix.dueOn(h(1), DateTime(2026, 10, 30)), isFalse);
  });

  test('streaks count scheduled days and periods', () {
    final daily = h(1);
    final mondays = h(2, repeat: HabitRepeat.weekdays, weekdays: 1);
    final weekly = h(3, repeat: HabitRepeat.perWeek, times: 1);
    final logs = [
      for (final x in [19, 20, 21]) HabitLog(1, d(x), 1),
      HabitLog(2, d(7), 1),
      HabitLog(2, d(14), 1),
      HabitLog(2, d(21), 1),
      HabitLog(3, d(9), 1),
      HabitLog(3, d(16), 1),
    ];
    final ix = HabitIndex([daily, mondays, weekly], logs);
    // Today not done yet: the streak still stands.
    expect(ix.streak(daily, now), 3);
    expect(ix.streak(mondays, now), 3);
    expect(ix.streak(weekly, now), 2);
    expect(ix.streakLabel(weekly, 2), '2 weeks');
  });

  test('day progress and amount habits', () {
    final water = h(1, kind: HabitKind.amount, target: 8);
    final ix = HabitIndex(
      [water, h(2)],
      [HabitLog(1, d(22), 8), HabitLog(2, d(22), 0.5)],
    );
    expect(ix.doneOn(water, d(22)), isTrue);
    expect(ix.dayProgress(d(22)), (1, 2));
    expect(formatAmount(2.5), '2.5');
    expect(formatAmount(8), '8');
  });

  test('strength, best streak, weekdays, weekly counts', () {
    final daily = h(1);
    final logs = [
      // Every day 1–14 Dec, then a gap, then 18–21.
      for (var i = 1; i <= 14; i++) HabitLog(1, d(i), 1),
      for (var i = 18; i <= 21; i++) HabitLog(1, d(i), 1),
    ];
    final ix = HabitIndex([daily], logs);
    final s = ix.strength(daily, d(22));
    expect(s, greaterThan(0.3));
    expect(s, lessThan(1));
    // Today undone doesn't pull it down; done today pushes it up.
    final ix2 = HabitIndex([daily], [...logs, HabitLog(1, d(22), 1)]);
    expect(ix2.strength(daily, d(22)), greaterThan(s));
    // Missing a day dips it, but only a little.
    final ix3 = HabitIndex([daily], logs);
    expect(ix3.strength(daily, d(23)), greaterThan(s * 0.9));
    expect(ix.bestStreak(daily, d(22)), 14);
    expect(ix.streak(daily, d(22)), 4);
    final rates = ix.weekdayRates(daily, d(22), weeks: 4);
    expect(rates.length, 7);
    expect(rates.every((r) => r == null || (r >= 0 && r <= 1)), isTrue);
    final weeks = ix.weeklyCounts(daily, d(22), weeks: 4);
    expect(weeks.length, 4);
    expect(weeks.last, 1); // Mon 21 Dec (Tue 22 not done yet)
    expect(weeks.reduce((a, b) => a + b), lessThanOrEqualTo(18));
    // An empty habit is weak, a never-done weekly one too.
    final weekly = h(2, repeat: HabitRepeat.perWeek, times: 2);
    expect(HabitIndex([weekly], const []).strength(weekly, d(22)), 0);
  });

  test('store: tap habits, details survive undo', () async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    final water = await store.addHabit(
      Habit(
        id: 0,
        name: 'Water',
        color: 0,
        createdAt: now,
        kind: HabitKind.amount,
        target: 2,
      ),
    );
    await store.tapHabit(water, now);
    expect(store.habits.valueOn(water.id, now), 1);
    await store.tapHabit(water, now);
    expect(store.habits.doneOn(water, now), isTrue);
    await store.tapHabit(water, now);
    expect(store.habits.valueOn(water.id, now), 3); // past the goal is fine
    await store.undoLastAmount(water, now);
    expect(store.habits.valueOn(water.id, now), 2);

    final t = await store.addTask(title: 'Call plumber');
    await store.addField(
      t.id,
      FieldKind.phone,
      '(555) 010-2030',
      label: 'Plumber',
    );
    await store.addField(t.id, FieldKind.website, 'https://www.example.com/');
    expect(store.fieldKinds(t.id), {FieldKind.phone, FieldKind.website});
    final gone = await store.deleteTask(t.id);
    expect(store.fieldsFor(t.id), isEmpty);
    await store.restore(gone);
    expect(store.fieldsFor(t.id).map((f) => f.display), [
      '(555) 010-2030',
      'example.com',
    ]);
    final found = store.index.search(
      '010-2030',
      extra: store.tasksWithFieldMatching('010-2030'),
    );
    expect(found.map((x) => x.id), [t.id]);
  });

  test('field links and checks', () {
    expect(
      fieldUri(FieldKind.phone, '(555) 010-2030').toString(),
      'tel:5550102030',
    );
    expect(fieldUri(FieldKind.email, 'a@b.co').toString(), 'mailto:a@b.co');
    expect(
      fieldUri(FieldKind.website, 'example.com/docs').toString(),
      'https://example.com/docs',
    );
    expect(
      fieldUri(FieldKind.address, '1 Main St').toString(),
      'geo:0,0?q=1+Main+St',
    );
    expect(validateField(FieldKind.email, 'nope'), isNotNull);
    expect(validateField(FieldKind.website, 'example.com'), isNull);
    expect(validateField(FieldKind.phone, '12'), isNotNull);
  });
}
