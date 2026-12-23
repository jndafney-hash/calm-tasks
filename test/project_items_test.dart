import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/food/food_journal_screen.dart';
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
  test('open ones first, milestones by date, counted on the card', () async {
    final store = await _store();
    final x = ProjectExtras(store, 5);
    // Same clock tick: still two items.
    final a = await x.addItem(BlockKind.questions, 'Which glue?');
    await x.addItem(BlockKind.questions, 'How long?');
    expect(await x.addItem(BlockKind.questions, ' '), isNull);
    await x.toggleItem(BlockKind.questions, a!.id);
    expect(x.items(BlockKind.questions).map((i) => i.title), [
      'How long?',
      'Which glue?',
    ]);
    expect(blockCount(store, 5, const ProjectBlock(BlockKind.questions)), 1);

    const k = BlockKind.milestones;
    await x.addItem(k, 'Someday');
    await x.addItem(k, 'Later', day: DateTime(2027, 2, 1));
    await x.addItem(k, 'Soon', day: DateTime(2026, 12, 30));
    expect(x.items(k).map((i) => i.title), ['Soon', 'Later', 'Someday']);
    expect(x.items(k).first.day, DateTime(2026, 12, 30));
  });

  testWidgets('questions: type to add, tick, answer, delete and undo', (
    t,
  ) async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([
        const ProjectBlock(BlockKind.questions),
        const ProjectBlock(BlockKind.milestones),
        const ProjectBlock(BlockKind.decisions),
      ]),
    );
    final x = ProjectExtras(store, p.id);
    await x.addItem(
      BlockKind.milestones,
      'First firing',
      day: DateTime(2027, 1, 4),
    );
    await x.addItem(BlockKind.decisions, 'White clay', note: 'Cheaper');
    final nav = await _app(t, store);
    nav.push(ProjectScreen.route(p.id));
    await t.pumpAndSettle();
    expect(find.text('Jan 4, 2027 · in 12 days'), findsOneWidget);
    expect(find.text('Cheaper'), findsOneWidget);

    for (final s in ['Which glaze?', 'Which kiln?']) {
      await t.enterText(find.byKey(const ValueKey('add-questions')), s);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }
    expect(x.openItems(BlockKind.questions), 2);
    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    expect(x.openItems(BlockKind.questions), 1);

    await t.tap(find.text('Which kiln?'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('item-note')), 'The big one');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('The big one'), findsOneWidget);

    await t.tap(find.text('Which kiln?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(find.text('Which kiln?'), findsNothing);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(x.items(BlockKind.questions).first.note, 'The big one');
  });

  testWidgets('the food journal opens on the day the widget shows', (t) async {
    final store = await _store();
    final nav = await _app(t, store);
    nav.push(FoodJournalScreen.route(day: DateTime(2026, 12, 22)));
    await t.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
  });
}
