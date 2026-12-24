import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/data/hobby_starter.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/habits/habit_style.dart';
import 'package:calm_tasks/ui/habits/habit_widgets.dart';
import 'package:calm_tasks/ui/habits/water_card.dart';
import 'package:calm_tasks/ui/home/hobby_starter_ui.dart';
import 'package:calm_tasks/ui/projects/panel_home.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await s.load(seed: false);
  return s;
}

void main() {
  test('starter hobbies: own pages, vibe folder reused, no doubles', () async {
    final s = await _store();
    // Vibe sync already made its folder with an app in it.
    final vibe = await s.addList('Vibe code', kind: ListKind.folder);
    await s.setPref('vibe.folder', '${vibe.id}');
    final app = await s.addList(
      'Calm Tasks',
      parentId: vibe.id,
      kind: ListKind.project,
    );
    await VibeSync.of(s).link(app.id, 'jndafney-hash/calm-tasks');
    expect(missingHobbies(s).map((h) => h.id), [
      'gaming',
      'clay',
      'printing',
      'plants',
    ]);
    final n = await setUpHobbies(s, {'gaming', 'clay', 'printing', 'plants'});
    expect(n, 4);
    for (final name in ['Gaming', 'Clay', '3D printing', 'Plants']) {
      final l = s.index.subLists(null).firstWhere((l) => l.name == name);
      expect(l.isFolder, isTrue);
      // Each wears a theme with a page of its own.
      expect(panelHome(s, l.id), l.id, reason: name);
      expect(pageThemeOf(s, l.id), isNotNull);
    }
    expect(missingHobbies(s), isEmpty);
    expect(await setUpHobbies(s, {'gaming'}), 0);
  });

  test('Vibe Coding starter collects your linked apps', () async {
    final s = await _store();
    final loose = await s.addList('TrailerSaver', kind: ListKind.project);
    await VibeSync.of(s).link(loose.id, 'jndafney-hash/trailersaver');
    expect(await setUpHobbies(s, {'vibe'}), 1);
    final area = s.index
        .subLists(null)
        .firstWhere((l) => l.name == 'Vibe Coding');
    expect(s.pref('vibe.folder'), '${area.id}');
    expect(s.index.list(loose.id)!.parentId, area.id);
  });

  testWidgets('starter card: pick, leave one out, add', (tester) async {
    final s = await _store();
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HobbyStarterCard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add 5 hobbies'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hobby-starter-vibe')));
    await tester.pumpAndSettle();
    expect(find.text('Add 4 hobbies'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hobby-starter-add')));
    await tester.pumpAndSettle();
    expect(
      s.index.subLists(null).map((l) => l.name),
      containsAll(['Gaming', 'Clay', '3D printing', 'Plants']),
    );
    // Vibe Coding is still offered.
    expect(find.byKey(const ValueKey('hobby-starter-vibe')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hobby-starter-hide')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hobby-starter')), findsNothing);
  });

  testWidgets('Today offers the water card and one tap brings it', (
    tester,
  ) async {
    final s = await _store();
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HabitStrip(day: s.now, waterCards: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('add-water')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-water')));
    await tester.pumpAndSettle();
    expect(s.habits.active.single.glass, isTrue);
    expect(find.byType(WaterCard), findsOneWidget);
    expect(find.byKey(const ValueKey('add-water')), findsNothing);
    await addWaterHabit(s);
    expect(s.habits.active.length, 1);
  });

  test('a failed test run of Claude\'s is not your failed build', () {
    final now = DateTime.utc(2026, 12, 24, 12);
    RunInfo run(int n, String b, {String? c}) => RunInfo(
      number: n,
      branch: b,
      status: c == null ? 'in_progress' : 'completed',
      conclusion: c,
      started: now.subtract(const Duration(minutes: 5)),
      updated: now,
    );
    final runs = [run(273, 'main'), run(272, 'claude/x', c: 'failure')];
    final rows = buildsInFlight(runs, current: 271, now: now);
    expect(rows.map((r) => r.stage), isNot(contains(BuildStage.failed)));
    expect(rows.single.build, 273);
  });
}
