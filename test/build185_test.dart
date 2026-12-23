import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/fitness_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('fitness: summary, log next, streak, swipe, day stats', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load();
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
    final add = find.text('Add fitness');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Today'));
    await tester.pumpAndSettle();

    final walk = store.habits.habits.firstWhere((h) => h.name == 'Walk');
    final today = DateTime(2026, 12, 23);
    // Walked yesterday and the day before: a streak.
    await store.tapHabit(walk, today.subtract(const Duration(days: 1)));
    await store.tapHabit(walk, today.subtract(const Duration(days: 2)));
    await tester.pumpAndSettle();
    expect(fitnessStreak(store, [walk], today), 2);

    final next = find.byKey(const ValueKey('fit-next'));
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    expect(find.text('🔥 2-day streak'), findsOneWidget);
    expect(tester.widget<Text>(next).data, 'Walk');
    expect(find.byKey(ValueKey('fit-figure-${walk.id}')), findsOneWidget);

    // Log the next one: Walk is done, the next activity takes its place.
    await tester.tap(find.byKey(const ValueKey('fit-log-next')));
    await tester.pumpAndSettle();
    expect(store.habits.doneOn(walk, today), isTrue);
    expect(tester.widget<Text>(next).data, isNot('Walk'));
    expect(find.text('🔥 3-day streak'), findsOneWidget);

    // Swipe left: circles. Open Walk: figure + its day's stats.
    await tester.fling(next, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    final circle = find.byKey(ValueKey('fit-${walk.id}'));
    expect(circle, findsOneWidget);
    await tester.tap(circle);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('move-${walk.id}')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('fit-stat-streak')));
    // Streaks count from the day the habit was made (today here).
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('fit-stat-streak')),
        matching: find.text('1 day'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('fit-stat-month')), findsOneWidget);
    expect(find.text('3×'), findsOneWidget);

    // Back, then the dots return to the summary.
    await tester.tap(find.byKey(const ValueKey('fitness-back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fit-page-0')));
    await tester.pumpAndSettle();
    expect(next, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}
