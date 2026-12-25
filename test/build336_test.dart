import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart';
import 'package:calm_tasks/ui/projects/vibe_tabs.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 24, 9);
var _tick = 0;

Map<String, Object?> _run(int n, String status, Duration ago, [String? end]) {
  String t(Duration d) => _now.subtract(d).toUtc().toIso8601String();
  return {
    'run_number': n,
    'head_branch': 'main',
    'status': status,
    'conclusion': end,
    'run_started_at': t(ago),
    'updated_at': t(ago - const Duration(minutes: 6)),
  };
}

Map<String, Object?> _case(String id, String title) => {
  'id': id,
  'build': 62,
  'area': 'Player',
  'priority': 1,
  'title': title,
  'why': 'w',
  'steps': ['Open it', 'Look'],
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
        _case('c-launch', 'Launch screen fades in'),
        _case('c-shuffle', 'Shuffle skips recent games'),
      ],
    }),
  );
  final runs = parseRuns(
    jsonEncode({
      'workflow_runs': [
        _run(64, 'in_progress', const Duration(minutes: 3)),
        _run(62, 'completed', const Duration(hours: 3), 'success'),
      ],
    }),
  );
  await store.setPref(
    'vibe.snap.${p.id}',
    jsonEncode(
      VibeSnapshot(repo: 'me/trailersaver', runs: runs, release: 62).toJson(),
    ),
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
  test('live numbers: %, minutes left, done at, slow', () {
    final n = liveNumbers(
      const BuildProgress(
        BuildStage.building,
        build: 64,
        fraction: 0.643,
        left: Duration(minutes: 6, seconds: 20),
      ),
      _now,
    );
    expect(n.percent, 64);
    expect(n.minutesLeft, 6);
    expect(n.doneAt, _now.add(const Duration(minutes: 6)));
    expect(n.slow, isFalse);
    final slow = liveNumbers(
      const BuildProgress(
        BuildStage.building,
        fraction: 0.97,
        left: Duration(minutes: 1),
      ),
      _now,
    );
    expect(slow.percent, 97);
    expect(slow.slow, isTrue);
    // Never 0% or 100% while it's moving.
    expect(
      liveNumbers(const BuildProgress(BuildStage.building), _now).percent,
      1,
    );
  });

  testWidgets('a moving build shows its %, time left and done at', (
    tester,
  ) async {
    final (store, id) = await _project();
    await _pump(tester, store, VibePanel(listId: id));
    expect(find.byKey(const ValueKey('coming-pct-64')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    final pct = find.descendant(
      of: find.byKey(const ValueKey('coming-pct-64')),
      matching: find.byType(Text),
    );
    expect(tester.widget<Text>(pct).data, endsWith('%'));
    final live = tester.widget<Text>(
      find.byKey(const ValueKey('coming-live-64')),
    );
    expect(live.data, contains('min left · done ~'));
  });

  testWidgets('four tabs: Current, Queue, Entries, Tests', (tester) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    await tester.runAsync(() async {
      await run.addIdea('Trailer stutters on 4K', bug: true);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await run.addIdea('Pick trailers by genre');
    });
    await _pump(tester, store, VibeTabs(listId: id));
    // Current: the builds (the Vibe panel).
    expect(find.byKey(ValueKey('vibe-panel-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-decide-$id')), findsNothing);

    // Entries: both, filter to bugs, + queue one.
    await tester.tap(find.byKey(ValueKey('vibe-tab-$id-ideas')));
    await tester.pumpAndSettle();
    expect(find.text('Trailer stutters on 4K'), findsOneWidget);
    expect(find.text('Pick trailers by genre'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vibe-ideas-bug')));
    await tester.pumpAndSettle();
    expect(find.text('Pick trailers by genre'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('vibe-ideas-all')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(ValueKey('vibe-ideas-search-$id')),
      'genre',
    );
    await tester.pumpAndSettle();
    expect(find.text('Trailer stutters on 4K'), findsNothing);
    final key = run.suggestions.firstWhere((s) => s.text.contains('genre')).key;
    await tester.tap(find.byKey(ValueKey('vibe-idea-plan-$key')));
    await tester.pumpAndSettle();
    expect(run.inBatch(key), isTrue);
    // Build 347: it stays in Ideas, its track now at Planned.
    expect(find.text('Planned · next build'), findsOneWidget);

    // Queue: it's there, with the send button.
    await tester.tap(find.byKey(ValueKey('vibe-tab-$id-planned')));
    await tester.pumpAndSettle();
    expect(find.text('Pick trailers by genre'), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-queue-send-$id')), findsOneWidget);
    expect(find.text('\$ send-1-to-claude'), findsOneWidget);

    // Tests: by build, to test, start button; by name.
    await tester.tap(find.byKey(ValueKey('vibe-tab-$id-tests')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vibe-test-c-launch')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-tests-start-$id')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('vibe-tests-passed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vibe-test-c-launch')), findsNothing);
    // The tab is remembered.
    expect(vibeTabOf(store, id), 3);
  });

  testWidgets('a question puts Decide now on top of Current', (tester) async {
    final (store, id) = await _project();
    await store.setPref(
      'vibe.snap.$id',
      jsonEncode(
        VibeSnapshot(
          repo: 'me/trailersaver',
          note: const VibeNote(state: 'question', question: 'Mute by default?'),
          release: 62,
        ).toJson(),
      ),
    );
    await _pump(tester, store, VibeTabs(listId: id));
    expect(find.byKey(ValueKey('vibe-decide-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-decide-count-$id')), findsOneWidget);
    expect(find.textContaining('Mute by default?'), findsWidgets);
  });
}
