import 'package:calm_tasks/app.dart';

import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/search/search_screen.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/task/task_detail_screen.dart';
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
  return Navigator.of(tester.element(find.byType(Scaffold).first));
}

void main() {
  test('copyTaskTo copies the task and its open subtasks', () async {
    final store = await _store();
    final a = await store.addList('Clay', kind: ListKind.project);
    final b = await store.addList('Garden', kind: ListKind.project);
    final t = await store.addTask(title: 'Buy glaze', listId: a.id);
    await store.addTask(title: 'Pick color', parentId: t.id);
    final done = await store.addTask(title: 'Old', parentId: t.id);
    await store.toggleDone(done.id);
    final c = (await store.copyTaskTo(t.id, b.id))!;
    expect((c.title, c.listId), ('Buy glaze', b.id));
    expect(store.index.childrenOf(c.id).map((x) => x.title), ['Pick color']);
    expect(store.index.task(t.id)!.listId, a.id);
  });

  testWidgets('Several places: the task stays and a copy goes to Garden', (
    tester,
  ) async {
    final store = await _store();
    final a = await store.addList('Clay', kind: ListKind.project);
    final b = await store.addList('Garden', kind: ListKind.project);
    final t = await store.addTask(title: 'Buy glaze', listId: a.id);
    final nav = await _app(tester, store);
    nav.push(TaskDetailScreen.route(t.id));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('picker-several')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('pick-place-${b.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Save to 2 places'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('picker-several-done')));
    await tester.pumpAndSettle();
    final copies = store.index.tasks.where((x) => x.title == 'Buy glaze');
    expect(copies.map((x) => x.listId).toSet(), {a.id, b.id});
    expect(find.text('Copied to Garden'), findsOneWidget);
  });

  String list(List<int> builds) => jsonEncode({
    'rev': 3,
    'cases': [
      for (final b in builds)
        {
          'id': 'c$b',
          'build': b,
          'area': 'Tasks',
          'title': 'Change $b',
          'do': 'x',
          'expect': 'y',
          'why': b == 155 ? 'Ticked tasks leave the list' : '',
        },
    ],
  });

  test('an old refreshed list no longer hides newer builds', () async {
    final store = await _store();
    await store.setPref('testrun_cases_latest', list([133, 135]));
    final run = TestRun(
      store,
      loadCases: () async => list([135, 153, 155]),
      build: 155,
    );
    await Future<void>.delayed(Duration.zero);
    expect(run.cases.map((c) => c.build).reduce((a, b) => a > b ? a : b), 155);
  });

  test('next build: a second send before the build starts joins it', () async {
    final store = await _store();
    final run = TestRun(store, loadCases: () async => list([]), build: 153);
    expect(run.nextBuild(153), 155);
    await run.noteSentFor(155);
    expect(run.nextBuild(153), 155);
    expect(run.nextBuild(153, fromRuns: 157), 157);
  });

  test('#changelog searches only changes; numbers find a build', () {
    expect(changelogQuery('#changelog tick'), 'tick');
    expect(changelogQuery('#change 155'), '155');
    expect(changelogQuery('#chores'), isNull);
    final cases = parseCases(list([151, 153, 155]));
    expect(searchChanges(cases, 'ticked').single.build, 155);
    expect(searchChanges(cases, 'build 153').single.build, 153);
    expect(searchChanges(cases, '').map((c) => c.build), [155, 153, 151]);
  });

  testWidgets('Search: #changelog lists changes by build', (tester) async {
    final store = await _store();
    TestRun.use(
      store,
      TestRun(store, loadCases: () async => list([153, 155]), build: 155),
    );
    final nav = await _app(tester, store);
    nav.push(SearchScreen.route(initial: '#changelog '));
    await tester.pumpAndSettle();
    expect(find.text('BUILD 155'), findsOneWidget);
    expect(find.text('BUILD 153'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('search-field')),
      '#changelog ticked',
    );
    await tester.pumpAndSettle();
    expect(find.text('Change 155'), findsOneWidget);
    expect(find.text('Change 153'), findsNothing);
  });
}
