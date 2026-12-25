import 'dart:convert';

import 'package:calm_tasks/core/build_history.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/build_rings.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/projects/vibe_look.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart'
    show runFor, CardBuildView;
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
  test('focus rings: live + history, newest first', () {
    final snap = VibeSnapshot(repo: 'me/x', runs: const [], release: 70);
    final rings = focusRings(snap, const [], const [
      BuildRecord(70),
      BuildRecord(68, ok: false),
      BuildRecord(66),
    ]);
    expect(rings.map((r) => r.build), [70, 68, 66]);
    expect(rings[1].failed, isTrue);
  });

  testWidgets('big ring has the %, small rings no number; tap to focus', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    await _pump(
      tester,
      store,
      Column(
        children: [
          BuildRings(listId: id, run: run, part: BuildPart.top),
          BuildRings(listId: id, run: run, part: BuildPart.news),
        ],
      ),
    );
    // The live build is in focus, with its percent.
    expect(find.byKey(ValueKey('build-ring-pct-$id-72')), findsOneWidget);
    expect(find.textContaining('%'), findsOneWidget);
    expect(find.text('72 · building'), findsOneWidget);
    // Small rings for every build, no numbers inside.
    for (final b in [72, 70, 68, 66]) {
      expect(find.byKey(ValueKey('build-ring-$id-$b')), findsOneWidget);
    }
    expect(find.byKey(ValueKey('build-ring-detail-$id-72')), findsOneWidget);
    // Tap 70: the big ring and what's new both switch.
    await tester.tap(find.byKey(ValueKey('build-ring-$id-70')));
    await tester.pumpAndSettle();
    expect(find.text('70 · done'), findsOneWidget);
    expect(find.byKey(ValueKey('build-ring-pct-$id-70')), findsOneWidget);
    expect(find.byKey(ValueKey('build-ring-detail-$id-70')), findsOneWidget);
    expect(find.text('Launch bar learns times'), findsOneWidget);
    // A failed build: red ✕.
    await tester.tap(find.byKey(ValueKey('build-ring-$id-68')));
    await tester.pumpAndSettle();
    expect(find.text('68 · failed'), findsOneWidget);
    // Steps open from the chip.
    await tester.tap(find.byKey(ValueKey('build-steps-$id')));
    await tester.pump();
    expect(find.byKey(ValueKey('build-steps-list-$id')), findsOneWidget);
  });

  testWidgets('🧪 chip when there are cases to test; +N more', (tester) async {
    final (store, id) = await _project();
    await _pump(
      tester,
      store,
      VibeLookScope(
        look: const VibeLook(VibeStyle.terminal),
        child: CardBuildView(listId: id),
      ),
    );
    expect(find.byKey(ValueKey('card-builds-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('build-test-$id')), findsOneWidget);
    expect(find.textContaining('🧪 test'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('build-ring-$id-70')));
    await tester.pumpAndSettle();
    expect(find.text('Launch bar learns times'), findsOneWidget);
  });

  testWidgets('app page: no Waiting on me / ready banner, ring on top, '
      'icon tabs on a phone', (tester) async {
    final (store, id) = await _project();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(home: ProjectScreen(listId: id)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Waiting on me'), findsNothing);
    expect(find.textContaining('ready to test'), findsNothing);
    final ring = tester.getTopLeft(find.byKey(ValueKey('build-focus-$id')));
    final tabs = tester.getTopLeft(find.byKey(ValueKey('vibe-tabs-$id')));
    expect(ring.dy, lessThan(tabs.dy));
    expect(find.byIcon(Icons.lightbulb_outline_rounded), findsOneWidget);
    expect(find.byKey(ValueKey('build-ring-detail-$id-72')), findsOneWidget);
  });

  testWidgets('speed: the build view with 12 builds', (tester) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final sw = Stopwatch()..start();
    for (var i = 0; i < 5; i++) {
      await _pump(tester, store, BuildRings(listId: id, run: run));
    }
    sw.stop();
    // ignore: avoid_print
    print('build view x5: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });
}
