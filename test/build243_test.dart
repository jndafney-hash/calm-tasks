import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Overdue folded with a red dot; big Today heading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    await store.setPref('today_mode', 'tasks');
    await store.addTask(title: 'Pay Phone Bill', due: DateTime(2026, 12, 23));
    await store.addTask(title: 'Water plants', due: DateTime(2026, 12, 24));
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('overdue-dot')), findsOneWidget);
    expect(find.text('Holding you up'), findsOneWidget);
    expect(find.text('Pay Phone Bill'), findsNothing);
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Thu, Dec 24 · 1 task'), findsOneWidget);
    expect(find.text('Water plants'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('section-overdue')));
    await tester.pumpAndSettle();
    expect(find.text('Pay Phone Bill'), findsOneWidget);
    expect(store.pref('overdue.open'), '2026-12-24');
    await tester.pumpWidget(const SizedBox());
  });
}
