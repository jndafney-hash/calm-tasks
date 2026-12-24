import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/dates.dart';
import 'package:calm_tasks/core/goal_words.dart';
import 'package:calm_tasks/core/goals.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/data/goals.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/calendar/journal_ui.dart';
import 'package:calm_tasks/ui/habits/goals_ui.dart';
import 'package:calm_tasks/ui/settings/test_run_home.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/color_picker.dart';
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

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Future<void> _app(WidgetTester tester, TaskStore store) async {
  _phone(tester);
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
  test('quotes and tips fit the goal', () {
    expect(goalTopic('Get rid of acne').id, 'skin');
    expect(goalTopic('Lose 20 lb').id, 'weight');
    expect(goalTopic('Run a 5K').id, 'fitness');
    expect(goalTopic('Save for a trip').id, 'money');
    expect(goalTopic('Be kinder').id, 'general');
    final d = DateTime(2026, 12, 23);
    expect(tipsFor('Get rid of acne', d), hasLength(2));
    expect(quoteFor('Get rid of acne', d).text, isNotEmpty);
    // Steady within a day.
    expect(quoteFor('Run a 5K', d).text, quoteFor('Run a 5K', d).text);
  });

  test('weekly check-ins: due at first, then a week after the last', () {
    final today = DateTime(2026, 12, 23);
    var g = const HabitGoal(id: 'g', name: 'Clear skin', every: 7);
    expect(g.checkInDue(today), isTrue);
    g = g.copyWith(logs: [GoalLog(at: today.add(const Duration(hours: 9)))]);
    expect(g.checkInDue(today), isFalse);
    expect(g.nextCheckIn(today), DateTime(2026, 12, 30));
    expect(g.checkInDue(DateTime(2026, 12, 30)), isTrue);
    final back = HabitGoal.fromJson(g.toJson())!;
    expect((back.every, back.logs.length), (7, 1));
    expect(everyLabel(21), 'Every 3 weeks');
  });

  testWidgets('goal check-in: tips, note, saved, in the day summary', (
    tester,
  ) async {
    final store = await _store();
    final goals = GoalStore.of(store);
    final g = await goals.add(
      const HabitGoal(id: '', name: 'Get rid of acne', every: 7),
    );
    await _app(tester, store);
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    nav.push(GoalScreen.route(g.id));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-quote')), findsOneWidget);
    expect(find.textContaining('Check-in due today'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('goal-checkin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('goal-checkin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('goal-tips')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('checkin-note')),
      'Fewer spots on my chin',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('checkin-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkin-save')));
    await tester.pumpAndSettle();
    expect(goals.goal(g.id)!.logs.single.note, 'Fewer spots on my chin');
    expect(find.textContaining('Next check-in'), findsOneWidget);
    nav.pop();
    await tester.pumpAndSettle();
    nav.push(DaySummaryScreen.route(dayOf(store.now)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('summary-goal-checkins')), findsOneWidget);
    expect(find.text('Fewer spots on my chin'), findsOneWidget);
  });

  testWidgets('Habits: Goals is a tab; restyle a habit in place', (
    tester,
  ) async {
    final store = await _store();
    final h = await store.addHabit(
      Habit(id: 0, name: 'Floss', color: 0xFF3F9A5B, createdAt: DateTime(2026)),
    );
    await _app(tester, store);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-habits')));
    await tester.pumpAndSettle();
    expect(find.text('Floss'), findsOneWidget);
    expect(find.text('My board'), findsNothing);
    await tester.tap(find.byKey(ValueKey('habit-style-${h.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('style-sheet')), findsOneWidget);
    final swatch = find.descendant(
      of: find.byType(ColorPicker),
      matching: find.byType(InkResponse),
    );
    await tester.ensureVisible(swatch.at(2));
    await tester.pumpAndSettle();
    await tester.tap(swatch.at(2));
    await tester.pumpAndSettle();
    expect(store.habits.active.single.color, isNot(0xFF3F9A5B));
    await tester.tap(find.byKey(const ValueKey('style-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tab-goals')));
    await tester.pumpAndSettle();
    expect(find.text('My board'), findsOneWidget);
    expect(find.text('Floss'), findsNothing);
  });

  testWidgets('Sent: every send kept under its build, with the time', (
    tester,
  ) async {
    final store = await _store();
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, run);
    await run.recordSend(
      build: 155,
      ideas: const [],
      cases: const [],
      text: 'Calm Tasks build 155\n1. Goals tab',
    );
    expect(run.sends.single.build, 155);
    // Folding a changelog group is remembered.
    await run.setFolded('builds', true);
    expect(run.isFolded('builds'), isTrue);
    await run.setFolded('builds', false);
    expect(run.isFolded('builds'), isFalse);
    _phone(tester);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: [SentLog(run: run)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('For build 155'), findsOneWidget);
    expect(find.text('Dec 23, 9:00 AM'), findsOneWidget);
    await tester.tap(find.text('Dec 23, 9:00 AM'));
    await tester.pumpAndSettle();
    expect(find.text('Calm Tasks build 155\n1. Goals tab'), findsOneWidget);
    expect(find.byKey(const ValueKey('sent-again')), findsOneWidget);
  });
}
