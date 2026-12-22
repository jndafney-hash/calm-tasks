import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/task_logic.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

final now = DateTime(2026, 12, 21, 9);
DateTime day(int d) => DateTime(2026, 12, d);

TaskItem t(
  int id, {
  int? list,
  int? parent,
  DateTime? due,
  int? minutes,
  Priority p = Priority.none,
  DateTime? done,
  String title = 'task',
  String note = '',
}) => TaskItem(
  id: id,
  title: '$title $id',
  note: note,
  listId: list,
  parentId: parent,
  due: due,
  dueMinutes: minutes,
  priority: p,
  completedAt: done,
  createdAt: now,
);

void main() {
  test('buckets', () {
    expect(bucketFor(t(1, due: day(20)), now), Bucket.overdue);
    expect(bucketFor(t(1, due: day(20), done: now), now), Bucket.today);
    expect(bucketFor(t(1, due: day(21)), now), Bucket.today);
    expect(bucketFor(t(1, due: day(22)), now), Bucket.tomorrow);
    expect(bucketFor(t(1, due: day(28)), now), Bucket.upcoming);
    expect(bucketFor(t(1), now), Bucket.someday);
  });

  test('ordering: open first, then time, untimed last, then priority', () {
    final tasks = [
      t(1, due: day(21), done: now),
      t(2, due: day(21)),
      t(3, due: day(21), minutes: 600),
      t(4, due: day(21), p: Priority.high),
      t(5, due: day(21), minutes: 540),
    ]..sort(compareTasks);
    expect(tasks.map((x) => x.id), [5, 3, 4, 2, 1]);
  });

  test('home groups top-level tasks, hides old finished ones', () {
    final index = TaskIndex(const [], [
      t(1, due: day(21)),
      t(2, parent: 1, due: day(21)), // subtask: not on home
      t(3, due: day(19)),
      t(4, due: day(20), done: day(20)), // finished yesterday: hidden
      t(5),
      t(6, due: day(22)),
    ]);
    final home = index.home(now);
    expect(home.keys, [
      Bucket.overdue,
      Bucket.today,
      Bucket.tomorrow,
      Bucket.someday,
    ]);
    expect(home[Bucket.today]!.map((x) => x.id), [1]);
    expect(index.leftToday(now), 2);
  });

  test('list filter includes sub-lists', () {
    const lists = [
      TaskList(id: 1, name: 'Personal', color: 0),
      TaskList(id: 2, name: 'Home', color: 0, parentId: 1),
      TaskList(id: 3, name: 'Garden', color: 0, parentId: 2),
      TaskList(id: 4, name: 'Work', color: 0),
    ];
    final index = TaskIndex(lists, [
      t(1, list: 1, due: day(21)),
      t(2, list: 3, due: day(21)),
      t(3, list: 4, due: day(21)),
    ]);
    expect(index.listAndDescendants(1), {1, 2, 3});
    expect(index.home(now, listId: 1)[Bucket.today]!.map((x) => x.id), [1, 2]);
    expect(index.openCount(1), 2);
    expect(index.openCount(2), 1);
    expect(index.listPath(3).map((l) => l.name), [
      'Personal',
      'Home',
      'Garden',
    ]);
    expect(index.listTree().map((e) => (e.$1.id, e.$2)), [
      (1, 0),
      (2, 1),
      (3, 2),
      (4, 0),
    ]);
  });

  test('subtask tree, progress and ancestors', () {
    final index = TaskIndex(const [], [
      t(1),
      t(2, parent: 1, done: now),
      t(3, parent: 1),
      t(4, parent: 3),
      t(5, parent: 4),
    ]);
    expect(index.progress(1), (1, 2));
    expect(index.descendantsOf(1).map((x) => x.id), [2, 3, 4, 5]);
    expect(index.ancestorsOf(5).map((x) => x.id), [1, 3, 4]);
    expect(index.roots.map((x) => x.id), [1]);
  });

  test('search finds titles and notes, subtasks too', () {
    final index = TaskIndex(const [], [
      t(1, title: 'Buy milk'),
      t(2, parent: 1, title: 'oat', note: 'the MILK aisle'),
      t(3, title: 'Call mum'),
    ]);
    expect(index.search('milk').map((x) => x.id), [1, 2]);
    expect(index.search('  '), isEmpty);
  });

  test(
    'anytime tasks group by project or list, Lists order, Inbox last',
    () async {
      final store = TaskStore(MemoryTaskRepository());
      await store.load(seed: false);
      final home = await store.addList('Home');
      final trip = await store.addList('Trip', kind: ListKind.project);
      final flights = await store.addList(
        'Flights',
        parentId: trip.id,
        kind: ListKind.section,
      );
      final a = await store.addTask(title: 'Book seats', listId: flights.id);
      final b = await store.addTask(title: 'Fix tap', listId: home.id);
      final c = await store.addTask(title: 'Call mum');
      final d = await store.addTask(title: 'Pack', listId: trip.id);
      final groups = groupByHome(store.index, [a, b, c, d]);
      expect(groups.map((g) => g.$1?.name), ['Home', 'Trip', null]);
      expect(groups[1].$2.map((t) => t.title), ['Book seats', 'Pack']);
      expect(Bucket.someday.label, 'Anytime');
    },
  );

  test('project summaries for Projects mode', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: false);
    final trip = await store.addList('Trip', kind: ListKind.project);
    final sec = await store.addList(
      'Flights',
      parentId: trip.id,
      kind: ListKind.section,
    );
    await store.addTask(
      title: 'Late',
      listId: sec.id,
      due: DateTime(2026, 12, 19),
    );
    await store.addTask(
      title: 'Soon',
      listId: trip.id,
      due: DateTime(2026, 12, 24),
    );
    await store.addTask(
      title: 'Later',
      listId: trip.id,
      due: DateTime(2027, 2, 1),
    );
    final done = await store.addTask(title: 'Done', listId: trip.id);
    await store.toggleDone(done.id);
    await store.addList('Empty');
    final [t, e] = store.index.summaries(store.now);
    expect(t.list!.name, 'Trip');
    expect((t.open, t.done, t.overdue, t.dueSoon), (3, 1, 1, 1));
    expect(t.next!.title, 'Late');
    expect(t.progress, 0.25);
    expect(e.open, 0);
    expect(e.next, isNull);
  });

  test('archived projects leave Today, the calendar and Lists', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: false);
    final p = await store.addList('Old', kind: ListKind.project);
    final sec = await store.addList(
      'Part',
      parentId: p.id,
      kind: ListKind.section,
    );
    await store.addTask(
      title: 'Due',
      listId: sec.id,
      due: DateTime(2026, 12, 21),
    );
    await store.addTask(title: 'Mine', due: DateTime(2026, 12, 21));
    expect(store.index.leftToday(store.now), 2);
    await store.setArchived(p.id, true);
    final i = store.index;
    expect(i.leftToday(store.now), 1);
    expect(i.home(store.now).values.expand((x) => x).map((t) => t.title), [
      'Mine',
    ]);
    expect(i.summaries(store.now).map((s) => s.list?.name), [null]);
    expect(i.listTree(sections: true), isEmpty);
    expect(i.archivedLists.map((l) => l.name), ['Old']);
    await store.setArchived(p.id, false);
    expect(store.index.leftToday(store.now), 2);
    expect(store.index.archivedLists, isEmpty);
  });
}
