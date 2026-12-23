import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _cases =
    '{"cases":[{"id":"x1","area":"Food","title":"Search food","build":107,'
    '"steps":["Open Food","Type milk"],"expect":"Results show"},'
    '{"id":"x2","area":"Calendar","title":"Add event","build":109,'
    '"do":"d","expect":"e"},'
    '{"id":"x3","area":"Notes","title":"Pin a note","build":109,'
    '"do":"d","expect":"e"}]}';

void main() {
  test(
    'next build: after the one you are on, what is building, and what you sent',
    () async {
      expect(nextBuildFromRuns(const []), 0);
      RunInfo r(int n, String b, String st, [String? c]) =>
          RunInfo(number: n, branch: b, status: st, conclusion: c);
      // Last thing was a finished main build: the next change is two up.
      expect(nextBuildFromRuns([r(117, 'main', 'completed', 'success')]), 119);
      // A check running: its main build (119) is taken, so 121.
      expect(
        nextBuildFromRuns([
          r(118, 'claude/x', 'in_progress'),
          r(117, 'main', 'completed', 'success'),
        ]),
        121,
      );
      // A failed check doesn't make a build.
      expect(
        nextBuildFromRuns([r(118, 'claude/x', 'completed', 'failure')]),
        120,
      );
      // A batch sent for 119 before it starts: the next one joins 119
      // (build 157; it used to jump to 121 with every send).
      final store = TaskStore(MemoryTaskRepository());
      await store.load(seed: false);
      final t = TestRun(store, loadCases: () async => _cases);
      expect(t.nextBuild(117), 119);
      expect(t.nextBuild(117, fromRuns: 121), 121);
      await t.noteSentFor(119);
      expect(t.nextBuild(117), 119);
      expect(t.nextBuild(121), 123);
    },
  );

  test('build batch report: sorted sections, exact words', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => _cases);
    await Future<void>.delayed(Duration.zero);
    await t.addIdea('Dark widgets');
    await t.addIdea('Total is wrong', bug: true);
    await t.mark('x1', Verdict.problem);
    await t.note('x1', 'No results for milk');
    // A problem only joins the cart once you put it there.
    await t.addToBatch(['x1']);
    await t.mark('x2', Verdict.works);
    expect(t.batch.toSet(), {'x1', 'x2'});
    await t.addToBatch([for (final s in t.suggestions) s.key]);
    final b = t.batchItems;
    expect(b.ideas.length, 2);
    expect(b.cases.map((c) => c.id), ['x1', 'x2']);
    final r = batchReport(
      ideas: b.ideas,
      cases: b.cases,
      results: t.results,
      build: 109,
      next: TestRun.nextBuildAfter(109),
    );
    expect(r, startsWith("Calm Tasks build 111 (I'm on 109)"));
    expect(r.indexOf('Features:'), lessThan(r.indexOf('Bugs:')));
    expect(r, contains("Didn't work:"));
    expect(r, contains(': No results for milk'));
    expect(r, contains('✓ Calendar › Add event'));
    expect(r, isNot(contains('For this build')));
    // Sending empties the cart.
    await t.markSent([for (final s in b.ideas) s.key]);
    await t.markReportSent(only: {'x1', 'x2'});
    await t.dropFromBatch(t.batch);
    expect(t.batchItems.ideas, isEmpty);
    expect(t.batchItems.cases, isEmpty);
  });

  testWidgets('Test Run › Home: cart, queue, checkout, changelog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 3400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load(seed: false);
    await store.setPref('tools_order', 'testrun');
    final t = TestRun(store, loadCases: () async => _cases);
    TestRun.use(store, t);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await t.addIdea('Dark widgets');
    await t.mark('x1', Verdict.problem);
    await t.addToBatch(['x1']);
    await tester.tap(find.textContaining('Test Run ·'));
    await tester.pumpAndSettle();
    // Home first: next build, the problem is already in the batch.
    expect(find.byKey(const ValueKey('next-build')), findsOneWidget);
    expect(find.byKey(const ValueKey('build-progress')), findsNothing);
    expect(find.text('PROBLEMS TO FIX · 1'), findsOneWidget);
    expect(find.text('Send 1 to Claude'), findsOneWidget);

    // The queue (folded) lists ideas in order; + puts one in the build.
    await tester.tap(find.text('Queued suggestions · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.playlist_add_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('NEW FEATURES · 1'), findsOneWidget);
    expect(find.text('Send 2 to Claude'), findsOneWidget);

    // Changelog: newest build open, problems in Try again.
    expect(find.text('Build 109'), findsOneWidget);
    expect(find.text('Build 107'), findsOneWidget);
    expect(find.text('Try again · 1'), findsOneWidget);

    // Checkout sends everything and empties the cart.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    await tester.tap(find.byKey(const ValueKey('checkout')));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Nothing to send yet'), findsOneWidget);
    expect(t.suggestions.single.sentAt, isNotNull);
    expect(t.results['x1']!.sentAt, isNotNull);

    // Cards: Add to build / Send now.
    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Add to').first);
    await tester.pumpAndSettle();
    expect(t.batch.length, 1);
    expect(find.textContaining('In '), findsWidgets);

    // Each case shows its build; sort by Build number groups them.
    expect(find.byKey(const ValueKey('build-x2')), findsOneWidget);
    await t.setSort(TestRunSort.build);
    await t.setShow(CaseFilter.all);
    await tester.pumpAndSettle();
    final b109 = tester.getTopLeft(find.textContaining('Build 109 ·')).dy;
    final b107 = tester.getTopLeft(find.textContaining('Build 107 ·')).dy;
    expect(b109, lessThan(b107));
  });
}
