import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/edit_habit_screen.dart';
import 'package:calm_tasks/ui/habits/habit_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _app(WidgetTester tester, int habits) async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await store.load();
  for (var i = 0; i < habits; i++) {
    await store.addHabit(
      Habit(
        id: 0,
        name: 'Habit $i',
        color: 0xFFC9A24A,
        createdAt: DateTime(2026, 12, 1),
      ),
    );
  }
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
  return store;
}

void main() {
  testWidgets('a few loose habits: a row ending with Add habit', (
    tester,
  ) async {
    await _app(tester, 2);
    expect(find.text('All habits'), findsNothing);
    final row = find.byKey(const ValueKey('other-habits'));
    expect(row, findsOneWidget);
    final add = find.descendant(
      of: row,
      matching: find.byKey(const ValueKey('add-habit-circle')),
    );
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.byType(EditHabitScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('lots of loose habits gather into one card', (tester) async {
    await _app(tester, looseCardAfter + 2);
    expect(find.byKey(const ValueKey('other-habits')), findsNothing);
    final card = find.byKey(const ValueKey('loose-habits-card'));
    expect(card, findsOneWidget);
    expect(find.text('EVERYDAY'), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.byType(HabitButton)),
      findsNWidgets(looseCardAfter + 2),
    );
    await tester.pump(const Duration(seconds: 2));
  });
}
