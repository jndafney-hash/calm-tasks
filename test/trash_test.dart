import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/core/trash.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/trash/trash_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  var now = DateTime(2026, 12, 22, 9);
  setUp(() => now = DateTime(2026, 12, 22, 9));

  Future<TaskStore> open() async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load(seed: false);
    return store;
  }

  test('a task with subtasks and details comes back from the trash', () async {
    final store = await open();
    final t = await store.addTask(title: 'Plan trip', note: 'Beach?');
    final sub = await store.addTask(title: 'Book hotel', parentId: t.id);
    await store.addTask(title: 'Call them', parentId: sub.id);
    await store.addField(t.id, FieldKind.values.first, '555-1234');
    await store.deleteTask(t.id);
    expect(store.index.tasks, isEmpty);
    final item = store.trash.single;
    expect(item.section, TrashSection.tasks);
    expect(item.title, 'Plan trip');
    expect(item.detail, contains('2 subtasks'));

    expect(await store.restoreTrash(item), isTrue);
    expect(store.trash, isEmpty);
    final back = store.index.tasks.firstWhere((x) => x.title == 'Plan trip');
    expect(back.note, 'Beach?');
    final kids = store.index.childrenOf(back.id);
    expect(kids.single.title, 'Book hotel');
    expect(store.index.childrenOf(kids.single.id).single.title, 'Call them');
    expect(store.fieldsFor(back.id).single.value, '555-1234');
  });

  test('a project with its tasks and notes; a goal stays a goal', () async {
    final store = await open();
    final folder = await store.addList('Run a 10k', kind: ListKind.folder);
    await store.setPref('goal.${folder.id}', '1');
    final p = await store.addList(
      'Training',
      kind: ListKind.project,
      parentId: folder.id,
    );
    await store.addTask(title: 'Long run', listId: p.id);
    await store.addNote(p.id, title: 'Shoes');
    await store.deleteList(folder.id);
    final item = store.trash.single;
    expect(item.section, TrashSection.projects);
    expect(item.detail, startsWith('Goal'));

    await store.restoreTrash(item);
    final f = store.index.lists.firstWhere((l) => l.name == 'Run a 10k');
    expect(store.pref('goal.${f.id}'), '1');
    final t = store.index.lists.firstWhere((l) => l.name == 'Training');
    expect(t.parentId, f.id);
    expect(store.index.tasks.single.listId, t.id);
    expect(store.notesFor(t.id).single.title, 'Shoes');
  });

  test('appointments, notes and habits; Undo takes it off the list', () async {
    final store = await open();
    final n = await store.addNote(0, title: 'Ideas');
    final gone = await store.deleteNote(n.id);
    expect(store.trash.single.section, TrashSection.notes);
    await store.restoreNote(gone!);
    expect(store.trash, isEmpty);

    final h = await store.addHabit(
      Habit(id: 0, name: 'Stretch', color: 1, createdAt: now),
    );
    await store.setHabitValue(h.id, now, 1);
    await store.deleteHabit(h.id);
    expect(store.habits.habits, isEmpty);
    await store.restoreTrash(store.trash.single);
    final back = store.habits.habits.single;
    expect(back.name, 'Stretch');
    expect(store.habits.valueOn(back.id, now), 1);
  });

  test('deleted things go for good after 30 days; files with them', () async {
    final store = await open();
    final removed = <String>[];
    store.onFilesRemoved = removed.addAll;
    final t = await store.addTask(title: 'Old');
    await store.addAttachment(
      listId: 0,
      taskId: t.id,
      name: 'a.png',
      path: '/f/a.png',
      size: 1,
    );
    await store.deleteTask(t.id);
    expect(store.trash.single.files, ['/f/a.png']);
    expect(trashDaysLeft(store.trash.single, now), trashDays);
    now = now.add(const Duration(days: 31));
    final again = TaskStore(store.repo, clock: () => now)
      ..onFilesRemoved = removed.addAll;
    await again.load();
    expect(again.trash, isEmpty);
    expect(removed, ['/f/a.png']);
  });

  test('search matches every word', () {
    expect(trashMatches('call mom', 'Call Mom back', '', 'Tasks'), isTrue);
    expect(trashMatches('tasks call', 'Call Mom', '', 'Tasks'), isTrue);
    expect(trashMatches('dad', 'Call Mom', '', 'Tasks'), isFalse);
  });

  testWidgets('one Trash can: sections, search, restore', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = await open();
    final a = await store.addTask(title: 'Water the garden');
    await store.deleteTask(a.id);
    final b = await store.addTask(title: 'Pay rent');
    await store.toggleDone(b.id);
    final shop = ShoppingList.of(store);
    await shop.add('Milk');
    await shop.remove(shop.items.single.id);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Trash can'));
    await tester.pumpAndSettle();
    expect(find.byType(TrashCanScreen), findsOneWidget);
    // Opened from Tasks: filtered to Tasks; All shows Shopping too.
    expect(find.text('Water the garden'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    await tester.tap(find.text('All · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'milk');
    await tester.pumpAndSettle();
    expect(find.text('Water the garden'), findsNothing);
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(shop.items.single.name, 'Milk');

    // Finished: the done task, back with Restore.
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.textContaining('Finished ·'));
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
    // When: shortcut pills, and a calendar for one day.
    await tester.ensureVisible(find.text('Older').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Older').first);
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsNothing);
    await tester.ensureVisible(find.text('Today').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today').last);
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('trash-day')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trash-day')).first);
    await tester.pumpAndSettle();
    expect(find.text('Deleted or finished on'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
    await tester.ensureVisible(find.text('Any time').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Any time').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(store.index.task(b.id)!.isDone, isFalse);
  });
}
