import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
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
  testWidgets('ready box: bold title, Start test, build link, Dismiss', (
    tester,
  ) async {
    final (store, id) = await _project(building: false);
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    final title = tester.widget<Text>(find.text('Build 62 ready to test'));
    expect(title.style?.fontWeight, FontWeight.w800);
    expect(find.byKey(ValueKey('ready-start-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('ready-build-$id-62')), findsOneWidget);
    // Start test (build 245): the How did it go screen.
    await tester.tap(find.byKey(ValueKey('ready-start-$id')));
    await tester.pumpAndSettle();
    expect(find.textContaining('How did'), findsWidgets);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // The link opens the changelog at that build.
    await tester.tap(find.byKey(ValueKey('ready-build-$id-62')));
    await tester.pumpAndSettle();
    expect(find.byType(ChangelogScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('changelog-focus')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // Dismiss: gone, in the Trash can, Undo brings it back.
    await tester.tap(find.byKey(ValueKey('vibe-dismiss-$id')));
    await tester.pumpAndSettle();
    final sync = VibeSync.of(store);
    expect(sync.testedOf(id), 62);
    expect(sync.dismissedOf(id), {62});
    expect(store.trash.any((t) => t.key == 'buildtest:$id:62'), isTrue);
    expect(find.text('Build 62 ready to test'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('dismiss-undo')));
    await tester.pumpAndSettle();
    expect(sync.testedOf(id), 0);
    expect(sync.dismissedOf(id), isEmpty);
    expect(store.trash.any((t) => t.key == 'buildtest:$id:62'), isFalse);
    expect(find.text('Build 62 ready to test'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no test cases: change lines are checkboxes', (tester) async {
    final (store, id) = await _project(building: false);
    await store.setPref('vibe.testrun.$id', '');
    await store.setPref(
      'vibe.changelog.$id',
      jsonEncode({
        'builds': [
          {
            'build': 62,
            'changes': ['Platforms get colors', 'Tile shows it'],
          },
        ],
      }),
    );
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    await tester.tap(find.byKey(ValueKey('ready-changes-$id')));
    await tester.pumpAndSettle();
    final line = find.byKey(ValueKey('ready-line-$id-62-0'));
    expect(line, findsOneWidget);
    await tester.tap(line);
    await tester.pumpAndSettle();
    expect(store.pref('ready.lines.$id.62'), '0');
    // Build 251: Show less folds it; the "New since" line opens it again.
    await tester.tap(find.byKey(ValueKey('ready-less-$id')));
    await tester.pumpAndSettle();
    expect(line, findsNothing);
    final summary = find.byKey(ValueKey('ready-summary-$id'));
    (tester.widget(summary) as InkWell).onTap!();
    await tester.pumpAndSettle();
    expect(line, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('+N more opens every case and folds back', (tester) async {
    final (store, id) = await _project(building: false);
    final cases = [for (var i = 0; i < 6; i++) _case('c-$i', 'Change $i')];
    await store.setPref(
      'vibe.testrun.$id',
      jsonEncode({'rev': 3, 'cases': cases}),
    );
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    expect(find.text('Change 5'), findsNothing);
    final more = find.byKey(ValueKey('ready-more-$id'));
    tester.widget<InkWell>(more).onTap!();
    await tester.pumpAndSettle();
    expect(find.text('Change 5'), findsOneWidget);
    expect(find.text('Show less ▴'), findsOneWidget);
    tester.widget<InkWell>(more).onTap!();
    await tester.pumpAndSettle();
    expect(find.text('Change 5'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
