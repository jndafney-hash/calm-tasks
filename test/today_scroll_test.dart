import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/widgets/check_circle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Today keeps its place when you tap things', (tester) async {
    final now = DateTime(2026, 12, 23, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load(seed: false);
    for (var i = 0; i < 30; i++) {
      await store.addTask(title: 'Task $i', due: DateTime(2026, 12, 23));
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
    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    double at() => tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    final before = at();
    expect(before, greaterThan(300));
    // Tick a task.
    await tester.tap(find.byType(CheckCircle).hitTestable().first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    // Something rebuilding the page (weather, sync): still in place.
    store.refresh();
    await tester.pumpAndSettle();
    expect(at(), closeTo(before, 2));
    // Build 169: switching view never jumps to the top, and Tasks comes
    // back where you left it.
    await store.setPref('today_mode', 'projects');
    await tester.pumpAndSettle();
    final projectsAt = at();
    final room = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .maxScrollExtent;
    expect(projectsAt, closeTo(before.clamp(0, room), 2));
    await store.setPref('today_mode', 'tasks');
    await tester.pumpAndSettle();
    expect(at(), closeTo(before, 2));
  });
}
