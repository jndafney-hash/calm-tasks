import 'dart:convert';

import 'package:calm_tasks/core/build_history.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/notify_links.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/build_rings.dart';
import 'package:calm_tasks/ui/projects/vibe_history.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart' show runFor;
import 'package:calm_tasks/ui/projects/vibe_tabs.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 25, 15);
var _tick = 0;

Map<String, Object?> _run(
  int n,
  String status,
  Duration ago, {
  String? end,
  String title = '',
  String branch = 'main',
}) {
  String t(Duration d) => _now.subtract(d).toUtc().toIso8601String();
  return {
    'id': 9000 + n,
    'run_number': n,
    'head_branch': branch,
    'status': status,
    'conclusion': end,
    'run_started_at': t(ago),
    'updated_at': t(ago - const Duration(minutes: 20)),
    'display_title': title,
  };
}

Map<String, Object?> _case(String id, int build, String title) => {
  'id': id,
  'build': build,
  'area': 'Player',
  'priority': 1,
  'title': title,
  'why': 'w',
  'steps': ['Open it'],
  'expect': 'It works',
};

Future<(TaskStore, int)> _project() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => _now.add(Duration(microseconds: _tick++)),
  );
  await store.load();
  final p = await store.addList('Trailersaver', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, 'me/trailersaver');
  await store.setPref(
    'vibe.testrun.${p.id}',
    jsonEncode({
      'rev': 3,
      'cases': [
        _case('c-new', 70, 'Launch bar learns times'),
        _case('c-old', 66, 'Shuffle skips recent games'),
        _case('c-older', 64, 'Launch screen fades in'),
      ],
    }),
  );
  final runs = parseRuns(
    jsonEncode({
      'workflow_runs': [
        _run(72, 'in_progress', const Duration(minutes: 4)),
        _run(70, 'completed', const Duration(hours: 1), end: 'success'),
        _run(68, 'completed', const Duration(hours: 3), end: 'failure'),
        _run(
          66,
          'completed',
          const Duration(hours: 5),
          end: 'success',
          title: 'Build 66: shuffle',
        ),
      ],
    }),
  );
  await store.setPref(
    'vibe.snap.${p.id}',
    jsonEncode(
      VibeSnapshot(repo: 'me/trailersaver', runs: runs, release: 70).toJson(),
    ),
  );
  await store.setPref(
    'vibe.history.${p.id}',
    jsonEncode([for (final r in mergeBuildRecords(const [], runs)) r.toJson()]),
  );
  return (store, p.id);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget child) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  test('steps, build records, revert prompt, bell link', () {
    final steps = parseSteps(
      jsonEncode({
        'jobs': [
          {
            'steps': [
              {'name': 'Set up job', 'status': 'completed'},
              {
                'name': 'Run tests',
                'status': 'completed',
                'conclusion': 'success',
                'started_at': '2026-12-25T15:00:00Z',
                'completed_at': '2026-12-25T15:05:02Z',
              },
              {'name': 'Build APK', 'status': 'in_progress'},
              {'name': 'Post checkout', 'status': 'queued'},
            ],
          },
        ],
      }),
    );
    expect(steps.map((s) => s.name), ['Run tests', 'Build APK']);
    expect(steps.first.ok, isTrue);
    expect(stepTime(steps.first.took()!), '5:02');
    expect(steps.last.running, isTrue);
    expect(parseSteps('nope'), isEmpty);

    final runs = parseRuns(
      jsonEncode({
        'workflow_runs': [
          _run(5, 'completed', Duration.zero, end: 'success', title: 'b5'),
          _run(4, 'completed', Duration.zero, end: 'cancelled'),
          _run(3, 'completed', Duration.zero, end: 'failure'),
          _run(6, 'in_progress', Duration.zero),
        ],
      }),
    );
    expect(runs.firstWhere((r) => r.number == 5).id, 9005);
    final recs = mergeBuildRecords([const BuildRecord(1, title: 'old')], runs);
    expect(recs.map((r) => r.build), [5, 3, 1]);
    expect(recs[1].ok, isFalse);
    final back = decodeBuildRecords(
      jsonDecode(jsonEncode([for (final r in recs) r.toJson()])),
    );
    expect(back.map((r) => (r.build, r.ok, r.title)).toList(), [
      (5, true, 'b5'),
      (3, false, ''),
      (1, true, 'old'),
    ]);

    final p = revertPrompt(
      app: 'Calm Tasks',
      repo: 'me/app',
      build: 338,
      current: 342,
      undone: {
        342: ['Rings'],
        340: [],
      },
    );
    expect(p, contains('Revert Calm Tasks (me/app) to build 338'));
    expect(p, contains('- 342: Rings'));
    expect(p, contains('- 340: (no notes)'));
    expect(p, contains('migrations'));

    final l = parseNotifyLink(vibeBuildLink('me/app', 342))!;
    expect((l.kind, l.repo, l.arg), ('vibe_build', 'me/app', '342'));
  });

  testWidgets('rings: one per build, tap shows that build\'s changes', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    await _pump(tester, store, BuildRings(listId: id, run: run));
    expect(find.byKey(ValueKey('build-ring-$id-72')), findsOneWidget);
    expect(find.byKey(ValueKey('build-ring-$id-70')), findsOneWidget);
    // The running build is picked first, with a bell.
    expect(find.byKey(ValueKey('build-ring-detail-$id-72')), findsOneWidget);
    expect(find.byKey(ValueKey('bell-$id-72')), findsOneWidget);
    expect(find.byKey(ValueKey('bell-$id-70')), findsNothing);
    await tester.tap(find.byKey(ValueKey('build-ring-$id-70')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('build-ring-detail-$id-70')), findsOneWidget);
    expect(find.text('Launch bar learns times'), findsOneWidget);
    expect(find.text('Shuffle skips recent games'), findsNothing);
  });

  testWidgets('a bell notification opens on that build\'s ring', (
    tester,
  ) async {
    final (store, id) = await _project();
    await store.setQuietPref(pickRingKey(id), '70');
    await _pump(tester, store, BuildRings(listId: id, run: runFor(store, id)));
    expect(find.byKey(ValueKey('build-ring-detail-$id-70')), findsOneWidget);
    expect(store.pref(pickRingKey(id)), '');
  });

  testWidgets('History: every build, search, revert needs the number', (
    tester,
  ) async {
    final (store, id) = await _project();
    await setVibeTab(store, id, 4);
    await _pump(tester, store, VibeTabs(listId: id));
    expect(find.byKey(ValueKey('vibe-tab-$id-history')), findsOneWidget);
    for (final b in [70, 68, 66, 64]) {
      expect(find.byKey(ValueKey('vibe-history-$b')), findsOneWidget);
    }
    expect(find.text('68 ✕ failed'), findsOneWidget);
    // The newest one and failed ones can't be reverted to.
    expect(find.byKey(const ValueKey('vibe-revert-70')), findsNothing);
    expect(find.byKey(const ValueKey('vibe-revert-68')), findsNothing);
    await tester.enterText(
      find.byKey(ValueKey('vibe-history-search-$id')),
      'shuffle',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vibe-history-66')), findsOneWidget);
    expect(find.byKey(const ValueKey('vibe-history-70')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('vibe-revert-66')));
    await tester.pumpAndSettle();
    expect(find.text('Revert to build 66?'), findsOneWidget);
    expect(find.textContaining('70: Launch bar learns times'), findsOneWidget);
    FilledButton confirm() => tester.widget<FilledButton>(
      find.byKey(const ValueKey('vibe-revert-confirm')),
    );
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('vibe-revert-type')), '6');
    await tester.pump();
    expect(confirm().onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('vibe-revert-type')),
      '66',
    );
    await tester.pump();
    expect(confirm().onPressed, isNotNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Revert to build 66?'), findsNothing);
  });

  testWidgets('the build by the name', (tester) async {
    final (store, id) = await _project();
    await _pump(tester, store, BuildChip(listId: id));
    expect(find.text('▶ 70'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('build-chip-$id')));
    await tester.pump();
    expect(vibeTabOf(store, id), 4);
  });
}
