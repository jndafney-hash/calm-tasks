import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/dates.dart';
import 'package:calm_tasks/core/habit_log.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/calendar/journal_ui.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:calm_tasks/ui/task/task_detail_screen.dart';
import 'package:calm_tasks/ui/trash/trash_screen.dart';
import 'package:calm_tasks/ui/widgets/check_circle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

var _now = DateTime(2026, 12, 23, 9);

Future<TaskStore> _store() async {
  _now = DateTime(2026, 12, 23, 9);
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
  await store.load(seed: false);
  return store;
}

Future<NavigatorState> _app(WidgetTester tester, TaskStore store) async {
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
  return Navigator.of(tester.element(find.byType(Scaffold).first));
}

void main() {
  test('bug report: what happens now and what I expect go to Claude', () {
    const s = Suggestion(
      key: 'idea:1',
      text: 'Total is off',
      from: 'Shopping',
      bug: true,
      brief: IdeaBrief(now: 'Shows \$4.01', expect: 'Shows \$4.00'),
    );
    final back = IdeaBrief.fromJson(s.brief.toJson());
    expect((back.now, back.expect), ('Shows \$4.01', 'Shows \$4.00'));
    final text = batchReport(ideas: [s], cases: const [], results: const {});
    expect(text, contains('Happening now: Shows \$4.01'));
    expect(text, contains('Expected: Shows \$4.00'));
  });

  testWidgets('New bug report page has Happening now and What I expect', (
    tester,
  ) async {
    final store = await _store();
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, run);
    final nav = await _app(tester, store);
    nav.push(IdeaEditor.from('Plants · Plant care'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('idea-expect')), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-now')), findsNothing);
    await tester.tap(find.text('Bug report').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Watering resets',
    );
    await tester.enterText(
      find.byKey(const ValueKey('idea-now')),
      'Next watering jumps to today',
    );
    await tester.enterText(
      find.byKey(const ValueKey('idea-expect')),
      'Next watering in 7 days',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-add')));
    await tester.pumpAndSettle();
    final s = run.suggestions.single;
    expect(s.bug, isTrue);
    expect(
      (s.brief.now, s.brief.expect),
      ('Next watering jumps to today', 'Next watering in 7 days'),
    );
  });

  testWidgets('ticked task and subtask leave the list, go to Finished', (
    tester,
  ) async {
    final store = await _store();
    final t = await store.addTask(title: 'Pay rent', due: dayOf(_now));
    await store.addTask(title: 'Call bank', parentId: t.id);
    final nav = await _app(tester, store);
    nav.push(TaskDetailScreen.route(t.id));
    await tester.pumpAndSettle();
    expect(find.text('Call bank'), findsOneWidget);
    final subCheck = find.descendant(
      of: find.byKey(ValueKey('sub-${store.index.childrenOf(t.id).single.id}')),
      matching: find.byType(CheckCircle),
    );
    await tester.tap(subCheck);
    await tester.pump();
    // Still there while the check pops…
    expect(find.text('Call bank'), findsOneWidget);
    _now = _now.add(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    // …then gone.
    expect(find.text('Call bank'), findsNothing);
    nav.pop();
    await tester.pumpAndSettle();

    expect(find.text('Pay rent'), findsWidgets);
    await tester.tap(find.byType(CheckCircle).first);
    await tester.pump();
    _now = _now.add(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsNothing);
    expect(store.index.task(t.id)!.isDone, isTrue);

    nav.push(TrashCanScreen.route(tab: 1));
    await tester.pumpAndSettle();
    expect(find.text('Pay rent'), findsOneWidget);
  });

  testWidgets('Habits: category headings are headings, not habits', (
    tester,
  ) async {
    final store = await _store();
    final c = await store.addCategory(
      const HabitCategory(id: 0, name: 'Hygiene', color: 0xFF5BA4CF),
    );
    await store.addHabit(
      Habit(
        id: 0,
        name: 'Floss',
        color: 0xFF5BA4CF,
        createdAt: DateTime(2026),
        categoryId: c.id,
      ),
    );
    await _app(tester, store);
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-habits')));
    await tester.pumpAndSettle();
    expect(find.text('HYGIENE'), findsOneWidget);
    expect(find.text('HABITS'), findsNothing);
    // The heading has no round icon like a habit's.
    expect(
      find.descendant(
        of: find.byKey(ValueKey('cat-style-${c.id}')),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
  });

  testWidgets('the Test Run link is at the bottom of the day summary', (
    tester,
  ) async {
    final store = await _store();
    final nav = await _app(tester, store);
    nav.push(DaySummaryScreen.route(dayOf(_now)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Idea or bug? Add it to Test Run'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Idea or bug? Add it to Test Run'), findsOneWidget);
  });
}
