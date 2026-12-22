import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/routine_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hygiene card: set up, pop bubbles, brush twice, hide', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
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

    await tester.tap(find.text('Add a hygiene routine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Today'));
    await tester.pumpAndSettle();

    expect(find.byType(RoutineCard), findsOneWidget);
    expect(find.text('A fresh start'), findsOneWidget);
    expect(
      find.textContaining('/ 6 steps', findRichText: true),
      findsOneWidget,
    );
    // Weekly ones not picked: not there.
    expect(find.text('Trim nails'), findsNothing);

    await tester.tap(find.text('Floss'));
    await tester.pumpAndSettle();
    expect(find.text('Getting fresh · 5 to go'), findsOneWidget);
    // Brushing counts twice.
    await tester.tap(find.text('Brush teeth'));
    await tester.pumpAndSettle();
    expect(find.text('Getting fresh · 5 to go'), findsOneWidget);
    await tester.tap(find.text('Brush teeth'));
    await tester.pumpAndSettle();
    expect(find.text('Getting fresh · 4 to go'), findsOneWidget);
    // Tapping a done one undoes it.
    await tester.tap(find.text('Floss'));
    await tester.pumpAndSettle();
    expect(find.text('Getting fresh · 5 to go'), findsOneWidget);

    for (final s in ['Floss', 'Shower', 'Wash face', 'Skincare', 'Deodorant']) {
      await tester.tap(find.text(s));
      await tester.pumpAndSettle();
    }
    expect(find.text('Squeaky clean ✨'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit routine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove card from Today'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineCard), findsNothing);
    expect(todayCardIds(store), isEmpty);
  });
}
