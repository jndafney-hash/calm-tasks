import 'package:calm_tasks/core/habit_log.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final now = DateTime(2026, 12, 22, 10);

  test('durations, numbers and pace', () {
    expect(parseDuration('32:10'), 1930);
    expect(parseDuration('1:02:03'), 3723);
    expect(parseDuration('45'), 2700);
    expect(parseDuration('x'), isNull);
    expect(formatDuration(1930), '32:10');
    expect(formatDuration(3723), '1:02:03');
    expect(formatNumber(1.2), '1.2');
    expect(formatNumber(3), '3');
    expect(formatNumber(1.25), '1.25');
    expect(unitFor(1, 'glasses'), 'glass');
    expect(unitFor(1, 'pages'), 'page');
    expect(unitFor(2, 'glasses'), 'glasses');
    expect(unitFor(1, 'oz'), 'oz');

    final fit = defaultCategories()[1];
    final pace = Pace.of(fit.measures)!;
    final run = HabitEntry(
      id: 1,
      habitId: 1,
      day: now,
      at: now,
      values: {'f1': 1.0, 'f2': 580},
    );
    expect(pace.format(pace.secondsPer(run)!), '9:40 /mi');
    expect(pace.formatSpeed(pace.speed(run)!), '6.2 mph');
    expect(formatMeasure(fit.measures[0], 1.2), '1.2 mi');
    expect(decodeMeasures(encodeMeasures(fit.measures)), fit.measures);
    expect(decodeMeasures('nonsense'), isEmpty);
  });

  test('entries: glasses, runs with notes, deleting', () async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    expect(store.categories.map((c) => c.name), [
      'Hygiene',
      'Fitness',
      'Nutrition',
      'Education',
      'Mind',
    ]);
    final water = await store.addHabit(
      Habit(
        id: 0,
        name: 'Water',
        color: 0,
        createdAt: now,
        kind: HabitKind.amount,
        target: 64,
        unit: 'oz',
        step: 8,
        glass: true,
      ),
    );
    await store.tapHabit(water, now);
    await store.tapHabit(water, now);
    expect(store.habits.valueOn(water.id, now), 16);
    expect(store.entriesFor(water.id, day: now), hasLength(2));
    await store.undoLastAmount(water, now);
    expect(store.habits.valueOn(water.id, now), 8);
    // Deleting a mistaken glass, then Undo, puts it back at its time.
    final mistake = store.entriesFor(water.id, day: now).single;
    await store.deleteEntry(mistake);
    expect(store.habits.valueOn(water.id, now), 0);
    await store.restoreEntry(mistake);
    expect(store.habits.valueOn(water.id, now), 8);
    expect(store.entriesFor(water.id, day: now).single.at, mistake.at);

    final fitness = store.categories[1];
    final run = await store.addHabit(
      Habit(
        id: 0,
        name: 'Run',
        color: fitness.color,
        createdAt: now,
        categoryId: fitness.id,
        measures: fitness.measures,
      ),
    );
    final e = await store.addEntry(
      run,
      now,
      values: {'f1': 1.2, 'f2': 700},
      note: ' windy ',
    );
    expect(store.habits.doneOn(run, now), isTrue);
    expect(store.entriesFor(run.id).single.note, 'windy');
    await store.updateEntry(e, e.copyWith(values: {'f1': 1.3, 'f2': 700}));
    expect(store.entriesFor(run.id).single.number('f1'), 1.3);
    await store.deleteEntry(store.entriesFor(run.id).single);
    expect(store.habits.doneOn(run, now), isFalse);

    await store.deleteCategory(fitness.id);
    expect(store.habits.habit(run.id)!.categoryId, isNull);
  });

  test('version 4 database: categories seeded, entries stored', () async {
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    expect((await repo.loadCategories()), hasLength(5));
    final h = await repo.insertHabit(
      Habit(
        id: 0,
        name: 'Run',
        color: 1,
        createdAt: now,
        categoryId: 2,
        measures: defaultCategories()[1].measures,
        step: 0.5,
        glass: true,
      ),
    );
    final back = (await repo.loadHabits()).single;
    expect(back.measures, h.measures);
    expect(back.step, 0.5);
    expect(back.glass, isTrue);
    expect(back.categoryId, 2);
    await repo.insertEntry(
      HabitEntry(
        id: 0,
        habitId: h.id,
        day: now,
        at: now,
        values: {'f1': 2.5, 'f2': 'x'},
        note: 'good',
      ),
    );
    final e = (await repo.loadEntries()).single;
    expect(e.values, {'f1': 2.5, 'f2': 'x'});
    expect(e.note, 'good');
    await repo.deleteCategory(2);
    expect((await repo.loadHabits()).single.categoryId, isNull);
  });
}
