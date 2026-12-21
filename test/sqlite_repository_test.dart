import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('round-trips lists and tasks through SQLite', () async {
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    expect(repo.isNew, isTrue);
    final l = await repo.insertList(
      const TaskList(id: 0, name: 'Home', color: 0xFF2F5F8F),
    );
    final sub = await repo.insertList(
      TaskList(id: 0, name: 'Garden', color: 1, parentId: l.id),
    );
    final created = DateTime.fromMillisecondsSinceEpoch(1766300000000);
    final [task] = await repo.insertTasks([
      TaskItem(
        id: 0,
        title: 'Rake',
        listId: sub.id,
        note: 'leaves',
        due: DateTime(2026, 12, 21),
        dueMinutes: 615,
        priority: Priority.high,
        createdAt: created,
      ),
    ]);
    // Restoring keeps ids.
    await repo.insertTasks([
      TaskItem(id: 42, title: 'Sub', parentId: task.id, createdAt: created),
    ]);

    final tasks = await repo.loadTasks();
    final rake = tasks.firstWhere((t) => t.id == task.id);
    expect(rake.title, 'Rake');
    expect(rake.listId, sub.id);
    expect(rake.due, DateTime(2026, 12, 21));
    expect(rake.dueMinutes, 615);
    expect(rake.priority, Priority.high);
    expect(rake.createdAt, created);
    expect(tasks.firstWhere((t) => t.id == 42).parentId, task.id);

    final done = DateTime.fromMillisecondsSinceEpoch(1766310000000);
    await repo.updateTasks([rake.copyWith(completedAt: done, due: null)]);
    final again = (await repo.loadTasks()).firstWhere((t) => t.id == task.id);
    expect(again.completedAt, done);
    expect(again.due, isNull);
    expect(again.dueMinutes, isNull);

    await repo.deleteTasks([42]);
    await repo.deleteLists([sub.id]);
    expect((await repo.loadTasks()).length, 1);
    expect((await repo.loadLists()).single.name, 'Home');
    await repo.close();
  });
}
