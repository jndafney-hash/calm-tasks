import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Test Run pill; long-press and drag reorders the pills', (
    tester,
  ) async {
    // Wide enough for both pills (Test Run's shows two counts).
    tester.view.physicalSize = const Size(1800, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    await store.setPref('tools_order', 'testrun,shopping');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final run = find.textContaining('Test Run');
    final shop = find.textContaining('Shopping');
    expect(run, findsOneWidget);
    // Saved order: Test Run first.
    expect(tester.getCenter(run).dx, lessThan(tester.getCenter(shop).dx));

    // Long-press Shopping and drag it in front of Test Run.
    final g = await tester.startGesture(tester.getCenter(shop));
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(-25, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await g.up();
    await tester.pumpAndSettle();
    expect(store.pref('tools_order')!.split(',').first, 'shopping');

    await tester.tap(find.textContaining('Test Run'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining('Suggestions'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New feature'), findsOneWidget);
    expect(find.text('Bug report'), findsOneWidget);
  });
}
