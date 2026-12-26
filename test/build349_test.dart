import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/renders.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/bugs/markup_board.dart';
import 'package:calm_tasks/ui/projects/idea_flow.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart' show runFor;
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
  final sync = VibeSync(store, get: (u) async => (404, <int>[]));
  VibeSync.use(store, sync);
  await sync.link(p.id, 'me/trailersaver');
  return (store, p.id);
}

Future<void> _pump(WidgetTester tester, TaskStore store, Widget home) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pump();
}

void main() {
  test('pen key: default meanings, renamed and added pens kept', () async {
    final (store, _) = await _project();
    final m = markMeanings(store);
    expect(m[0xFFFF4D5E], 'Remove / change this');
    expect(m[0xFF39E58C], 'Keep / love this');
    expect(m[0xFFFF9A3C], 'Move it here');
    expect(m[0xFF7FE3FF], 'Question / not sure');
    // Build 378: purple means Redesign from the start.
    expect(m[0xFFB98CFF], 'Redesign');
    expect(allMarkColors(store).length, 7);
    await setAddedMarkColors(store, [extraMarkColors.first]);
    expect(allMarkColors(store).length, 7);
    expect(colorName(extraMarkColors.first), 'purple');
    // Taken away, it stays away.
    await removeMarkPen(store, extraMarkColors.first);
    expect(allMarkColors(store).length, 6);
    expect(markMeanings(store)[0xFFB98CFF], isNull);
  });

  test('Plan it fields are saved and go to Claude', () {
    const b = IdeaBrief(
      title: 'Plus button',
      why: 'Faster',
      render: 'Three ways',
      doneWhen: 'Two taps from anywhere',
      must: 'Bug\nIdea',
      nice: 'Haptics',
      keep: 'The bloom',
    );
    final back = IdeaBrief.fromJson(b.toJson());
    expect(
      (back.doneWhen, back.must, back.nice, back.keep),
      ('Two taps from anywhere', 'Bug\nIdea', 'Haptics', 'The bloom'),
    );
    final r = suggestionReport([
      Suggestion(key: 'idea:1', text: 'Plus button', from: 'Test', brief: b),
    ]);
    expect(r, contains('Done when: Two taps from anywhere'));
    expect(r, contains('Must have: Bug\n   Idea'));
    expect(r, contains('Keep as is: The bloom'));
    expect(r, contains('Why it matters: Faster'));
    expect(r, contains('"idea": "idea:1"'));
  });

  test('renders find their idea; good / bad; the decision is logged', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final k = (await run.addIdea('Plus bubble feels clunky'))!;
    final other = (await run.addIdea('Battery page'))!;
    final sync = VibeSync.of(store);
    await store.setPref(
      'vibe.renders.$id',
      encodeRenders([
        const VibeRender(
          id: 'r1',
          title: 'Ideas for: plus bubble feels clunky',
          image: '.calm/renders/r1.webp',
          options: ['Swipe', 'Edge tab'],
          branch: 'main',
        ),
        VibeRender(
          id: 'r2',
          title: 'Something else',
          image: '.calm/renders/r2.webp',
          idea: other,
          branch: 'main',
        ),
      ]),
    );
    final s = run.ideaByKey(k)!;
    expect([for (final r in rendersForIdea(store, run, s)) r.id], ['r1']);
    expect(
      [for (final r in rendersForIdea(store, run, run.ideaByKey(other)!)) r.id],
      ['r2'],
    );
    await sync.answerRender(id, 'r1', pick: 1, good: 'The tab', bad: 'Tall');
    final r = sync.rendersOf(id).first;
    expect(r.decision, 'Picked B · Edge tab · 👍 The tab · 👎 Tall');
    expect(r.answerText(), contains('👍 Good: The tab\n👎 Change: Tall'));
    await logRenderDecision(store, id, 'r1');
    expect(run.logOf(k).last.kind, 'decision');
    expect(run.logOf(k).last.text, contains('Picked B · Edge tab'));
  });

  test('speed: 60 renders × 200 ideas for one idea\'s log', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    for (var i = 0; i < 200; i++) {
      await run.addIdea('Idea number $i about something');
    }
    await store.setPref(
      'vibe.renders.$id',
      encodeRenders([
        for (var i = 0; i < 60; i++)
          VibeRender(
            id: 'r$i',
            title: 'Render $i for idea number ${i * 3} about something',
            image: '.calm/renders/r$i.webp',
            branch: 'main',
          ),
      ]),
    );
    final s = run.suggestions[30];
    final w = Stopwatch()..start();
    for (var pass = 0; pass < 10; pass++) {
      rendersForIdea(store, run, s);
    }
    w.stop();
    expect(w.elapsedMilliseconds, lessThan(2000));
  });

  testWidgets('Plan it: fields, split into parts, next build', (tester) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    late String k;
    await tester.runAsync(() async {
      k = (await run.addIdea('Bug report process'))!;
      await run.setIdeaLevel(k, 3);
    });
    await _pump(
      tester,
      store,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showPlanIt(c, run, k),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('plan-it-sheet')), findsOneWidget);
    expect(find.textContaining('🟡 Medium goes in after'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('plan-done')),
      'One send a day',
    );
    await tester.enterText(find.byKey(const ValueKey('plan-must')), 'Batch');
    await tester.enterText(find.byKey(const ValueKey('plan-keep')), 'Markup');
    await tester.tap(find.byKey(const ValueKey('plan-split')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('plan-parts')),
      'Batch screen\nDaily send',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('plan-save')));
    await tester.runAsync(
      () => tester.tap(find.byKey(const ValueKey('plan-save'))),
    );
    for (var i = 0; i < 20 && run.batch.length < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final b = run.ideaByKey(k)!.brief;
    expect((b.doneWhen, b.must, b.keep), ('One send a day', 'Batch', 'Markup'));
    expect(run.batch.length, 3);
    expect(run.inBatch(k), isTrue);
    final parts = [
      for (final s in run.suggestions)
        if (s.key != k) s,
    ];
    expect({for (final p in parts) p.text}, {'Batch screen', 'Daily send'});
    // Parts keep the idea's priority.
    expect({for (final p in parts) run.levelOf(p.key)}, {3});
    expect(
      [for (final e in run.logOf(k)) e.text],
      containsAll([
        'Done when: One send a day',
        'Split into 2 parts: Batch screen, Daily send',
      ]),
    );
  });

  testWidgets('the log shows the idea\'s render and the decision', (
    tester,
  ) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    late String k;
    await tester.runAsync(() async {
      k = (await run.addIdea('Plus bubble feels clunky'))!;
      await store.setPref(
        'vibe.renders.$id',
        encodeRenders([
          VibeRender(
            id: 'r1',
            title: 'Three fixes',
            image: '.calm/renders/r1.webp',
            idea: k,
            branch: 'main',
            added: _now,
          ),
        ]),
      );
    });
    await _pump(
      tester,
      store,
      Scaffold(
        body: IdeaLogSheet(run: run, ideaKey: k),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('idea-log-render-r1')), findsOneWidget);
    expect(find.textContaining('✋ waiting for you'), findsOneWidget);
  });
}
