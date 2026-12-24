import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/core/shop_options.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/edit_habit_screen.dart';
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

void main() {
  test('the test case popup stays with the run it started in', () async {
    final store = await _store();
    expect(TestRun.player(store), same(TestRun.of(store)));
    await TestRun.forProject(store, 42).play('c1');
    expect(TestRun.player(store).projectId, 42);
    // Switching what Test Run shows doesn't move the popup.
    await TestRun.setActive(store, null);
    expect(TestRun.player(store).projectId, 42);
    await TestRun.of(store).play('c2');
    expect(TestRun.player(store), same(TestRun.of(store)));
  });

  test('store sections when no aisle is known, in walking order', () {
    expect(storeSectionOf('Bananas'), 'Produce');
    expect(storeSectionOf('Frozen pizza'), 'Frozen');
    expect(storeSectionOf('Whole milk'), 'Dairy & eggs');
    expect(storeSectionOf('Paper towels'), 'Household');
    expect(storeSectionOf('Mystery thing'), '');
    final items = ['Frozen pizza', 'Whole milk', 'Bananas', 'Paper towels']
      ..sort((a, b) => compareWalk('', a, '', b));
    expect(items, ['Bananas', 'Whole milk', 'Frozen pizza', 'Paper towels']);
    // A known aisle comes first.
    expect(compareWalk('3', 'Soap', '', 'Bananas'), lessThan(0));
  });

  testWidgets('habit: start in 2 days, more reminder times', (tester) async {
    final store = await _store();
    final h = await store.addHabit(
      Habit(
        id: 0,
        name: 'Wash face',
        color: 0xFF5B8DEF,
        createdAt: DateTime(2026, 12, 24),
        kind: HabitKind.amount,
        target: 2,
        reminderMinutes: 8 * 60,
      ),
    );
    await store.setPref('habit.reminders.${h.id}', '1200');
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
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    nav.push(EditHabitScreen.route(habit: store.habits.habit(h.id)));
    await tester.pumpAndSettle();
    expect(moreHabitReminders(store, h.id), [1200]);
    final more = find.byKey(const ValueKey('habit-more-0'));
    await tester.scrollUntilVisible(
      more,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('2nd'), findsOneWidget);
    expect(find.byKey(const ValueKey('habit-add-reminder')), findsOneWidget);
    final in2 = find.byKey(const ValueKey('habit-start-2'));
    await tester.scrollUntilVisible(
      in2,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(in2);
    await tester.pumpAndSettle();
    expect(find.textContaining('Starts in 2 days'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = store.habits.habit(h.id)!;
    expect(saved.createdAt, DateTime(2026, 12, 26));
    expect(store.habits.dueOn(saved, DateTime(2026, 12, 24)), isFalse);
    expect(store.habits.dueOn(saved, DateTime(2026, 12, 26)), isTrue);
    expect(store.pref('habit.reminders.${h.id}'), '1200');
    await tester.pump(const Duration(seconds: 2));
  });
}
