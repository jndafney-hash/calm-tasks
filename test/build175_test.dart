import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testPlayer();
  testWidgets('one status card: note for green; hold-up tasks + note for '
      'yellow and red', (tester) async {
    var tick = 0;
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
    );
    await store.load(seed: false);
    final p = await store.addList('Office', kind: ListKind.project);
    final permit = await store.addTask(title: 'Get the permit', listId: p.id);
    final paint = await store.addTask(title: 'Buy paint', listId: p.id);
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
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();
    final x = ProjectExtras(store, p.id);

    Future<void> pick(String s) async {
      await tester.tap(find.byKey(ValueKey('status-pill-${p.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('status-$s')));
      await tester.pumpAndSettle();
    }

    // Yellow: task list and note in one card.
    await pick('yellow');
    expect(find.text("What's the hold up?"), findsOneWidget);
    expect(find.byKey(ValueKey('hold-task-${paint.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('hold-task-${permit.id}')));
    await tester.enterText(
      find.byKey(const ValueKey('status-note-text')),
      'City is slow',
    );
    await tester.tap(find.byKey(const ValueKey('status-note-save')));
    await tester.pumpAndSettle();
    expect(x.hold.status, ProjectStatus.yellow);
    expect(x.hold.taskId, permit.id);
    expect(x.hold.reason, 'City is slow');

    // Red: same card, plus check back.
    await pick('red');
    expect(find.text("What's the hold up?"), findsOneWidget);
    expect(find.byKey(const ValueKey('hold-back-7')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('hold-task-${paint.id}')));
    await tester.enterText(
      find.byKey(const ValueKey('status-note-text')),
      'Store is out of stock',
    );
    await tester.tap(find.byKey(const ValueKey('hold-back-7')));
    await tester.tap(find.byKey(const ValueKey('status-note-save')));
    await tester.pumpAndSettle();
    expect(x.hold.status, ProjectStatus.red);
    expect(x.hold.taskId, paint.id);
    expect(x.hold.back, DateTime(2026, 12, 30));
    expect(find.textContaining('Held up by: Buy paint'), findsWidgets);

    // Green: just the note.
    await pick('green');
    expect(find.text("What's the hold up?"), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('status-note-text')),
      'Back on track',
    );
    await tester.tap(find.byKey(const ValueKey('status-note-save')));
    await tester.pumpAndSettle();
    expect(x.hold.status, ProjectStatus.green);
    expect(x.hold.taskId, isNull);
    expect(x.hold.reason, 'Back on track');
    await tester.pump(const Duration(seconds: 2));
  });
}

String _many() {
  final l = [
    for (var i = 0; i < 25; i++)
      '{"id":"m$i","area":"Food","title":"Case $i","steps":["Step a$i"],'
          '"expect":"e"}',
  ];
  return '{"cases":[${l.join(',')}]}';
}

void testPlayer() {
  testWidgets('testing card: ✓ / yellow − / red ×, notes any time, ↗ opens '
      'right at the case', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => _many());
    TestRun.use(store, t);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final last = t.toTest.last;
    await t.play(last.id);
    await tester.pumpAndSettle();

    // Notes from the top right, before ticking anything.
    await tester.tap(find.byKey(const ValueKey('mini-notes')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('mini-note-text')),
      'Button felt slow',
    );
    await tester.tap(find.byKey(const ValueKey('mini-note-save')));
    await tester.pumpAndSettle();
    expect(t.resultOf(last.id).note, 'Button felt slow');

    // Tick the step: three answers.
    await tester.tap(find.text('1. ${last.checklist.first}'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('mini-pass')), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('mini-fail')), findsOneWidget);

    // ↗ opens Test Run scrolled to this case.
    await tester.tap(find.byKey(const ValueKey('mini-open')));
    await tester.pumpAndSettle();
    expect(find.byType(TestRunScreen), findsOneWidget);
    final y = tester.getTopLeft(find.text('Working on')).dy;
    expect(y, lessThan(400));

    // Not quite: yellow, kept for Claude with the note.
    await t.mark(last.id, null);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await t.play(last.id);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-partly')));
    await tester.pumpAndSettle();
    // Asks right in the popup now: note, where it goes, Done.
    expect(find.byKey(const ValueKey('mini-bad-note')), findsOneWidget);
    expect(find.byKey(const ValueKey('mini-to-later')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mini-bad-done')));
    await tester.pumpAndSettle();
    expect(t.resultOf(last.id).verdict, Verdict.partly);
    expect(
      caseReport(t.active, t.results),
      contains('− Not quite: Food › ${last.title}: Button felt slow'),
    );
  });
}
