import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/home/home_screen.dart' show stuckFirst;
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
import 'package:calm_tasks/ui/projects/question_box.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _now = DateTime(2026, 12, 24, 9);

Future<void> _ask(TaskStore store, int id, String q) => store.setPref(
  'vibe.snap.$id',
  jsonEncode(
    VibeSnapshot(
      repo: 'me/p$id',
      note: VibeNote(
        state: q.isEmpty ? 'idle' : 'question',
        question: q,
        session: 'https://claude.ai/code/session_x',
        updated: _now.subtract(const Duration(minutes: 12)),
      ),
    ).toJson(),
  ),
);

Future<(TaskStore, int)> _project(String q) async {
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
  await store.load();
  final p = await store.addList('Steam DRM Check', kind: ListKind.project);
  await VibeSync.of(store).link(p.id, 'me/p${p.id}');
  await _ask(store, p.id, q);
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
  await tester.pumpAndSettle();
}

void main() {
  test("Claude's question is its own blue status", () async {
    final (store, id) = await _project('Badge on unowned games too?');
    final st = VibeSync.of(store).stateOf(id)!;
    expect(st.kind, VibeKind.question);
    expect(ProjectExtras(store, id).status.auto?.kind, VibeKind.question);
  });

  testWidgets('the Today card shows the question with Answer it', (
    tester,
  ) async {
    final (store, id) = await _project('Badge on unowned games too?');
    await _pump(tester, store, HoldupBanner(listId: id, dense: true));
    expect(find.byKey(ValueKey('question-$id')), findsOneWidget);
    expect(find.text('Claude has a question'), findsOneWidget);
    expect(find.text('Badge on unowned games too?'), findsOneWidget);
    expect(find.text('12 min ago'), findsOneWidget);
    expect(find.byKey(ValueKey('question-answer-$id')), findsOneWidget);
    expect(find.byType(WavingHand), findsOneWidget);
  });

  testWidgets('the status dot turns blue with a hand', (tester) async {
    final (store, _) = await _project('Q?');
    var answered = 0;
    await _pump(
      tester,
      store,
      StatusDot(
        status: ProjectStatus.yellow,
        question: true,
        onTap: () => answered++,
      ),
    );
    expect(find.byType(WavingHand), findsOneWidget);
    await tester.tap(find.byType(StatusDot));
    expect(answered, 1);
  });

  test('one notification per new question; cleared once answered', () async {
    final (store, id) = await _project('First?');
    final sent = <String>[];
    Future<bool> note(String t, String b) async {
      sent.add('$t|$b');
      return true;
    }

    final sync = VibeSync.of(store);
    await sync.noticeQuestions(notify: note);
    await sync.noticeQuestions(notify: note);
    expect(sent, ['Steam DRM Check needs you|Claude asked: First?']);
    await _ask(store, id, 'Second?');
    await sync.noticeQuestions(notify: note);
    expect(sent.length, 2);
    await _ask(store, id, '');
    await sync.noticeQuestions(notify: note);
    expect(store.pref('vibe.asked.$id'), '');
    expect(sent.length, 2);
  });

  test('a project with a question goes to the top', () async {
    final (store, id) = await _project('Q?');
    final other = await store.addList('Other', kind: ListKind.project);
    await ProjectExtras(
      store,
      other.id,
    ).setHold(const ProjectHold(ProjectStatus.red, reason: 'Blocked'));
    final order = stuckFirst(store, [
      store.index.list(other.id)!,
      store.index.list(id)!,
    ]);
    expect(order.first.id, id);
  });

  test('Calm Tasks counts a build as tried only after Tested it', () async {
    final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
    await store.load();
    final p = await store.addList('Calm', kind: ListKind.project);
    final sync = VibeSync.of(store);
    await sync.link(p.id, ownRepo);
    expect(sync.testedOf(p.id), 0);
    await sync.markTested(p.id, 217);
    expect(sync.testedOf(p.id), 217);
  });
}
