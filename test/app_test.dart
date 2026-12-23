import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows seeded tasks, adds one, opens details', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: true);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Good morning'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Say hello to Calm Tasks'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Say hello to Calm Tasks'), findsOneWidget);

    // Quick add: + opens the menu, Task.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Buy flowers');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-save')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Buy flowers'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Buy flowers'), findsOneWidget);

    // Details with subtasks and the note.
    await tester.ensureVisible(find.text('Say hello to Calm Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Say hello to Calm Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Subtasks'), findsOneWidget);
    expect(find.text('Tick off a task'), findsOneWidget);
    expect(find.text('0 of 3'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mark done').at(1));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3'), findsOneWidget);

    // Today's Lists button shows the sub-list.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lists and projects'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Notes tab: + makes a note, typing saves it, it shows as a card.
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-notes')));
    await tester.pumpAndSettle();
    expect(find.text('Your notes live here'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tool-add-Notes')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Standup');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Standup'), findsOneWidget);
    expect(store.allNotes.single.title, 'Standup');
  });

  testWidgets('calendar switches between month, week and day', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: true);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();

    final month =
        '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][DateTime.now().month - 1]} ${DateTime.now().year}';
    expect(find.text(month), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);

    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week').last);
    await tester.pumpAndSettle();
    expect(find.text('Week'), findsOneWidget);

    await tester.tap(find.byTooltip('Change view'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day').last);
    await tester.pumpAndSettle();
    expect(find.text('Day'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets('water: take one off and fix mistakes', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 9),
    );
    await store.load(seed: true);
    final water = await store.addHabit(
      Habit(
        id: 0,
        name: 'Water',
        color: 0xFF5B8DB8,
        createdAt: DateTime(2026, 12, 1),
        kind: HabitKind.amount,
        target: 8,
        step: 1,
        glass: true,
      ),
    );
    final day = DateTime(2026, 12, 21);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final start = store.habits.valueOn(water.id, day);
    for (var i = 0; i < 3; i++) {
      await store.tapHabit(water, day);
    }
    await tester.pumpAndSettle();
    expect(store.habits.valueOn(water.id, day), start + 3 * water.step);

    await tester.tap(find.byTooltip('Take one off').first);
    await tester.pumpAndSettle();
    expect(store.habits.valueOn(water.id, day), start + 2 * water.step);

    await tester.tap(find.byTooltip("Today's glasses"));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    expect(store.habits.valueOn(water.id, day), start + water.step);
    await tester.tap(find.text('Undo').last);
    await tester.pumpAndSettle();
    expect(store.habits.valueOn(water.id, day), start + 2 * water.step);
    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(store.habits.valueOn(water.id, day), 0);
  });
}
