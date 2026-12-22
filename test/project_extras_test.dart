import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('drag a task into a section; hold still opens the menu', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: false);
    final p = await store.addList('Move', kind: ListKind.project);
    final s = await store.addList(
      'Packing',
      parentId: p.id,
      kind: ListKind.section,
    );
    final t = await store.addTask(title: 'Boxes', listId: p.id);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();

    // Hold without moving: the menu.
    final g = await tester.startGesture(tester.getCenter(find.text('Boxes')));
    await tester.pump(const Duration(milliseconds: 700));
    await g.up();
    await tester.pumpAndSettle();
    expect(find.text('Copy name'), findsOneWidget);
    Navigator.of(tester.element(find.text('Copy name'))).pop();
    await tester.pumpAndSettle();

    // Hold and drag onto the section header.
    final from = tester.getCenter(find.text('Boxes'));
    final to = tester.getCenter(find.text('PACKING'));
    final d = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 1; i <= 10; i++) {
      await d.moveTo(Offset.lerp(from, to, i / 10)!);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await d.up();
    await tester.pumpAndSettle();
    expect(store.index.task(t.id)!.listId, s.id);
    expect(find.text('Copy name'), findsNothing);
  });

  test(
    'task files: in the project, gone with the task, back on Undo',
    () async {
      final store = TaskStore(
        MemoryTaskRepository(),
        clock: () => DateTime(2026, 12, 21),
      );
      await store.load(seed: false);
      final p = await store.addList('Move', kind: ListKind.project);
      final s = await store.addList(
        'Packing',
        parentId: p.id,
        kind: ListKind.section,
      );
      final t = await store.addTask(title: 'Boxes', listId: s.id);
      await store.addAttachment(
        listId: s.id,
        taskId: t.id,
        name: 'list.pdf',
        path: '/f/a',
        size: 1,
      );
      await store.addAttachment(
        listId: p.id,
        name: 'plan.pdf',
        path: '/f/b',
        size: 1,
      );
      expect(store.filesForTask(t.id).map((f) => f.name), ['list.pdf']);
      expect(store.filesFor(p.id).map((f) => f.name).toSet(), {
        'list.pdf',
        'plan.pdf',
      });
      final gone = await store.deleteTask(t.id);
      expect(store.filesFor(p.id).map((f) => f.name), ['plan.pdf']);
      expect(store.attachmentFiles, {'/f/a', '/f/b'});
      await store.restore(gone);
      expect(store.filesForTask(t.id).single.path, '/f/a');
    },
  );
}
