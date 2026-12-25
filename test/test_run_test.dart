import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter/services.dart';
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
    expect(
      suggestionReport(s),
      contains(
        '1. Dark mode for widgets\n   Areas affected: All relevant areas',
      ),
    );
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
    // Added from a page's link: filed there, as a bug if it's one.
    await t.addIdea('Total is wrong', page: 'Shopping', bug: true);
    final bug = t.suggestions.firstWhere((x) => x.text == 'Total is wrong');
    expect((bug.from, bug.bug), ('Shopping', true));
    expect(suggestionReport(t.suggestions), contains('Total is wrong\n'));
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
    await tester.tap(find.text('Test Run'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining('Suggestions'),
      ),
    );
    await tester.pumpAndSettle();
    await TestRun.of(store).addIdea('Weekly review screen');
    await tester.pumpAndSettle();
    // Idea cards: bold title, a Send button, related cases.
    expect(find.text('Weekly review screen'), findsOneWidget);
    expect(find.text('Send now'), findsOneWidget);
    expect(find.textContaining('Add to'), findsOneWidget);
    expect(find.text('Link a case'), findsOneWidget);
    // No big Send button: Home sends the batch.
    expect(find.text('Send it to Claude'), findsNothing);

    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    final problem = find.widgetWithText(OutlinedButton, 'Problem').first;
    await tester.ensureVisible(problem);
    await tester.pumpAndSettle();
    await tester.tap(problem);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('case-note')),
      'Save screen never opened',
    );
    // Saved once you pause typing.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    final t = TestRun.of(store);
    expect(t.problems, 1);
    final id = t.cases
        .firstWhere((c) => t.resultOf(c.id).note == 'Save screen never opened')
        .id;
    // A problem waits in Testing until you pick: send now or a build.
    expect(t.inBatch(id), isFalse);
    expect(find.byKey(const ValueKey('problem-decide')), findsOneWidget);

    // Sending moves the tested case to Sent; the list is just what's new.
    final before = t.active.length;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    final sendNow = find.descendant(
      of: find.byKey(const ValueKey('problem-decide')),
      matching: find.text('Send now'),
    );
    await tester.ensureVisible(sendNow);
    await tester.pumpAndSettle();
    await tester.tap(sendNow);
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(t.active.length, before - 1);
    expect(t.problems, 0);
    expect(find.textContaining('Sent 1 item to Claude'), findsOneWidget);
    // A second report can't repeat it.
    expect(
      caseReport(t.active, t.results),
      isNot(contains('Save screen never opened')),
    );

    await tester.tap(find.byTooltip('Trash can'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Finished ·'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Save screen never opened'), findsOneWidget);
    expect(find.textContaining('sent'), findsWidgets);
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(t.active.map((c) => c.id), contains(id));
    expect(find.textContaining('Nothing finished yet'), findsOneWidget);
  });

  test('your own cases and drafts', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => '{"cases":[]}');
    await Future<void>.delayed(Duration.zero);
    await t.setDraft('idea', 'Half-typed idea');
    expect(
      TestRun(store, loadCases: () async => '{"cases":[]}').draft('idea'),
      'Half-typed idea',
    );
    final c = await t.saveCase(
      area: 'Food',
      title: 'Scan with flashlight',
      what: '1. Open Food\n2. Scan',
      expect: 'Torch works',
    );
    expect(t.cases.single.mine, isTrue);
    await t.mark(c.id, Verdict.problem);
    await t.note(c.id, 'Torch stayed off');
    final r = caseReport(t.cases, t.results);
    expect(r, contains('☐ 1) Open Food'));
    expect(t.cases.single.checklist, ['Open Food', 'Scan']);
    expect(r, contains('Expected: Torch works'));
    await t.saveCase(
      id: c.id,
      area: 'Food',
      title: 'Renamed',
      what: '',
      expect: '',
    );
    expect(t.cases.single.title, 'Renamed');
    await t.deleteCase(c.id);
    expect(t.cases, isEmpty);
    expect(t.resultOf(c.id).verdict, isNull);
  });

  testWidgets('writing a case: kept when you leave; new idea with a title', (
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
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Run'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining('Suggestions'),
      ),
    );
    await tester.pumpAndSettle();

    // New idea: a title, and what's typed is kept if you leave.
    await tester.tap(find.text('New feature'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-title')),
      'Dark widgets',
    );
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Widgets follow dark mode',
    );
    // A numbered list: as many lines as you like.
    await tester.tap(find.byKey(const ValueKey('idea-add-line')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-1')),
      'Calendar too',
    );
    await tester.pumpAndSettle();
    expect(find.text('2.'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Steps for Claude'), findsNothing);
    // Examples and Areas affected sit above Notes now.
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Notes'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.widgetWithText(TextField, 'Notes'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('New feature'));
    await tester.pumpAndSettle();
    expect(find.text('Widgets follow dark mode'), findsOneWidget);
    // It asks before carrying on with last time's words.
    expect(find.text('Pick up where you left off?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-yes')));
    await tester.pumpAndSettle();
    // Priority, a new section, a tag and the build, right on New idea.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('idea-add-tag')),
      100,
      scrollable: list,
    );
    await tester.tap(find.text(ideaLevelName(1)).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-new-section')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('section-name')),
      'Widgets',
    );
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Add')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-add-tag')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ui');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('#1 of 1'), findsOneWidget);
    // Add to build sits at the top, next to Send now.
    // Back to the top, where it sits.
    await tester.fling(list, const Offset(0, 3000), 4000);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finish-send')), findsOneWidget);
    expect(find.byKey(const ValueKey('finish-save')), findsOneWidget);
    // Add to build ▾ › the next build: saves it into that build.
    await tester.tap(find.byKey(const ValueKey('finish-build')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuItem<int>).first);
    await tester.pumpAndSettle();
    final idea = TestRun.of(store).suggestions.single;
    final run = TestRun.of(store);
    expect(idea.text, 'Widgets follow dark mode\nCalendar too');
    expect(idea.bug, isFalse);
    expect(run.ideaPriority(idea), 1);
    expect(run.ideaSection(idea), 'Widgets');
    expect(run.tagsOf(idea.key), ['ui']);
    expect(run.inBatch(idea.key), isTrue);
    expect(run.allSections, contains('Widgets'));
    // The open idea has Add to build and Send now too.
    await run.setInBatch(idea.key, false);
    await tester.tap(find.text('Dark widgets'));
    await tester.pumpAndSettle();
    expect(find.text('Send now'), findsOneWidget);
    await tester.tap(find.textContaining('Add to'));
    await tester.pumpAndSettle();
    expect(run.inBatch(idea.key), isTrue);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(idea.text, 'Widgets follow dark mode\nCalendar too');
    expect(idea.brief.title, 'Dark widgets');
    expect(find.text('Dark widgets'), findsOneWidget);

    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write a case'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'What to test'),
      'Scan with flashlight',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write a case'));
    await tester.pumpAndSettle();
    expect(
      find.text('Scan with flashlight', skipOffstage: false),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.widgetWithText(TextField, 'Steps'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Steps'),
      '1. Open Food\n2. Tap scan',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('Scan with flashlight', skipOffstage: false),
      findsOneWidget,
    );
    expect(TestRun.of(store).mine.single.what, '1. Open Food\n2. Tap scan');
  });

  test('ideas: details, steps, files, #testrun from plants; cases from ideas', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    await store.setPref(
      'plants',
      '[{"id":"p1","name":"Fern","notes":"Sort by room #testrun","every":7}]',
    );
    var cases = '{"cases":[]}';
    final t = TestRun(store, loadCases: () async => cases);
    await Future<void>.delayed(Duration.zero);
    final key = await t.addIdea(
      'Bigger plant photos',
      brief: const IdeaBrief(
        details: 'They look tiny',
        steps: '1. Open Plants\n2. Tap Fern',
        files: ['/x/testrun_files/123_shot.png'],
      ),
    );
    final all = t.suggestions;
    expect(all.map((s) => s.from), containsAll(['Plant', 'Test Run']));
    final mine = all.firstWhere((s) => s.key == key);
    expect(mine.brief.stepList, ['Open Plants', 'Tap Fern']);
    final r = suggestionReport([mine]);
    // Your words, each field named; no added instructions.
    expect(r, contains('\n   Notes: They look tiny'));
    expect(r, isNot(contains('my words')));
    expect(r, isNot(contains('Test Run case')));
    expect(r, contains('2) Tap Fern'));
    expect(r, contains('Files: shot.png'));
    expect(r, contains('ref $key'));
    expect(store.tagged('testrun').tools.single.title, 'Fern');

    // Claude ships a case made from it: the idea moves out of the list.
    cases =
        '{"cases":[{"id":"c1","area":"Plants","title":"Big photos",'
        '"idea":"$key","steps":["Open Plants","Tap Fern","Photo fills the top"]}]}';
    final t2 = TestRun(store, loadCases: () async => cases);
    await Future<void>.delayed(Duration.zero);
    expect(t2.suggestions.firstWhere((s) => s.key == key).caseId, 'c1');
    expect(t2.unsent, 1); // only the plant one is left
    await t2.tickStep('c1', 1, true);
    await t2.mark('c1', Verdict.problem);
    expect(t2.resultOf('c1').ticked, {1});
    final rep = caseReport(t2.cases, t2.results);
    expect(rep, contains('☐ 1) Open Plants'));
    expect(rep, contains('☑ 2) Tap Fern'));
  });
}
