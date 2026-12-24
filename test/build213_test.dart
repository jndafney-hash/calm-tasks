import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/goals.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/goals.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/app_nav.dart';
import 'package:calm_tasks/ui/habits/fitness_card.dart';
import 'package:calm_tasks/ui/habits/goal_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await store.load();
  return store;
}

Future<void> _app(WidgetTester tester, TaskStore store) async {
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
  test('goal colors and tilts stay the same for a goal', () {
    const g = HabitGoal(id: 'g1', name: 'Run');
    expect(goalColor(g), goalColor(g));
    expect(goalColors, contains(goalColor(g)));
    expect(tiltOf('g1'), tiltOf('g1'));
    expect(tiltOf('g1').abs(), lessThanOrEqualTo(2 * 3.1416 / 180));
  });

  test('move a goal on the board', () async {
    var t = DateTime(2026, 12, 24, 9);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => t = t.add(const Duration(seconds: 1)),
    );
    await store.load();
    final goals = GoalStore.of(store);
    final a = await goals.add(const HabitGoal(id: '', name: 'A'));
    final b = await goals.add(const HabitGoal(id: '', name: 'B'));
    final c = await goals.add(const HabitGoal(id: '', name: 'C'));
    await goals.move(c.id, a.id);
    expect([for (final g in goals.goals) g.name], ['C', 'A', 'B']);
    await goals.move(c.id, b.id);
    expect([for (final g in goals.goals) g.name], ['A', 'B', 'C']);
  });

  test('your "Calm" project follows this app\'s repo', () async {
    final store = await _store();
    final calm = await store.addList('Calm', kind: ListKind.project);
    final other = await store.addList('Calm Tasks', kind: ListKind.project);
    VibeSync.enabled = true;
    addTearDown(() => VibeSync.enabled = false);
    final sync = VibeSync(
      store,
      get: (u) async {
        if (u.path.endsWith('/repos')) {
          return (
            200,
            '[{"full_name":"$ownRepo","name":"calm-tasks"}]'.codeUnits,
          );
        }
        return (404, <int>[]);
      },
    );
    await sync.link(other.id, ownRepo);
    // The exact-name project wins when there is one.
    await store.setPref('vibe.own.linked', '');
    await sync.sync(force: true);
    expect(sync.links[ownRepo], other.id);
    // Without it, "Calm" is picked up.
    await store.deleteList(other.id);
    await store.setPref('vibe.own.linked', '');
    await sync.sync(force: true);
    expect(sync.links[ownRepo], calm.id);
    expect(sync.repoOf(calm.id), ownRepo);
  });

  testWidgets('Goals board: notes, check-in tag, open a goal', (tester) async {
    final store = await _store();
    final goals = GoalStore.of(store);
    final g = await goals.add(
      HabitGoal(
        id: '',
        name: 'Run a 10K',
        unit: 'km',
        start: 0,
        target: 10,
        every: 7,
        milestones: const [Milestone(5)],
      ),
    );
    await _app(tester, store);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-habits')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-goals')));
    await tester.pumpAndSettle();
    expect(find.text('My board'), findsOneWidget);
    expect(find.byType(CorkBoard), findsOneWidget);
    expect(find.byKey(ValueKey('goal-${g.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('goal-due-${g.id}')), findsOneWidget);
    expect(find.textContaining('1 check-in due'), findsOneWidget);
    await tester.tap(find.text('Run a 10K'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('milestone-5')), findsOneWidget);
    // A milestone tag opens its sheet; remove takes it down.
    await tester.tap(find.byKey(const ValueKey('milestone-5')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('milestone-remove')));
    await tester.pumpAndSettle();
    expect(goals.goal(g.id)!.milestones, isEmpty);
    appNavigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('My board'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('fitness figure keeps moving until scrolled past', (
    tester,
  ) async {
    MoveFigure.loop = true;
    addTearDown(() => MoveFigure.loop = false);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: const [
              MoveFigure(move: Move.walk, color: Colors.green),
              SizedBox(height: 3000),
            ],
          ),
        ),
      ),
    );
    AnimationController ctrl() =>
        tester
                .widget<AnimatedBuilder>(
                  find.descendant(
                    of: find.byType(MoveFigure, skipOffstage: false),
                    matching: find.byType(AnimatedBuilder, skipOffstage: false),
                    skipOffstage: false,
                  ),
                )
                .listenable
            as AnimationController;
    // Well past one round (4 s for a walk): still going.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    expect(ctrl().isAnimating, isTrue);
    // Scrolled completely past it: it rests.
    scroll.jumpTo(200);
    await tester.pump();
    expect(ctrl().isAnimating, isFalse);
    // Back into view: it moves again.
    scroll.jumpTo(0);
    await tester.pump();
    expect(ctrl().isAnimating, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
