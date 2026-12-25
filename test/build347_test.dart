import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/idea_flow.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart' show runFor;
import 'package:calm_tasks/ui/projects/vibe_tabs.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 25, 9);
var _tick = 0;

Future<(TaskStore, int)> _project() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => _now.add(Duration(microseconds: _tick += 1000)),
  );
  await store.load();
  final p = await store.addList('Trailersaver', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, 'me/trailersaver');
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
  test('priority: High, Medium, None; old priorities start at None', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final a = (await run.addIdea('Old urgent idea'))!;
    // Set the old way (before build 347): ignored now.
    await run.setMeta(a, const ItemMeta(priority: 1));
    final b = (await run.addIdea('Nice to have'))!;
    final c = (await run.addIdea('Medium one'))!;
    final d = (await run.addIdea('Urgent one'))!;
    final e = (await run.addIdea('Second urgent'))!;
    await run.setIdeaLevel(c, 3);
    await run.setIdeaLevel(d, 1);
    await run.setIdeaLevel(e, 1);
    String t(String k) => run.ideaByKey(k)!.text;
    expect(run.ideaPriority(run.ideaByKey(a)!), 5);
    // Red first, then yellow, then white; first come, first served.
    expect(run.ideaOrder(run.suggestions).map((s) => s.key), [d, e, c, a, b]);
    expect(t(d), 'Urgent one');

    // Planned: each goes in by priority, after its own color.
    await run.addToBatch([b]);
    await run.addToBatch([c]);
    await run.addToBatch([e]);
    await run.addToBatch([d]);
    expect(run.batch, [d, e, c, b]);
    // You can still drag; a priority change puts it back in its place.
    await run.setBatchOrder([b, e, d, c]);
    expect(run.batch, [b, e, d, c]);
    await run.setIdeaLevel(b, 3);
    expect(run.batch, [e, d, b, c]);
    expect(
      run.logOf(b).map((x) => x.text),
      containsAll(['Idea added', 'Priority: None → Medium']),
    );
    expect(run.logOf(b).any((x) => x.kind == 'planned'), isTrue);
  });

  test('stages: Idea → Discussion → Planned → Finished', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final k = (await run.addIdea('Bug report process'))!;
    Suggestion s() => run.ideaByKey(k)!;
    expect(run.stageOf(s()), IdeaStage.idea);
    await run.logIdea(k, 'note', 'Decided: batch bugs, one send per day');
    expect(run.stageOf(s()), IdeaStage.discussion);
    await run.planFor(k, 349);
    expect(run.stageOf(s()), IdeaStage.planned);
    expect(run.logOf(k).last.text, 'Planned for build 349');
    await store.setPref(
      'vibe.testrun.$id',
      jsonEncode({
        'rev': 3,
        'cases': [
          {
            'id': 'c-bugs',
            'build': 349,
            'area': 'Bugs',
            'title': 'Bug batches',
            'idea': k,
            'expect': 'ok',
          },
        ],
      }),
    );
    await run.refreshCases();
    expect(run.stageOf(s()), IdeaStage.finished);
    expect(run.finishedIn(s()), 349);
    // Old fields stay, new ones round-trip.
    const b = IdeaBrief(title: 'T', why: 'W', kind: 'change', render: 'R');
    expect(IdeaBrief.fromJson(b.toJson()).why, 'W');
    expect(IdeaBrief.fromJson(b.toJson()).kind, 'change');
    expect(IdeaBrief.fromJson(b.toJson()).render, 'R');
    expect(ItemMeta.fromJson(const ItemMeta().withLevel(1).toJson()).level, 1);
    expect(const ItemMeta().withLevel(5).isEmpty, isTrue);
  });

  test('speed: 80 ideas with logs, stages for the Ideas tab', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    for (var i = 0; i < 80; i++) {
      final k = (await run.addIdea('Idea $i'))!;
      await run.logIdea(k, 'note', 'Talked about $i');
      if (i.isEven) await run.setIdeaLevel(k, i % 4 == 0 ? 1 : 3);
    }
    final w = Stopwatch()..start();
    for (var pass = 0; pass < 5; pass++) {
      final ideas = ideasOf(run);
      for (final s in ideas) {
        run.stageOf(s);
        stageLabel(run, s);
      }
    }
    w.stop();
    // Five full Ideas-tab builds' worth of lookups.
    expect(w.elapsedMilliseconds, lessThan(1500));
  });

  testWidgets('Add an idea: title required, priority, section from the page', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    await _pump(
      tester,
      store,
      Builder(
        builder: (c) => TextButton(
          onPressed: () =>
              showNewIdea(c, projectId: id, screen: 'Shopping list'),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('idea-add-sheet')), findsOneWidget);
    FilledButton save() =>
        tester.widget(find.byKey(const ValueKey('idea-add-save')));
    expect(save().onPressed, isNull);
    // The page it came from picks the section.
    expect(find.text('Shopping'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('idea-add-title')),
      'Bug report process',
    );
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('idea-add-level-1')));
    await tester.tap(find.byKey(const ValueKey('idea-add-kind-change')));
    await tester.enterText(
      find.byKey(const ValueKey('idea-add-why')),
      'I put off reporting bugs',
    );
    await tester.enterText(
      find.byKey(const ValueKey('idea-add-tags')),
      '#collab render',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('idea-add-render')));
    await tester.tap(find.byKey(const ValueKey('idea-add-render')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('idea-add-render-what')),
      'Fewer steps',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('idea-add-save')));
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('idea-add-save'))),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final s = run.suggestions.single;
    expect(s.brief.title, 'Bug report process');
    expect(s.brief.kind, 'change');
    expect(s.brief.why, 'I put off reporting bugs');
    expect(s.brief.render, 'Fewer steps');
    expect(run.ideaPriority(s), 1);
    expect(run.meta(s.key).section, 'Shopping');
    expect(run.meta(s.key).tags, ['collab', 'render']);
    expect(run.logOf(s.key).first.text, contains('High priority'));
    expect(run.logOf(s.key).last.text, 'Render requested: Fewer steps');
  });

  testWidgets('Ideas tab: track, log, Plan it; Planned by priority', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    late String k;
    await tester.runAsync(() async {
      k = (await run.addIdea('Bug report process'))!;
      await run.addIdea('Testing process');
    });
    await setVibeTab(store, id, 1);
    await _pump(tester, store, VibeTabs(listId: id));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-tab-$id-ideas')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-ideas-add-$id')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-track-$k')), findsOneWidget);
    expect(find.text('Idea'), findsNWidgets(2));

    // Its page: steps, a note → Discussion.
    await tester.tap(find.text('Bug report process'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('idea-log-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-steps-idea')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('idea-log-note')),
      'Batch bugs, one send per day',
    );
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('idea-log-add'))),
    );
    await tester.pumpAndSettle();
    expect(run.stageOf(run.ideaByKey(k)!), IdeaStage.discussion);
    expect(find.text('Batch bugs, one send per day'), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-steps-discussion')), findsOneWidget);
    // High priority from the page.
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('idea-log-level-1'))),
    );
    await tester.pumpAndSettle();
    expect(run.levelOf(k), 1);
    await tester.ensureVisible(find.byKey(const ValueKey('idea-log-plan')));
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('idea-log-plan'))),
    );
    await tester.pumpAndSettle();
    // Build 349: Plan it opens its fields first.
    expect(find.byKey(const ValueKey('plan-it-sheet')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('plan-save')));
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('plan-save'))),
    );
    await tester.pumpAndSettle();
    expect(run.inBatch(k), isTrue);
    expect(find.byKey(const ValueKey('idea-steps-planned')), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-log-plan')), findsNothing);
  });
}
