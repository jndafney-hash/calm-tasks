import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _app(WidgetTester tester, {String mode = 'tasks'}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  await store.setPref('today_mode', mode);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('Suggestions: tap a queue number to move it; long-press drags', (
    tester,
  ) async {
    final store = await _app(tester);
    final t = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, t);
    await t.addIdea('First');
    await t.addIdea('Second');
    await t.addIdea('Third');
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(TestRunScreen.route(tab: 1));
    await tester.pumpAndSettle();
    final numbers = find.byKey(const ValueKey('rank-number'));
    expect(numbers, findsNWidgets(3));
    await tester.ensureVisible(numbers.at(2));
    await tester.pumpAndSettle();
    await tester.tap(numbers.at(2));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('queue-place')), '1');
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    double y(String s) => tester.getCenter(find.text(s).first).dy;
    expect(y('Third'), lessThan(y('First')));

    // Long-press anywhere on a card, then drag it up a place.
    await tester.ensureVisible(find.text('First'));
    await tester.pumpAndSettle();
    final before = y('Second') - y('First');
    final g = await tester.startGesture(tester.getCenter(find.text('Second')));
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(0, -before / 8));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    expect(y('Second'), lessThan(y('First')));
  });

  testWidgets('Today project card: + adds anything, the arrow opens it', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load(seed: false);
    final p = await store.addList('Mugs', kind: ListKind.project);
    await store.setPref('today_mode', 'projects');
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
    final main = find
        .descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('project-add-${p.id}')),
      200,
      scrollable: main,
    );
    await tester.tap(find.byKey(ValueKey('project-add-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Add to Mugs'), findsOneWidget);
    await tester.tap(find.text('Cost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('expense-label')), 'Clay');
    await tester.enterText(find.byKey(const ValueKey('expense-amount')), '30');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(ProjectExtras(store, p.id).expenses.single.amount, 30);

    // The arrow opens the project, where Budget now shows.
    await tester.tap(find.byKey(ValueKey('project-open-${p.id}')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('budget-total')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('\$30'), findsWidgets);
  });

  testWidgets('Where: Remote instead, and a pasted link switches to remote', (
    tester,
  ) async {
    await _app(tester, mode: 'appointments');
    await tester.tap(find.text('New appointment'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('where-remote')));
    await tester.tap(find.byKey(const ValueKey('where-remote')));
    await tester.pumpAndSettle();
    expect(find.text('Zoom or meeting link (optional)'), findsOneWidget);
    await tester.tap(find.text('In person'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Where (optional)'),
      'https://zoom.us/j/42',
    );
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(TextField, 'https://zoom.us/j/42'),
      findsOneWidget,
    );
    expect(find.text('Zoom or meeting link (optional)'), findsOneWidget);
  });

  testWidgets('Suggestion lines wrap to show the whole thing', (tester) async {
    final store = await _app(tester);
    final t = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, t);
    final long = List.filled(30, 'plants by room').join(' ');
    final k = (await t.addIdea(long))!;
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(IdeaEditor.route(k));
    await tester.pumpAndSettle();
    final line = find.byKey(const ValueKey('idea-line-0'));
    expect(tester.getSize(line).height, greaterThan(100));
  });
}
