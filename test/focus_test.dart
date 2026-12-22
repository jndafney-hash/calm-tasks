import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/focus.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/focus/focus_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime(2026, 12, 21, 9);

  test('a run: count down, pause keeps the time, next phase', () {
    var r = FocusRun.start(const FocusPlan(25, 5), t0, taskId: 3);
    final t10 = t0.add(const Duration(minutes: 10));
    expect(r.left(t10), const Duration(minutes: 15));
    expect(r.progress(t10), closeTo(0.4, 1e-9));
    r = r.pause(t10);
    expect(
      r.left(t0.add(const Duration(hours: 1))),
      const Duration(minutes: 15),
    );
    r = r.resume(t0.add(const Duration(hours: 1)));
    expect(r.end, t0.add(const Duration(hours: 1, minutes: 15)));
    expect(FocusRun.parse(r.toJson())!.end, r.end);
    final rest = r.next(r.end!);
    expect(
      (rest.phase, rest.round, rest.length),
      (FocusPhase.rest, 1, const Duration(minutes: 5)),
    );
    expect(rest.next(t0).round, 2);
    expect(FocusRun.parse('junk'), isNull);
    expect(formatTimer(const Duration(minutes: 25)), '25:00');
    expect(formatFocusMinutes(80), '1 h 20 min');
  });

  test('controller: finished focus counts, even while away', () async {
    var now = t0;
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load(seed: false);
    final task = await store.addTask(title: 'Write report');
    final c = FocusController(store);
    await c.start(taskId: task.id);
    // Away for 27 minutes: focus done, in the break.
    now = t0.add(const Duration(minutes: 27));
    await c.catchUp();
    expect(c.run!.phase, FocusPhase.rest);
    expect(store.focusOnTask(task.id), 25);
    // Away past the break: idle, ready for round 2.
    now = t0.add(const Duration(minutes: 40));
    await c.catchUp();
    expect(c.run, isNull);
    expect(c.message, contains('round 2'));
    // A stopped round keeps its minutes.
    await c.start();
    now = now.add(const Duration(minutes: 12, seconds: 30));
    await c.stop();
    expect(store.focusOnTask(task.id), 37);
    expect(store.focusOnDay(t0), 37);
    // Survives a restart.
    await c.start();
    final again = FocusController(store);
    expect(again.run?.taskId, task.id);
  });

  testWidgets('open the timer from Today, start and stop', (tester) async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => t0);
    await store.load(seed: false);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Focus timer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('25:00'), findsOneWidget);
    await tester.tap(find.text('Start focus'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Start focus'), findsOneWidget);
    await tester.tap(find.byTooltip('Close (the timer keeps going)'));
    await tester.pump(const Duration(milliseconds: 600));
  });
}
