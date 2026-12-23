import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/settings/test_run_home.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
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
  test('yellow clears by itself once its task is done', () async {
    final store = await _store();
    final p = await store.addList('Office', kind: ListKind.project);
    final t = await store.addTask(title: 'Get the permit', listId: p.id);
    final x = ProjectExtras(store, p.id);
    expect(x.status.status, ProjectStatus.green);
    await x.setHold(ProjectHold(ProjectStatus.yellow, taskId: t.id));
    expect(x.status.status, ProjectStatus.yellow);
    await store.toggleDone(t.id);
    expect(x.status.status, ProjectStatus.green);
    await x.setHold(const ProjectHold(ProjectStatus.red, reason: 'Landlord'));
    expect(x.status.reason, 'Landlord');
    await x.setHold(ProjectHold.none);
    expect(store.pref('proj.status.${p.id}'), '');
  });

  testWidgets('summary and on-hold status, on the page and on Today', (
    tester,
  ) async {
    final store = await _store();
    final p = await store.addList('Office', kind: ListKind.project);
    await store.addTask(title: 'Get the permit', listId: p.id);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);
    Navigator.of(home).push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('project-summary')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('summary-text')),
      'Spare room into an office',
    );
    await tester.tap(find.byKey(const ValueKey('summary-save')));
    await tester.pumpAndSettle();
    expect(find.text('Spare room into an office'), findsOneWidget);

    // Red: says why.
    await tester.tap(find.byKey(ValueKey('status-pill-${p.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('status-red')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('status-note-text')),
      'Waiting on the landlord',
    );
    await tester.tap(find.byKey(const ValueKey('status-note-save')));
    await tester.pumpAndSettle();
    expect(find.text('On hold'), findsOneWidget);
    expect(find.text('Waiting on the landlord'), findsOneWidget);

    // Yellow: pick the task.
    await tester.tap(find.byKey(ValueKey('status-pill-${p.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('status-yellow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get the permit').last);
    await tester.pumpAndSettle();
    // Build 169: an optional note comes next.
    await tester.tap(find.byKey(const ValueKey('status-note-save')));
    await tester.pumpAndSettle();
    expect(find.text('Waiting on: Get the permit'), findsOneWidget);

    // Today shows the summary, the dot and the holdup.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await store.setPref('today_mode', 'projects');
    await tester.pumpAndSettle();
    final main = find
        .descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('today-summary-${p.id}')),
      200,
      scrollable: main,
    );
    expect(find.byKey(ValueKey('status-dot-${p.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('holdup-${p.id}')), findsOneWidget);
  });

  testWidgets('new feature: Add to build ▾ picks a later build, or Save', (
    tester,
  ) async {
    debugAppBuild = 137;
    addTearDown(() => debugAppBuild = null);
    final store = await _store();
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, run);
    await _pump(tester, store);
    final home = tester.element(find.byType(Scaffold).first);

    Navigator.of(home).push(IdeaEditor.route());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Dark widgets',
    );
    await tester.pumpAndSettle();
    final n = nextBuildNumber(run);
    await tester.tap(find.byKey(const ValueKey('finish-build')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('finish-build-${n + 2}')));
    await tester.pumpAndSettle();
    final a = run.suggestions.single;
    expect(run.plannedFor(a.key), n + 2);
    expect(run.inBatch(a.key), isFalse);

    Navigator.of(home).push(IdeaEditor.route());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Bigger buttons',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finish-save')));
    await tester.pumpAndSettle();
    final b = run.suggestions.firstWhere((x) => x.text == 'Bigger buttons');
    expect(run.plannedFor(b.key), isNull);
    expect(run.inBatch(b.key), isFalse);
  });
}
