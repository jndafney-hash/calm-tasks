import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/settings/test_run_link.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load();
  return store;
}

String _cases(List<(String, int, String)> c) => jsonEncode({
  'rev': 3,
  'cases': [
    for (final (id, b, t) in c)
      {
        'id': id,
        'build': b,
        'area': 'Player',
        'priority': 1,
        'title': t,
        'steps': ['Open it'],
        'expect': 'It works',
      },
  ],
});

/// A project linked to [repo], with its published Test Run.
Future<int> _project(TaskStore store, String repo, String cases) async {
  final p = await store.addList('Trailersaver', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, repo);
  await store.setPref('vibe.testrun.${p.id}', cases);
  return p.id;
}

void main() {
  test('each project has its own Test Run: cases, ideas, verdicts', () async {
    final store = await _store();
    final id = await _project(
      store,
      'me/trailersaver',
      _cases([('t1', 60, 'Mute by default'), ('t2', 61, 'Skip openings')]),
    );
    final calm = TestRun.of(store);
    final ts = TestRun.forProject(store, id);
    await Future<void>.delayed(Duration.zero);
    expect(ts.appName, 'Trailersaver');
    expect(ts.cases.map((c) => c.id), ['t1', 't2']);
    expect(ts.currentBuild, 61);
    expect(ts.changesIn(61), ['Skip openings']);

    // Ideas and results don't mix.
    await ts.addIdea('Shuffle favorites more');
    await calm.addIdea('Darker widgets');
    expect(ts.suggestions.map((s) => s.text), ['Shuffle favorites more']);
    expect(calm.suggestions.map((s) => s.text), contains('Darker widgets'));
    expect(
      calm.suggestions.map((s) => s.text),
      isNot(contains('Shuffle favorites more')),
    );
    await ts.mark('t1', Verdict.problem);
    expect(calm.results['t1'], isNull);
    expect(ts.results['t1']!.verdict, Verdict.problem);

    // A verdict on a whole build.
    await ts.setBuildVerdict(
      61,
      const BuildVerdict(
        verdict: Verdict.partly,
        expected: 'Sound off',
        happened: 'Loud at start',
        tags: ['Slow'],
      ),
    );
    expect(
      TestRun.forProject(store, id).buildVerdict(61)!.happened,
      'Loud at start',
    );
    final r = buildVerdictReport(ts.appName, 61, ts.buildVerdict(61)!);
    expect(r, contains('Trailersaver build 61: − Not quite'));
    expect(r, contains('What happened: Loud at start'));
    expect(
      suggestionReport(ts.suggestions, app: ts.appName),
      startsWith('Trailersaver'),
    );

    // Which one Test Run shows.
    expect(TestRun.shown(store), same(calm));
    await TestRun.setActive(store, id);
    expect(TestRun.shown(store), same(ts));
  });

  test('sync reads a repo\'s .calm/testrun.json', () async {
    final store = await _store();
    final cases = _cases([('t1', 60, 'Mute by default')]);
    final asked = <String>[];
    final sync = VibeSync(
      store,
      get: (u) async {
        final s = u.toString();
        asked.add(s);
        if (s.contains('/users/')) {
          return (
            200,
            utf8.encode(
              jsonEncode([
                {
                  'full_name': 'me/trailersaver',
                  'name': 'trailersaver',
                  'default_branch': 'main',
                  'pushed_at': '2026-12-22T10:00:00Z',
                },
              ]),
            ),
          );
        }
        if (s.endsWith('me/trailersaver/main/.calm/testrun.json')) {
          return (200, utf8.encode(cases));
        }
        return (404, <int>[]);
      },
    );
    sync.saveLogo = (id, bytes) async => null;
    VibeSync.use(store, sync);
    final was = VibeSync.enabled;
    VibeSync.enabled = true;
    addTearDown(() => VibeSync.enabled = was);
    await sync.sync(force: true);
    final ts = store.index.lists.firstWhere((l) => l.name == 'Trailersaver');
    expect(store.pref('vibe.testrun.${ts.id}'), cases);
  });

  testWidgets('switch projects in Test Run; page link defaults to Calm', (
    tester,
  ) async {
    final store = await _store();
    final id = await _project(
      store,
      'me/trailersaver',
      _cases([('t1', 60, 'Mute by default')]),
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
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    nav.push(TestRunScreen.route());
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('testrun-project'))).data,
      'Calm Tasks',
    );
    await tester.tap(find.byKey(const ValueKey('testrun-switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('pick-run-$id')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('testrun-project'))).data,
      'Trailersaver',
    );
    expect(find.text('Newest: build 60'), findsOneWidget);
    // How did build 60 go? Not quite, with what happened.
    await tester.tap(find.byKey(const ValueKey('project-build-verdict')));
    await tester.pumpAndSettle();
    // The build's checklist first (when it has cases), then the result.
    if (find.byKey(const ValueKey('bv-next')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('bv-next')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('bv-partly')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('bv-happened')),
      'Loud at start',
    );
    await tester.tap(find.byKey(const ValueKey('bv-tag-Slow')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('bv-save')));
    await tester.tap(find.byKey(const ValueKey('bv-save')));
    await tester.pumpAndSettle();
    final v = TestRun.forProject(store, id).buildVerdict(60)!;
    expect(v.verdict, Verdict.partly);
    expect(v.tags, ['Slow']);
    expect(VibeSync.of(store).testedOf(id), 60);
    nav.pop();
    await tester.pumpAndSettle();

    // A page's link: Calm Tasks first, switch to the project.
    await addTestRunEntryForTest(nav.context);
    await tester.pumpAndSettle();
    expect(find.text('For: Calm Tasks'), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-from')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('idea-for')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('pick-run-$id')));
    await tester.pumpAndSettle();
    expect(find.text('For: Trailersaver'), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-from')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Shuffle favorites more',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-add')));
    await tester.pumpAndSettle();
    expect(TestRun.forProject(store, id).suggestions.map((s) => s.text), [
      'Shuffle favorites more',
    ]);
    expect(
      TestRun.of(store).suggestions.map((s) => s.text),
      isNot(contains('Shuffle favorites more')),
    );
    await tester.pump(const Duration(seconds: 2));
  });
}

Future<void> addTestRunEntryForTest(BuildContext c) {
  addTestRunEntry(c, page: 'Shopping');
  return Future.value();
}
