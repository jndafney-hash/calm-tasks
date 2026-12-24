import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/settings/build_changelog.dart';
import 'package:calm_tasks/ui/settings/build_verdict.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> _case(String id, String title) => {
  'id': id,
  'build': 62,
  'area': 'Player',
  'priority': 1,
  'title': title,
  'why': 'w',
  'steps': ['Open it'],
  'expect': 'It works',
};

Future<(TaskStore, TestRun)> _setup() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await store.load();
  final p = await store.addList('Trailersaver', kind: ListKind.project);
  await store.setPref(
    'vibe.testrun.${p.id}',
    jsonEncode({
      'rev': 3,
      'cases': [_case('c-a', 'First thing'), _case('c-b', 'Second thing')],
    }),
  );
  final run = TestRun.forProject(store, p.id);
  return (store, run);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
}

void main() {
  testWidgets('How did it go: starts at a case, summary, delete + undo', (
    tester,
  ) async {
    final (store, run) = await _setup();
    await run.mark('c-a', Verdict.works);
    await _pump(
      tester,
      store,
      Builder(
        builder: (c) => TextButton(
          onPressed: () =>
              showBuildVerdict(c, run: run, build: 62, startAt: 'c-b'),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    // Starts at c-b with its steps open.
    expect(find.byKey(const ValueKey('bvc-step-c-b-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bv-next')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 work'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('bv-delete')));
    await tester.tap(find.byKey(const ValueKey('bv-delete')));
    await tester.pumpAndSettle();
    expect(run.deletedBuilds, {62});
    expect(store.trash.any((t) => t.kind == 'buildreport'), isTrue);
    await tester.tap(find.byKey(const ValueKey('bv-undo-delete')));
    await tester.pumpAndSettle();
    expect(run.deletedBuilds, isEmpty);
    expect(store.trash.any((t) => t.kind == 'buildreport'), isFalse);
  });

  testWidgets('changelog: a deleted test sits under Deleted with Restore', (
    tester,
  ) async {
    final (store, run) = await _setup();
    await run.deleteBuildReport(62);
    await _pump(
      tester,
      store,
      SingleChildScrollView(child: BuildChangelog(run: run)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('changelog-deleted-62')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('changelog-restore-62')));
    await tester.pumpAndSettle();
    expect(run.deletedBuilds, isEmpty);
    expect(find.byKey(const ValueKey('changelog-build-62')), findsOneWidget);
  });
}
