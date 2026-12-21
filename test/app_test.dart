import 'package:calm_tasks/app.dart';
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
    expect(find.text('Say hello to Calm Tasks'), findsOneWidget);

    // Quick add.
    await tester.tap(find.byTooltip('Add task').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy flowers');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Buy flowers'), findsOneWidget);

    // Details with subtasks and the note.
    await tester.tap(find.text('Say hello to Calm Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Subtasks'), findsOneWidget);
    expect(find.text('Tick off a task'), findsOneWidget);
    expect(find.text('0 of 3'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mark done').at(1));
    await tester.pumpAndSettle();
    expect(find.text('1 of 3'), findsOneWidget);

    // Lists tab shows the sub-list.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lists'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });
}
