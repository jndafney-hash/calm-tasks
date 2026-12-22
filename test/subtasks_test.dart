import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/widgets/copy_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reorder subtasks and make one a task of its own', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final list = await store.addList('Work');
    final p = await store.addTask(title: 'Plan trip', listId: list.id);
    final a = await store.addTask(title: 'Flights', parentId: p.id);
    final b = await store.addTask(title: 'Hotel', parentId: p.id);
    final c = await store.addTask(title: 'Car', parentId: p.id);
    final deep = await store.addTask(title: 'Compare prices', parentId: c.id);

    await store.reorderSubtasks(p.id, [c.id, a.id, b.id]);
    expect(store.index.childrenOf(p.id).map((t) => t.title), [
      'Car',
      'Flights',
      'Hotel',
    ]);

    await store.makeTopLevel(c.id);
    final car = store.index.task(c.id)!;
    expect(car.parentId, isNull);
    expect(car.listId, list.id);
    expect(store.index.childrenOf(p.id).map((t) => t.title), [
      'Flights',
      'Hotel',
    ]);
    // Its own subtasks come along.
    expect(store.index.childrenOf(c.id).single.id, deep.id);
    expect(store.index.task(deep.id)!.listId, list.id);
  });

  test('reorder lists, top level and inside a folder', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final a = await store.addList('Home');
    final b = await store.addList('Work');
    final c = await store.addList('Errands');
    final x = await store.addList('Bills', parentId: a.id);
    final y = await store.addList('Garden', parentId: a.id);
    await store.reorderLists(null, [c.id, a.id, b.id]);
    expect(store.index.subLists(null).map((l) => l.name), [
      'Errands',
      'Home',
      'Work',
    ]);
    await store.reorderLists(a.id, [y.id, x.id]);
    expect(store.index.subLists(a.id).map((l) => l.name), ['Garden', 'Bills']);
    // A list from another level is ignored.
    await store.reorderLists(null, [x.id, b.id]);
    expect(store.index.list(x.id)!.parentId, a.id);
  });

  test('a task as text, with notes and nested subtasks', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final p = await store.addTask(title: 'Plan trip', note: 'Lisbon, May');
    final a = await store.addTask(title: 'Flights', parentId: p.id);
    await store.addTask(title: 'Hotel', parentId: p.id);
    await store.addTask(title: 'Window seat', parentId: a.id);
    await store.toggleDone(a.id);
    expect(
      taskAsText(store.index, store.index.task(p.id)!),
      'Plan trip\n\nLisbon, May\n\n[x] Flights\n  [x] Window seat\n[ ] Hotel',
    );
  });
}
