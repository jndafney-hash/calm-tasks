import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:io';

void main() {
  test('bundled cases parse', () {
    final c = parseCases(File('assets/testrun/cases.json').readAsStringSync());
    expect(c.length, greaterThan(40));
    expect(c.map((x) => x.id).toSet().length, c.length);
  });

  test('ideas from #testrun tasks and typed; reports', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: true);
    await store.addTask(title: 'Dark mode for widgets #testrun');
    final t = TestRun(
      store,
      loadCases: () async => '{"cases":[{"id":"x1","area":"Food","title":"Search","do":"d","expect":"e"},{"id":"x2","area":"Food","title":"Scan","do":"d","expect":"e"}]}',
    );
    await Future<void>.delayed(Duration.zero);
    await t.addIdea('Sort shopping by aisle');
    final s = t.suggestions;
    expect(s.map((x) => x.text), [
      'Dark mode for widgets',
      'Sort shopping by aisle',
    ]);
    expect(suggestionReport(s), contains('1. Dark mode for widgets'));
    await t.markSent([s.first.key]);
    expect(t.unsent, 1);

    await t.mark('x1', Verdict.works);
    await t.mark('x2', Verdict.problem);
    await t.note('x2', 'Camera stayed black');
    final r = caseReport(t.cases, t.results);
    expect(r, contains('1 work, 1 problem, 0 not checked'));
    expect(r, contains('✗ Food › Scan: Camera stayed black'));
    await t.markReportSent();
    expect(t.resultOf('x2').sentAt, isNotNull);
    expect(t.resultOf('x2').note, 'Camera stayed black');
  });

  testWidgets('Settings › Test run: tick a case, add a note', (tester) async {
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
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test run'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Weekly review screen');
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly review screen'));
    await tester.pumpAndSettle();
    expect(find.text('Send 1 to Claude'), findsOneWidget);

    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Problem').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Save screen never opened',
    );
    await tester.pumpAndSettle();
    final t = TestRun.of(store);
    expect(t.problems, 1);
    expect(t.resultOf(t.cases.first.id).note, 'Save screen never opened');
    expect(find.text('Send report to Claude'), findsOneWidget);
  });
}
