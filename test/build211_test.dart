import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/app_standards.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/app_nav.dart';
import 'package:calm_tasks/ui/projects/app_standards_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(TaskStore, int)> _setup() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await store.load();
  final p = await store.addList('TrailerSaver', color: 0xFF5C9468);
  await VibeSync.of(store).link(p.id, 'me/trailersaver');
  Map<String, Object?> run(int n, String c, int secs) => {
    'run_number': n,
    'head_branch': 'main',
    'status': 'completed',
    'conclusion': c,
    'run_started_at': DateTime.utc(2026, 12, 22, 10).toIso8601String(),
    'updated_at': DateTime.utc(
      2026,
      12,
      22,
      10,
    ).add(Duration(seconds: secs)).toIso8601String(),
  };
  await store.setPref(
    'vibe.snap.${p.id}',
    jsonEncode({
      'r': 'me/trailersaver',
      'b': 79,
      'u': [
        run(79, 'success', 220),
        run(78, 'failure', 90),
        run(77, 'success', 200),
      ],
    }),
  );
  await store.setPref(
    'vibe.changelog.${p.id}',
    jsonEncode({
      'builds': [
        {
          'build': 79,
          'changes': ['x'],
        },
      ],
    }),
  );
  return (store, p.id);
}

void main() {
  test('marks: GitHub finds start yellow, the rest red; yours win', () async {
    final (store, id) = await _setup();
    final std = AppStandards(store);
    StandardState of(String s) =>
        std.markOf(id, std.list.firstWhere((x) => x.id == s)).state;
    expect(of('updates'), StandardState.yellow);
    expect(of('changelog'), StandardState.yellow);
    expect(of('cases'), StandardState.red);
    expect(of('dark'), StandardState.red);
    await std.setMark(id, 'updates', StandardState.green, note: 'good');
    expect(of('updates'), StandardState.green);
    expect(std.greenIn(id), 1);
    final mine = await std.add('Controller support');
    expect(std.list.last.name, 'Controller support');
    await std.move(mine.id, -1);
    expect(std.list[std.list.length - 2].id, mine.id);
    await std.remove(mine.id);
    expect(std.list.any((s) => s.id == mine.id), isFalse);
  });

  test('build strip: verdict colors and build times', () async {
    final (store, id) = await _setup();
    await TestRun.forProject(
      store,
      id,
    ).setBuildVerdict(77, const BuildVerdict(verdict: Verdict.works));
    final dots = buildDots(store, id);
    expect([for (final d in dots) d.build], [77, 78, 79]);
    expect(dots[0].verdict, Verdict.works);
    expect(dots[1].failed, isTrue);
    expect(dots[2].took, const Duration(seconds: 220));
  });

  testWidgets('GitHub card: pills, sheet, strip; Test Run home grid', (
    tester,
  ) async {
    final (store, id) = await _setup();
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
    appNavigator.currentState!.push(ProjectScreen.route(id));
    await tester.pumpAndSettle();
    final pill = find.byKey(ValueKey('std-$id-updates'));
    await tester.ensureVisible(pill);
    await tester.pumpAndSettle();
    expect(find.text('0 of 7 working'), findsOneWidget);
    expect(find.byKey(ValueKey('build-strip-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('strip-78')), findsOneWidget);
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(
      find.text('Found on GitHub. Mark it working once you’ve checked it.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('std-set-green')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('std-save')));
    await tester.pumpAndSettle();
    expect(find.text('1 of 7 working'), findsOneWidget);

    // Test Run home: the same standard, this app's icon cell.
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: StandardsAcrossApps()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('std-cell-$id-updates')), findsOneWidget);
    await tester.longPress(find.byKey(const ValueKey('std-row-dark')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('std-remove')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('std-cell-$id-dark')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('sections move only by their drag bar', (tester) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('Room', color: 0xFF5C9468);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks(const [
        ProjectBlock(BlockKind.notes),
        ProjectBlock(BlockKind.files),
        ProjectBlock(BlockKind.ideas),
      ]),
    );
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
    appNavigator.currentState!.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();
    final first = blocksOf(store, p.id).first;
    await tester.tap(find.byKey(ValueKey('arrange-${first.key}')).first);
    await tester.pumpAndSettle();
    expect(find.text('Rearrange sections'), findsOneWidget);
    final row = find.byKey(ValueKey('arrange-row-${first.key}'));
    // Dragging the row itself (not its bar) moves nothing.
    await tester.drag(row, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(blocksOf(store, p.id).first.key, first.key);
    // By its bar: it moves down.
    final bar = find.byKey(ValueKey('arrange-bar-${first.key}'));
    // A quick touch on the bar doesn't move it either: it has to be held.
    final g = await tester.startGesture(tester.getCenter(bar));
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 22));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(blocksOf(store, p.id).first.key, isNot(first.key));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Today: habits without a card get a Habits card', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    await store.addHabit(
      Habit(
        id: 0,
        name: 'Meditate',
        color: 0xFFC9A24A,
        createdAt: DateTime(2026, 12, 1),
      ),
    );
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
    final card = find.byKey(const ValueKey('other-habits'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Meditate')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 2));
  });
}
