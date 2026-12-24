import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/habits.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/fitness_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Fitness card is offered even when other habits are due', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    await store.addHabit(
      Habit(
        id: 0,
        name: 'Read',
        color: 0xFF5B8DEF,
        createdAt: DateTime(2026, 12, 20),
      ),
    );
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
    final offer = find.byKey(const ValueKey('offer-fitness'));
    expect(offer, findsOneWidget);
    await tester.tap(offer);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Today'));
    await tester.pumpAndSettle();
    expect(find.byType(FitnessCard), findsOneWidget);
    expect(offer, findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });
}
