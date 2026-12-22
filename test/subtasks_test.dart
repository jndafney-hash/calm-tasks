import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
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
}
