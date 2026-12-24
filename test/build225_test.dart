import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/coming_up.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _note = '''
{"state": "working", "coming": [
 {"build": 227, "stage": "planned", "eta": "~1 h",
  "items": ["Hobby page themes", "Theme ideas in the hobby menu"]},
 {"build": 225, "stage": "testing", "eta": "~20 min",
  "items": ["Coming up list", "Search coming features"]},
 {"build": 221, "items": ["Already out"]}
]}''';

VibeSnapshot _snap({List<RunInfo> runs = const []}) => VibeSnapshot(
  repo: 'me/app',
  note: VibeNote.parse(_note),
  release: 223,
  runs: runs,
);

void main() {
  test('the plan parses, soonest first; shipped builds drop off', () {
    final n = VibeNote.parse(_note)!;
    expect(n.coming.map((c) => c.build), [221, 225, 227]);
    expect(n.coming[1].items.first, 'Coming up list');
    final c = comingBuilds(_snap());
    expect(c.map((b) => b.build), [225, 227]);
    expect(c.first.stage, 'testing');
    expect(VibeNote.parse(jsonEncode(n.toJson()))!.coming.length, 3);
  });

  test('live runs move the stage along', () {
    final c = comingBuilds(
      _snap(
        runs: const [
          RunInfo(number: 225, branch: 'main', status: 'in_progress'),
          RunInfo(number: 226, branch: 'claude/x', status: 'in_progress'),
        ],
      ),
    );
    expect(c[0].stage, 'building');
    expect(c[1].stage, 'testing');
    final done = comingBuilds(
      _snap(
        runs: const [
          RunInfo(
            number: 225,
            branch: 'main',
            status: 'completed',
            conclusion: 'success',
          ),
        ],
      ),
    );
    expect(done.map((b) => b.build), [227]);
  });

  testWidgets('Builds box: folded, opens, searches and highlights', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    await VibeSync.of(store).link(p.id, 'me/app');
    await store.setPref('vibe.snap.${p.id}', jsonEncode(_snap().toJson()));
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: BuildsBox(listId: p.id)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Folded: the next one only (nothing is moving), "+1 planned".
    expect(find.text('Builds'), findsOneWidget);
    expect(find.text('2 planned'), findsOneWidget);
    expect(find.byKey(const ValueKey('coming-build-225')), findsOneWidget);
    expect(find.byKey(const ValueKey('coming-build-227')), findsNothing);
    expect(find.text('Checking'), findsOneWidget);
    expect(find.byKey(ValueKey('coming-more-${p.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('coming-toggle-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coming-build-227')), findsOneWidget);
    await tester.enterText(
      find.byKey(ValueKey('coming-search-${p.id}')),
      'theme',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coming-build-225')), findsNothing);
    expect(find.text('1 match'), findsOneWidget);
    expect(find.textContaining('Hobby page', findRichText: true), findsOne);
  });

  testWidgets('a live build and the plan share one row with a bar', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime.utc(2026, 12, 24, 5, 8),
    );
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    await VibeSync.of(store).link(p.id, 'me/app');
    final snap = _snap(
      runs: [
        RunInfo(
          number: 225,
          branch: 'main',
          status: 'in_progress',
          started: DateTime.utc(2026, 12, 24, 5),
        ),
      ],
    );
    await store.setPref('vibe.snap.${p.id}', jsonEncode(snap.toJson()));
    final rows = buildRows(snap, current: 223, now: store.now);
    expect(rows.map((r) => r.build), [225, 227]);
    expect(rows.first.stage, 'building');
    expect(rows.first.items.first, 'Coming up list');
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: BuildsBox(listId: p.id)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('2 on the way'), findsOneWidget);
    expect(find.text('Building'), findsOneWidget);
    expect(find.byKey(const ValueKey('coming-bar-225')), findsOneWidget);
    expect(find.textContaining('so far'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
