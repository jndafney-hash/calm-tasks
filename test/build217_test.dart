import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart';
import 'package:calm_tasks/ui/settings/build_changelog.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 24, 9);

Map<String, Object?> _run(int n, String status, Duration ago, [String? end]) {
  String t(Duration d) => _now.subtract(d).toUtc().toIso8601String();
  return {
    'run_number': n,
    'head_branch': 'main',
    'status': status,
    'conclusion': end,
    'run_started_at': t(ago),
    'updated_at': t(ago - const Duration(minutes: 6)),
  };
}

Map<String, Object?> _case(String id, String title) => {
  'id': id,
  'build': 62,
  'area': 'Player',
  'priority': 1,
  'title': title,
  'why': 'w',
  'steps': ['Open it', 'Look'],
  'expect': 'It works',
};

Future<(TaskStore, int)> _project({required bool building}) async {
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
  await store.load();
  final p = await store.addList('Trailersaver', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, 'me/trailersaver');
  await store.setPref(
    'vibe.testrun.${p.id}',
    jsonEncode({
      'rev': 3,
      'cases': [
        _case('c-launch', 'Launch screen fades in over the trailer'),
        _case('c-shuffle', 'Shuffle skips recent games'),
      ],
    }),
  );
  final runs = parseRuns(
    jsonEncode({
      'workflow_runs': [
        if (building)
          _run(64, 'in_progress', const Duration(minutes: 3))
        else
          _run(64, 'completed', const Duration(minutes: 20), 'success'),
        _run(62, 'completed', const Duration(hours: 3), 'success'),
      ],
    }),
  );
  await store.setPref(
    'vibe.snap.${p.id}',
    jsonEncode(
      VibeSnapshot(repo: 'me/trailersaver', runs: runs, release: 62).toJson(),
    ),
  );
  return (store, p.id);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('ready box: its test cases as a checklist + both buttons', (
    tester,
  ) async {
    final (store, id) = await _project(building: false);
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    expect(find.byKey(ValueKey('ready-checklist-$id')), findsOneWidget);
    expect(find.text('2 to check'), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-get-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-dismiss-$id')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ready-case-c-launch')));
    await tester.pumpAndSettle();
    final run = TestRun.forProject(store, id);
    expect(run.resultOf('c-launch').verdict, Verdict.works);
    expect(find.text('1 to check'), findsOneWidget);
    // Build 357: no yellow box on the Today card; the panel has them.
    await _pump(tester, store, VibePanel(listId: id, dense: true));
    expect(find.byKey(ValueKey('vibe-dismiss-$id')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one changelog: every test by build, with filters', (
    tester,
  ) async {
    final (store, id) = await _project(building: false);
    final run = TestRun.forProject(store, id);
    await run.mark('c-shuffle', Verdict.problem);
    await _pump(
      tester,
      store,
      BuildChangelog(run: run, readyBuild: readyBuildOf(store, run)),
    );
    expect(find.text('Build 62'), findsOneWidget);
    expect(find.text('Ready to test'), findsOneWidget);
    expect(find.text('0 of 2 ✓'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('changelog-case-c-launch')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('changelog-show-failed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('changelog-case-c-launch')), findsNothing);
    expect(
      find.byKey(const ValueKey('changelog-case-c-shuffle')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('changelog-show-unchecked')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('changelog-case-c-launch')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('changelog-case-c-shuffle')),
      findsNothing,
    );
  });

  testWidgets('the project page shows the same changelog', (tester) async {
    final (store, id) = await _project(building: false);
    await _pump(tester, store, VibePanel(listId: id));
    expect(find.byType(BuildChangelog), findsOneWidget);
    expect(
      find.byKey(const ValueKey('changelog-case-c-launch')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('status dot: big enough to tap, opens the status sheet', (
    tester,
  ) async {
    final (store, id) = await _project(building: false);
    await _pump(
      tester,
      store,
      Builder(
        builder: (context) => StatusDot(
          status: ProjectStatus.green,
          onTap: () => editProjectStatus(context, id),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(StatusDot)).width,
      greaterThanOrEqualTo(40),
    );
    await tester.tap(find.byType(StatusDot));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-red')), findsOneWidget);
  });
}
