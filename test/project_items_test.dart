import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/food/food_journal_screen.dart';
import 'package:calm_tasks/ui/projects/project_items_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load(seed: false);
  return store;
}

Future<NavigatorState> _app(WidgetTester tester, TaskStore store) async {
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
  return tester.state<NavigatorState>(find.byType(Navigator).first);
}

void main() {
  test('contents: counts what is left in each section of the page', () async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    expect(projectContents(store, p), isEmpty);
    final buy = await store.addList(
      'Parts',
      parentId: p.id,
      kind: ListKind.section,
    );
    final steps = await store.addList(
      'Steps',
      parentId: p.id,
      kind: ListKind.section,
    );
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([
        const ProjectBlock(BlockKind.tasks),
        ProjectBlock(BlockKind.shopping, sectionId: buy.id),
        ProjectBlock(BlockKind.tasks, sectionId: steps.id),
        const ProjectBlock(BlockKind.notes),
        const ProjectBlock(BlockKind.research),
        const ProjectBlock(BlockKind.people),
        const ProjectBlock(BlockKind.budget),
      ]),
    );
    await store.addTask(title: 'Loose', listId: p.id);
    await store.addTask(title: 'Step', listId: steps.id);
    final done = await store.addTask(title: 'Finished', listId: steps.id);
    await store.toggleDone(done.id);
    await store.addTask(title: 'Clay', listId: buy.id);
    await store.addNote(p.id);
    final x = ProjectExtras(store, p.id);
    // Same clock tick: still two items.
    final a = await x.addItem(BlockKind.research, 'Glazes');
    await x.addItem(BlockKind.research, 'Kilns');
    await x.addItem(BlockKind.research, 'Clay types');
    await x.toggleItem(BlockKind.research, a!.id);
    await x.addItem(BlockKind.people, 'Sam');
    await x.addExpense('Kiln time', 40);
    await x.setCap(100);
    // Not on the page: not counted.
    await x.addItem(BlockKind.ideas, 'Hidden');
    expect(projectContents(store, p).map((c) => c.$2), [
      '2 tasks',
      '1 to buy',
      '1 note',
      '2 things to research',
      '1 person',
      r'$40 of $100',
    ]);
    // Open ones first.
    expect(x.items(BlockKind.research).map((i) => i.title), [
      'Kilns',
      'Clay types',
      'Glazes',
    ]);
  });

  test('research saved by build 133 still reads', () async {
    final store = await _store();
    await store.setPref(
      'proj.research.5',
      '[{"id":"1","t":"Primer","u":"https://a.com","n":"Good","d":true}]',
    );
    final i = ProjectExtras(store, 5).items(BlockKind.research).single;
    expect(
      (i.title, i.url, i.note, i.done),
      ('Primer', 'https://a.com', 'Good', true),
    );
  });

  test('milestones by date, links and key info', () async {
    final store = await _store();
    final x = ProjectExtras(store, 5);
    const k = BlockKind.milestones;
    await x.addItem(k, 'Someday');
    await x.addItem(k, 'Later', day: DateTime(2027, 2, 1));
    await x.addItem(k, 'Soon', day: DateTime(2026, 12, 30));
    expect(x.items(k).map((i) => i.title), ['Soon', 'Later', 'Someday']);
    expect(x.items(k).first.day, DateTime(2026, 12, 30));

    expect('${itemLink('(555) 123-4567')}', 'tel:5551234567');
    expect('${itemLink('sam@shop.com')}', 'mailto:sam@shop.com');
    expect('${itemLink('shop.com/a')}', 'https://shop.com/a');
    expect(itemLink(' '), isNull);
    expect(splitFact('Nozzle: 205 °C'), ('Nozzle', '205 °C'));
    expect(splitFact('https://a.com'), ('https://a.com', ''));
  });

  testWidgets('the card shows what is inside instead of Next up', (t) async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    await store.addTask(title: 'Buy clay', listId: p.id);
    await store.addNote(p.id);
    await store.setPref('today_mode', 'projects');
    await _app(t, store);
    await t.scrollUntilVisible(
      find.byKey(ValueKey('project-contents-${p.id}')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('1 task'), findsOneWidget);
    expect(find.text('1 note'), findsOneWidget);
    expect(find.text('NEXT UP'), findsNothing);
  });

  testWidgets('research: type to add, tick, edit, delete and undo', (t) async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([
        const ProjectBlock(BlockKind.research),
        const ProjectBlock(BlockKind.ideas),
      ]),
    );
    final nav = await _app(t, store);
    nav.push(ProjectScreen.route(p.id));
    await t.pumpAndSettle();
    final x = ProjectExtras(store, p.id);

    final add = find.byKey(const ValueKey('add-research'));
    for (final s in ['Best glaze', 'Kiln rental']) {
      await t.enterText(add, s);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }
    expect(x.count(BlockKind.research), 2);
    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    expect(x.count(BlockKind.research), 1);

    await t.tap(find.text('Kiln rental'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('item-note')), r'$20 a load');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text(r'$20 a load'), findsOneWidget);

    await t.tap(find.text('Kiln rental'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.text('Kiln rental'), findsNothing);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(x.items(BlockKind.research).first.note, r'$20 a load');

    // An idea becomes a task and is ticked off.
    await x.addItem(BlockKind.ideas, 'Tiny mugs', note: 'Espresso size');
    await t.pumpAndSettle();
    await t.tap(find.text('Tiny mugs'));
    await t.pumpAndSettle();
    await t.tap(find.text('Make it a task'));
    await t.pumpAndSettle();
    final task = store.index.tasksInList(p.id, store.now).single;
    expect((task.title, task.note), ('Tiny mugs', 'Espresso size'));
    expect(x.items(BlockKind.ideas).single.done, isTrue);
  });

  testWidgets('every section shows on the page and in the + menu', (t) async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    final kinds = BlockKind.values.where((k) => k.isItems);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([for (final k in kinds) ProjectBlock(k)]),
    );
    final x = ProjectExtras(store, p.id);
    for (final k in kinds) {
      await x.addItem(
        k,
        'My ${k.name}',
        day: k == BlockKind.milestones ? DateTime(2027, 1, 4) : null,
      );
    }
    final nav = await _app(t, store);
    nav.push(ProjectScreen.route(p.id));
    await t.pumpAndSettle();
    for (final k in kinds) {
      await t.scrollUntilVisible(
        find.text('My ${k.name}'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text(blockKindLabel(k)), findsWidgets);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('the food journal opens on the day the widget shows', (t) async {
    final store = await _store();
    final nav = await _app(t, store);
    nav.push(FoodJournalScreen.route(day: DateTime(2026, 12, 22)));
    await t.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
  });
}
