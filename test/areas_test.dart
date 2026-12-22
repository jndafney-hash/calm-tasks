import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('area → project → shopping block → Shopping list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    await store.setPref('today_mode', 'projects');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final main = find
        .descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;

    // An area from the suggestions.
    await tester.scrollUntilVisible(
      find.text('Video games'),
      200,
      scrollable: main,
    );
    await tester.drag(main, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Video games'));
    await tester.pumpAndSettle();
    final area = store.index.subLists(null).single;
    expect(area.isFolder, isTrue);

    // Its first project.
    await tester.scrollUntilVisible(
      find.text('First project in Video games'),
      200,
      scrollable: main,
    );
    await tester.tap(find.text('First project in Video games'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Emulation setup');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    final project = store.index.childLists(area.id).single;
    expect(project.name, 'Emulation setup');
    expect(project.isProject, isTrue);
    expect(find.text('Emulation setup'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Files'), findsOneWidget);

    // Add a shopping list block.
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping list'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Parts',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Parts'), findsOneWidget);
    final section = store.index.sectionsOf(project.id).single;
    expect(store.pref('blocks.${project.id}'), contains('shopping'));

    await tester.dragUntilVisible(
      find.widgetWithText(TextField, 'Add an item'),
      find.byType(CustomScrollView).last,
      const Offset(0, -200),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Add an item'),
      'SD card',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      store.index.tasksInList(section.id, store.now).single.title,
      'SD card',
    );
    await tester.dragUntilVisible(
      find.text('Add 1 to Shopping list'),
      find.byType(CustomScrollView).last,
      const Offset(0, -200),
    );
    await tester.tap(find.text('Add 1 to Shopping list'));
    await tester.pumpAndSettle();
    expect(ShoppingList.of(store).items.single.name, 'SD card');

    // Move it up above Tasks.
    await tester.tap(find.byTooltip('Parts options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move up').last);
    await tester.pumpAndSettle();
    expect(
      store.pref('blocks.${project.id}')!.indexOf('shopping') <
          store.pref('blocks.${project.id}')!.indexOf('files'),
      isTrue,
    );
  });

  test('deleting an area keeps its projects', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final a = await store.addList('Clay', kind: ListKind.folder);
    final p = await store.addList(
      'Mugs',
      parentId: a.id,
      kind: ListKind.project,
    );
    await store.updateList(p.copyWith(parentId: null));
    await store.deleteList(a.id);
    expect(store.index.list(p.id)!.parentId, isNull);
  });

  testWidgets('goals next to hobbies; project tasks stay out of Tasks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final hobby = await store.addList('Clay', kind: ListKind.folder);
    final proj = await store.addList(
      'Mugs',
      parentId: hobby.id,
      kind: ListKind.project,
    );
    await store.addTask(title: 'Glaze mugs', listId: proj.id);
    await store.addTask(title: 'Oil change');
    await store.setPref('today_mode', 'tasks');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Oil change'), findsOneWidget);
    expect(find.text('Glaze mugs'), findsNothing);
    expect(find.textContaining('BACKLOG'), findsWidgets);

    await store.setPref('today_mode', 'projects');
    await tester.pumpAndSettle();
    await tester.tap(find.text('New goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Start a business');
    await tester.tap(find.text('Create').last);
    await tester.pumpAndSettle();
    final goal = store.index
        .subLists(null)
        .firstWhere((l) => l.name == 'Start a business');
    expect(isGoal(store, goal.id), isTrue);
    expect(isGoal(store, hobby.id), isFalse);
    expect(find.textContaining('Hobbies ·'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Goals ·'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Goals ·'), findsOneWidget);
  });
}
