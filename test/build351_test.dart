import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/renders.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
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

VibeRender _ideas(String idea) => VibeRender(
  id: 'r-fix',
  title: 'Three fixes',
  image: '.calm/renders/r-fix.webp',
  options: const ['Swipe it', 'Edge tab', 'Ring'],
  idea: idea,
  branch: 'main',
  added: _now,
);

void main() {
  test('a Problem asks for ideas and stays in Discussion', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final k = (await run.addIdea(
      'Plus bubble is clunky',
      brief: const IdeaBrief(
        title: 'Plus bubble is clunky',
        kind: 'problem',
        details: 'Slow to find things',
        avoid: 'No bigger menus',
        now: 'Reporting bugs fast',
        ideas: 4,
      ),
    ))!;
    final s = run.ideaByKey(k)!;
    expect(IdeaBrief.fromJson(s.brief.toJson()).ideas, 4);
    final text = suggestionReport([s]);
    expect(text, contains('Kind: Problem: I need ideas'));
    expect(text, contains('render 4 different ways'));
    expect(text, contains('options A, B, C, D'));
    expect(text, contains("Don't want / already tried: No bigger menus"));
    expect(text, contains('"idea": "$k"'));
    await run.markSent([k]);
    expect(run.stageOf(run.ideaByKey(k)!), IdeaStage.discussion);
    expect(
      stageLabel(run, run.ideaByKey(k)!),
      'Discussion · waiting for ideas',
    );
  });

  test('mix / none answers; picking turns the Problem into a Change', () async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    final k = (await run.addIdea(
      'Plus bubble is clunky',
      brief: const IdeaBrief(title: 'Plus bubble is clunky', kind: 'problem'),
    ))!;
    final sync = VibeSync.of(store);
    await store.setPref('vibe.renders.$id', encodeRenders([_ideas(k)]));
    expect(
      stageLabel(
        run,
        run.ideaByKey(k)!,
        renders: rendersForIdea(store, run, run.ideaByKey(k)!),
      ),
      'Discussion · ideas to pick',
    );
    final r = sync.rendersOf(id).single;
    expect(
      r.answerText(mix: [1, 0]),
      contains('Mix: B · Edge tab + A · Swipe it'),
    );
    expect(r.answerText(none: true), contains('None of these'));

    // None of these: still a Problem.
    await sync.answerRender(id, 'r-fix', none: true);
    await logRenderDecision(store, id, 'r-fix');
    expect(run.ideaByKey(k)!.brief.kind, 'problem');
    expect(run.logOf(k).last.text, 'Asked Claude for new ideas');

    // Mixing B + A: a Change, Must have filled in.
    await sync.answerRender(id, 'r-fix', mix: [1, 0]);
    expect(sync.rendersOf(id).single.decision, 'Mixed B + A');
    await logRenderDecision(store, id, 'r-fix');
    final b = run.ideaByKey(k)!.brief;
    expect(b.kind, 'change');
    expect(b.must, 'B: Edge tab\nA: Swipe it');
    expect(run.logOf(k).last.text, contains('Now a 🔧 Change'));
  });

  testWidgets('Add: Problem fields and Ask Claude for ideas', (tester) async {
    final (store, id) = await _project();
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: NewIdeaSheet(projectId: id)),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Add to Ideas'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('idea-add-kind-problem')),
    );
    await tester.tap(find.byKey(const ValueKey('idea-add-kind-problem')));
    await tester.pumpAndSettle();
    expect(find.text("What's wrong"), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-add-when')), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-add-avoid')), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-add-count-3')), findsOneWidget);
    // A Problem is a render request already.
    expect(find.byKey(const ValueKey('idea-add-render')), findsNothing);
    expect(find.text('🧩 Ask Claude for ideas'), findsOneWidget);
  });

  testWidgets('the log: problem box, pick or mix right there', (tester) async {
    final (store, id) = await _project();
    final run = runFor(store, id);
    late String k;
    await tester.runAsync(() async {
      k = (await run.addIdea(
        'Plus bubble is clunky',
        brief: const IdeaBrief(
          title: 'Plus bubble is clunky',
          kind: 'problem',
          details: 'Slow to find things',
        ),
      ))!;
      await store.setPref('vibe.renders.$id', encodeRenders([_ideas(k)]));
    });
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: IdeaLogSheet(run: run, ideaKey: k),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('idea-problem-box')), findsOneWidget);
    expect(find.text('Discussion · ideas to pick'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('idea-quick-opt-1')));
    await tester.tap(find.byKey(const ValueKey('idea-quick-opt-1')));
    await tester.pump();
    expect(find.text('Pick B'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('idea-quick-opt-0')));
    await tester.pump();
    expect(find.text('Mix B + A'), findsOneWidget);
    expect(find.byKey(const ValueKey('idea-quick-none')), findsOneWidget);
  });
}
