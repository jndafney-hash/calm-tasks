import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/shopping.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/idea_page.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  return store;
}

Future<void> _pump(WidgetTester tester, TaskStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('section names from #shopping-<name>', () {
    expect(sectionFromTag('shopping-grocery'), 'Grocery');
    expect(sectionFromTag('shopping-home-depot'), 'Home Depot');
    expect(sectionFromTag('shopping'), isNull);
    expect(isShoppingTag('shopping'), isTrue);
    expect(isShoppingTag('shop'), isFalse);
  });

  test('#shopping subtasks become items, in the right section', () async {
    final store = await _store();
    final list = ShoppingList.of(store);
    final clay = await store.addList('Clay Projects', kind: ListKind.project);
    final glaze = await store.addTask(
      title: 'Glaze the mugs #shopping',
      listId: clay.id,
    );
    await store.addTask(title: 'Clear glaze', parentId: glaze.id);
    await store.addTask(title: 'Brushes', parentId: glaze.id);
    final dinner = await store.addTask(title: 'Taco night #shopping-grocery');
    final tortillas = await store.addTask(
      title: 'Tortillas',
      parentId: dinner.id,
    );
    await pumpEventQueue();

    final byName = {for (final i in list.items) i.name: i};
    expect(byName.keys, containsAll(['Clear glaze', 'Brushes', 'Tortillas']));
    expect(byName['Brushes']!.section, 'Project › Clay Projects');
    expect(byName['Tortillas']!.section, 'Grocery');
    expect(byName['Tortillas']!.ref, 'task:${dinner.id}');

    // Ticked here ticks the subtask; ticked there ticks it here.
    await list.toggle(byName['Tortillas']!.id);
    await pumpEventQueue();
    expect(store.index.task(tortillas.id)!.isDone, isTrue);
    final brush = store.index
        .childrenOf(glaze.id)
        .firstWhere((t) => t.title == 'Brushes');
    await store.toggleDone(brush.id);
    await pumpEventQueue();
    expect(list.items.firstWhere((i) => i.name == 'Brushes').done, isTrue);

    // Removed from the list: it doesn't come back.
    await list.remove(byName['Clear glaze']!.id);
    await store.addTask(title: 'Kiln gloves', parentId: glaze.id);
    await pumpEventQueue();
    expect(list.items.where((i) => i.name == 'Clear glaze'), isEmpty);
    expect(list.items.where((i) => i.name == 'Kiln gloves'), hasLength(1));
  });

  testWidgets('shopping sections: add one, style it, open where it came from', (
    tester,
  ) async {
    final store = await _store();
    final t = await store.addTask(title: 'Taco night #shopping-grocery');
    await store.addTask(title: 'Salsa', parentId: t.id);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home)
        .push(MaterialPageRoute<void>(builder: (_) => const ShoppingScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shop-section-Grocery')), findsOneWidget);
    expect(find.text('Salsa'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('shop-add-section')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('shop-add-section')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('shop-ask')), 'Hardware');
    await tester.tap(find.byKey(const ValueKey('shop-ask-ok')));
    await tester.pumpAndSettle();
    final list = ShoppingList.of(store);
    expect(list.mySections, ['Grocery', 'Hardware']);

    await tester.tap(find.byKey(const ValueKey('shop-section-menu-Hardware')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Icon & color'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-icon-12')));
    await tester.tap(find.byKey(const ValueKey('shop-color-3')));
    await tester.tap(find.byKey(const ValueKey('shop-style-save')));
    await tester.pumpAndSettle();
    expect(list.styles['Hardware'], (12, 3));

    await tester.scrollUntilVisible(
      find.text('Salsa'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Salsa'));
    await tester.pumpAndSettle();
    expect(find.text('From: Taco night #shopping-grocery'), findsOneWidget);
  });

  testWidgets('a project idea: questions, stars, size, spark', (tester) async {
    final store = await _store();
    final p = await store.addList('Office', kind: ListKind.project);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(ProjectIdeaPage.route(p.id));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-page-title')),
      'Standing desk',
    );
    await tester.tap(find.byKey(const ValueKey('idea-star-4')));
    await tester.tap(find.byKey(const ValueKey('idea-effort-weekend')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-spark')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Stuck?'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('idea-q-first')),
      'Measure the wall',
    );
    await tester.tap(find.byKey(const ValueKey('idea-page-done')));
    await tester.pumpAndSettle();
    final e = ProjectExtras(store, p.id).entries('ideas').single;
    expect((e.text, e.stars, e.effort), ('Standing desk', 4, 'weekend'));
    expect(e.answers['first'], 'Measure the wall');
  });

  testWidgets('write a case with color, a new section and a tag', (
    tester,
  ) async {
    final store = await _store();
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, run);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(CaseEditor.route());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'What to test'),
      'Totals add up',
    );
    await tester.tap(find.text(priorityName(1)).first);
    await tester.ensureVisible(find.byKey(const ValueKey('case-new-section')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('case-new-section')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('section-name')),
      'Shopping',
    );
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Add')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('case-add-tag')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('case-add-tag')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'prices',
    );
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Add')),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    final sv = find.widgetWithText(FilledButton, 'Save');
    await tester.tap(sv);
    await tester.pumpAndSettle();
    final c = run.mine.single;
    final m = run.meta(c.id);
    expect((c.title, m.priority, m.section), ('Totals add up', 1, 'Shopping'));
    expect(m.tags, ['prices']);
  });
}
