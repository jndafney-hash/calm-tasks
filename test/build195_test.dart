import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart';
import 'package:calm_tasks/ui/settings/build_verdict.dart';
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
  test('a build to test stays shown while the next one builds', () async {
    final (store, id) = await _project(building: true);
    final st = VibeSync.of(store).stateOf(id)!;
    expect(st.kind, VibeKind.ready);
    expect(st.build, 62);
  });

  testWidgets('ready banner: ▾ opens what changed', (tester) async {
    final (store, id) = await _project(building: false);
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    expect(find.text('Build 62 ready to test'), findsOneWidget);
    expect(find.byKey(ValueKey('ready-summary-$id')), findsOneWidget);
    expect(find.textContaining('New: Launch screen fades in…'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('ready-changes-$id')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('ready-list-$id')), findsOneWidget);
    expect(find.text('Shuffle skips recent games'), findsOneWidget);
  });

  testWidgets('green ✓ when every build is done', (tester) async {
    final (store, id) = await _project(building: false);
    await _pump(tester, store, ProjectBuildBar(listId: id));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-builds-done-$id')), findsOneWidget);
    expect(find.text('All builds done'), findsOneWidget);
    expect(find.textContaining('build 64 · took 6:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('live bar says how long so far', (tester) async {
    final (store, id) = await _project(building: true);
    await _pump(tester, store, ProjectBuildBar(listId: id));
    expect(
      tester.widget<Text>(find.byKey(ValueKey('vibe-build-top-$id'))).data,
      contains('3:00 so far'),
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Tested it: check each change, then where it goes', (
    tester,
  ) async {
    final (store, id) = await _project(building: false);
    final run = TestRun.forProject(store, id);
    await _pump(
      tester,
      store,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showBuildVerdict(context, run: run, build: 62, listId: id),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('2 changes to check'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bvc-ok-c-launch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bvc-no-c-shuffle')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bvc-note-c-shuffle')),
      'Same game twice',
    );
    expect(find.text('2 of 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bv-next')));
    await tester.pumpAndSettle();
    // A failed change makes it a ✗ build (you can change it).
    await tester.ensureVisible(find.byKey(const ValueKey('bv-to-later')));
    await tester.tap(find.byKey(const ValueKey('bv-to-later')));
    await tester.pumpAndSettle();
    expect(find.text('Save + keep for later'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('bv-save')));
    await tester.tap(find.byKey(const ValueKey('bv-save')));
    await tester.pumpAndSettle();
    expect(run.buildVerdict(62)!.verdict, Verdict.problem);
    expect(run.resultOf('c-launch').verdict, Verdict.works);
    expect(run.resultOf('c-shuffle').note, 'Same game twice');
    final idea = run.suggestions.singleWhere(
      (s) => s.text.contains('Same game twice'),
    );
    expect(idea.text, contains('✓ Launch screen fades in over the trailer'));
    expect(VibeSync.of(store).testedOf(id), 62);
  });
}
