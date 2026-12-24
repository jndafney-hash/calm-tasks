import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/dates.dart';
import 'package:calm_tasks/core/goals.dart';
import 'package:calm_tasks/core/habit_log.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/goals.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/goals_ui.dart';
import 'package:calm_tasks/ui/habits/goal_board.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9), // a Wednesday
  );
  await store.load(seed: false);
  return store;
}

void main() {
  test('ring follows check-ins, either direction', () {
    const lose = HabitGoal(
      id: 'a',
      name: 'Weigh 180',
      start: 200,
      target: 180,
      checkIns: [],
    );
    expect(lose.progress, 0);
    final half = lose.copyWith(checkIns: [CheckIn(DateTime(2026, 12, 1), 190)]);
    expect(half.progress, 0.5);
    expect(half.left, 10);
    final gain = const HabitGoal(
      id: 'b',
      name: 'Run',
      start: 5,
      target: 10,
    ).copyWith(checkIns: [CheckIn(DateTime(2026, 12, 1), 12)]);
    expect(gain.progress, 1);
    final back = HabitGoal.fromJson(half.toJson())!;
    expect(
      (back.start, back.target, back.checkIns.single.value),
      (200.0, 180.0, 190.0),
    );
  });

  test('milestones: order, reached, what a change passes', () {
    final g = HabitGoal(
      id: 'g',
      name: 'Weigh 180',
      start: 200,
      target: 180,
      milestones: const [Milestone(190, 'Halfway'), Milestone(195)],
      checkIns: [CheckIn(DateTime(2026, 12, 20), 196)],
    );
    expect(g.sortedMilestones.map((m) => m.value), [195, 190]);
    expect(g.nextMilestone!.value, 195);
    expect(g.placeOf(g.milestones.first), 0.5);
    final p = g.passed(196, 189);
    expect(p.milestones.map((m) => m.value), [195, 190]);
    expect(p.target, isFalse);
    expect(g.passed(181, 180).target, isTrue);
    final back = HabitGoal.fromJson(g.toJson())!;
    expect(back.milestones.first.name, 'Halfway');
  });

  test('categories and single habits, and this week', () async {
    final store = await _store();
    final food = await store.addCategory(
      const HabitCategory(id: 0, name: 'Nutrition', color: 0xFF3F9A5B),
    );
    final gym = await store.addCategory(
      const HabitCategory(id: 0, name: 'Exercise', color: 0xFFE07A3E),
    );
    Habit h(String n, int? cat) => Habit(
      id: 0,
      name: n,
      color: 0xFF888888,
      createdAt: DateTime(2026, 12, 1),
      categoryId: cat,
    );
    final veg = await store.addHabit(h('Veggies', food.id));
    final walk = await store.addHabit(h('Walk', gym.id));
    final sleep = await store.addHabit(h('Sleep 8h', null));
    // Mon and Wed this week.
    await store.setHabitValue(veg.id, DateTime(2026, 12, 21), 1);
    await store.setHabitValue(veg.id, DateTime(2026, 12, 23), 1);
    await store.setHabitValue(sleep.id, DateTime(2026, 12, 22), 1);

    final g = HabitGoal(
      id: 'g',
      name: 'Weigh 180',
      categoryIds: [food.id],
      habitIds: [sleep.id],
    );
    expect(g.habitsIn(store.habits).map((x) => x.name), [
      'Veggies',
      'Sleep 8h',
    ]);
    // A new Nutrition habit counts too.
    await store.addHabit(h('Water', food.id));
    expect(g.habitsIn(store.habits).length, 3);
    expect(g.habitsIn(store.habits).contains(walk), isFalse);

    final week = weekSummary(g, store.habits, [
      for (final c in store.categories)
        (id: c.id, name: c.name, color: c.color),
    ], dayOf(store.now));
    expect(
      [for (final w in week) '${w.label} ${w.daysDone}/${w.daysSoFar}'],
      ['Nutrition 2/3', 'Sleep 8h 1/3'],
    );
  });

  test('old Projects goals move to Habits once, nothing lost', () async {
    final store = await _store();
    final folder = await store.addList(
      'Lose weight',
      color: 0xFF2F6B4A,
      kind: ListKind.folder,
    );
    await store.setPref('goal.${folder.id}', '1');
    final goals = GoalStore.of(store);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(goals.goals.single.name, 'Lose weight');
    expect(store.pref('goal.${folder.id}'), '');
    expect(store.index.subLists(null).map((l) => l.name), ['Lose weight']);
    await store.setPref('x', '1');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(goals.goals.length, 1);

    await goals.checkIn(goals.goals.single.id, 199);
    await goals.checkIn(goals.goals.single.id, 198);
    expect(goals.goals.single.checkIns.single.value, 198);
  });

  testWidgets('Habits › Goals: make one, check in, see the ring', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = await _store();
    await store.addCategory(
      const HabitCategory(id: 0, name: 'Nutrition', color: 0xFF3F9A5B),
    );
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-habits')));
    await tester.pumpAndSettle();
    // Goals have their own tab (build 153).
    expect(find.text('My board'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tab-goals')));
    await tester.pumpAndSettle();
    expect(find.text('My board'), findsOneWidget);
    await tester.tap(find.text('Set a goal (weigh 180 lb, run a 5K…)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('goal-name')),
      'Weigh 180',
    );
    await tester.enterText(find.byKey(const ValueKey('goal-start')), '200');
    await tester.enterText(find.byKey(const ValueKey('goal-target')), '180');
    await tester.enterText(find.byKey(const ValueKey('goal-unit')), 'lb');
    await tester.pumpAndSettle();
    // Milestones: split the way into four.
    await tester.tap(find.byKey(const ValueKey('editor-split-milestones')));
    await tester.pumpAndSettle();
    expect(find.text('195 lb · A quarter there'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.widgetWithText(FilterChip, 'Nutrition').last,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.widgetWithText(FilterChip, 'Nutrition').last);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Weigh 180'), findsOneWidget);
    expect(find.text('200 lb now · 20 lb to go'), findsOneWidget);
    // The card: next milestone and an Update button.
    // Build 213: a pinned note with milestone dots and an update button.
    expect(find.byType(MilestoneDots), findsOneWidget);
    expect(find.byTooltip('Update progress'), findsOneWidget);

    await tester.tap(find.text('Weigh 180'));
    await tester.pumpAndSettle();
    expect(find.byType(GoalScreen), findsOneWidget);
    await tester.tap(find.text('Update progress'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('checkin-value')), '190');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Passing two milestones: a little celebration.
    expect(find.text('2 milestones reached!'), findsOneWidget);
    await tester.tap(find.text('Yay!'));
    await tester.pumpAndSettle();
    expect(find.text('50%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('add-milestone')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // Reached milestones are filled-in tags with a ✓ (build 213).
    expect(find.textContaining('✓ '), findsNWidgets(2));
    expect(GoalStore.of(store).goals.single.categoryIds, isNotEmpty);
  });
}
