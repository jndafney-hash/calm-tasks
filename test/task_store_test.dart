import 'package:calm_tasks/core/task_logic.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 21, 9);
  late MemoryTaskRepository repo;
  late TaskStore store;
  late int changes;

  setUp(() async {
    repo = MemoryTaskRepository();
    changes = 0;
    store = TaskStore(repo, clock: () => now, onChanged: () async => changes++);
    await store.load();
  });

  test('first run seeds lists, a sub-list and a welcome task', () async {
    await store.load(seed: true);
    final names = store.index.listTree().map((e) => e.$1.name).toList();
    expect(names, ['Personal', 'Home', 'Work', 'Errands']);
    final welcome = store.index.roots.firstWhere(
      (t) => t.title.startsWith('Say'),
    );
    expect(store.index.childrenOf(welcome.id), hasLength(3));
    expect(store.index.home(now)[Bucket.today], isNotEmpty);
  });

  test('subtasks take their parent\'s list', () async {
    final l = await store.addList('Work');
    final parent = await store.addTask(
      title: ' Report ',
      listId: l.id,
      due: now,
    );
    final sub = await store.addTask(title: 'Charts', parentId: parent.id);
    expect(parent.title, 'Report');
    expect(parent.due, DateTime(2026, 12, 21));
    expect(sub.listId, l.id);
    expect(changes, 3);
  });

  test(
    'finishing a task finishes its subtasks; reopening leaves them',
    () async {
      final p = await store.addTask(title: 'p');
      final a = await store.addTask(title: 'a', parentId: p.id);
      final b = await store.addTask(title: 'b', parentId: a.id);
      await store.toggleDone(p.id);
      expect(store.index.task(a.id)!.isDone, isTrue);
      expect(store.index.task(b.id)!.isDone, isTrue);
      expect(repo.tasks[b.id]!.isDone, isTrue);
      await store.toggleDone(p.id);
      expect(store.index.task(p.id)!.isDone, isFalse);
      expect(store.index.task(a.id)!.isDone, isTrue);
    },
  );

  test('moving a task moves its subtasks', () async {
    final l1 = await store.addList('One');
    final l2 = await store.addList('Two');
    final p = await store.addTask(title: 'p', listId: l1.id);
    final a = await store.addTask(title: 'a', parentId: p.id);
    await store.updateTask(store.index.task(p.id)!.copyWith(listId: l2.id));
    expect(store.index.task(a.id)!.listId, l2.id);
  });

  test('delete removes subtasks, restore brings them back', () async {
    final p = await store.addTask(title: 'p');
    final a = await store.addTask(title: 'a', parentId: p.id);
    final gone = await store.deleteTask(p.id);
    expect(gone.map((t) => t.id), [p.id, a.id]);
    expect(store.index.tasks, isEmpty);
    await store.restore(gone);
    expect(store.index.task(a.id)!.parentId, p.id);
  });

  test('deleting a list deletes sub-lists and their tasks', () async {
    final top = await store.addList('Top');
    final sub = await store.addList('Sub', parentId: top.id);
    final other = await store.addList('Other');
    await store.addTask(title: 'x', listId: sub.id);
    final keep = await store.addTask(title: 'y', listId: other.id);
    await store.deleteList(top.id);
    expect(store.index.lists.map((l) => l.id), [other.id]);
    expect(store.index.tasks.map((t) => t.id), [keep.id]);
    expect(repo.lists.keys, [other.id]);
  });

  test('a list cannot be moved inside itself', () async {
    final top = await store.addList('Top');
    final sub = await store.addList('Sub', parentId: top.id);
    expect(await store.updateList(top.copyWith(parentId: sub.id)), isFalse);
    expect(await store.updateList(sub.copyWith(parentId: null)), isTrue);
  });
}
