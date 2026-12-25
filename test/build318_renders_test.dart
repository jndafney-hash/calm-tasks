import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/question_box.dart';
import 'package:calm_tasks/ui/projects/render_review.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0];

void main() {
  test('Renders: safe paths only, letters, answer text', () {
    expect(
      VibeRender.parse({'id': 'r1', 'image': '.calm/renders/../x.png'}),
      isNull,
    );
    expect(VibeRender.parse({'id': 'r1', 'image': 'secrets.png'}), isNull);
    expect(
      VibeRender.parse({'id': '../x', 'image': '.calm/renders/a.png'}),
      isNull,
    );
    final r = VibeRender.parse({
      'id': 'r-sheet',
      'title': 'Release day sheet',
      'image': '.calm/renders/r-sheet.webp',
      'options': ['Page indigo', 'Neon edge', 'Game glow'],
    }, branch: 'claude/x')!;
    expect(
      r.imageUri('me/app').toString(),
      'https://raw.githubusercontent.com/me/app/claude/x/.calm/renders/r-sheet.webp',
    );
    expect(
      r.answerText(pick: 2, notes: 'Stronger blur'),
      '🖼️ Render answer: Release day sheet (r-sheet)\n'
      'Pick: C · Game glow\nNotes: Stronger blur',
    );
    expect(r.answerText(), contains('Looks good.'));
    expect(renderCountText(1), '1 render to review');
    expect(renderCountText(3), '3 renders to review');
  });

  test('Renders merge: new first, answers kept, gone ones close', () {
    const a = VibeRender(id: 'a', title: 'A', image: '.calm/renders/a.png');
    const b = VibeRender(id: 'b', title: 'B', image: '.calm/renders/b.png');
    var (all, added) = mergeRenders(const [], [a]);
    expect(added.map((r) => r.id), ['a']);
    all = [all.first.copyWith(pick: 1, answered: DateTime.utc(2026))];
    (all, added) = mergeRenders(all, [a, b]);
    expect(added.map((r) => r.id), ['b']);
    expect(all.map((r) => r.id), ['b', 'a']);
    expect(all.last.pick, 1);
    (all, _) = mergeRenders(all, [a]);
    expect(all.first.closed, isTrue);
    expect(all.first.waiting, isFalse);
    (all, _) = mergeRenders(all, [a, b]);
    expect(all.first.closed, isFalse);
  });

  test(
    'A render in the status note turns the hand blue; answer clears it',
    () async {
      final store = TaskStore(
        MemoryTaskRepository(),
        clock: () => DateTime.utc(2026, 12, 25, 6),
      );
      await store.load();
      final p = await store.addList('App', kind: ListKind.project);
      var note = <String, Object?>{
        'state': 'idle',
        'updated': '2026-12-25T05:59:00Z',
      };
      final asked = <String>[];
      final sync = VibeSync(
        store,
        get: (u) async {
          asked.add(u.toString());
          if (u.path.endsWith('/actions/runs')) {
            return (200, utf8.encode('{"workflow_runs": []}'));
          }
          if (u.path.endsWith('/contents/.calm/status.json')) {
            return (
              200,
              utf8.encode(
                jsonEncode({
                  'content': base64.encode(utf8.encode(jsonEncode(note))),
                }),
              ),
            );
          }
          if (u.host == 'raw.githubusercontent.com' &&
              u.path.endsWith('/.calm/renders/r-sheet.png')) {
            return (200, _png);
          }
          return (404, <int>[]);
        },
      );
      final saved = <String>[];
      sync.saveRender = (id, ext, bytes) async {
        saved.add('$id.$ext');
        return '/tmp/none/$id.$ext';
      };
      VibeSync.use(store, sync);
      await sync.link(p.id, 'me/app');
      await store.setPref('vibe.branches.${p.id}', 'main');
      await store.setPref(
        'vibe.snap.${p.id}',
        jsonEncode(const VibeSnapshot(repo: 'me/app').toJson()),
      );
      await sync.liveCheck(p.id);
      expect(sync.rendersOf(p.id), isEmpty);

      note = {
        'state': 'idle',
        'updated': '2026-12-25T06:00:00Z',
        'renders': [
          {
            'id': 'r-sheet',
            'title': 'Release day sheet',
            'image': '.calm/renders/r-sheet.png',
            'options': ['A one', 'B one'],
          },
        ],
      };
      await sync.liveCheck(p.id);
      await Future<void>.delayed(Duration.zero);
      expect(sync.stateOf(p.id)!.kind, VibeKind.render);
      expect(sync.stateOf(p.id)!.needsYou, isTrue);
      expect(sync.isBusy(p.id), isTrue);
      expect(saved, ['r-sheet.png']);
      expect(
        asked.any((u) => u.contains('/me/app/main/.calm/renders/r-sheet.png')),
        isTrue,
      );

      // A question still comes first (orange).
      note = {...note, 'state': 'question', 'question': 'A or B?'};
      await sync.liveCheck(p.id);
      expect(sync.stateOf(p.id)!.kind, VibeKind.question);

      note = {...note, 'state': 'idle'};
      await sync.liveCheck(p.id);
      await sync.answerRender(p.id, 'r-sheet', pick: 1, notes: 'nice');
      expect(sync.stateOf(p.id)!.kind, isNot(VibeKind.render));
      expect(sync.rendersOf(p.id).single.pick, 1);
      expect(askColor, isNot(renderColor));
    },
  );

  testWidgets('Review page: pick, notes, send saves the answer', (t) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime.utc(2026, 12, 25, 6),
    );
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    final sync = VibeSync(store, get: (u) async => (404, <int>[]));
    VibeSync.use(store, sync);
    await sync.link(p.id, 'me/app');
    await store.setPref(
      'vibe.renders.${p.id}',
      encodeRenders([
        const VibeRender(
          id: 'r1',
          title: 'Sheet',
          image: '.calm/renders/r1.png',
          options: ['Indigo', 'Neon', 'Glow', 'Light'],
          branch: 'main',
        ),
      ]),
    );
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: RenderReviewPage(listId: p.id, renderId: 'r1'),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Glow'), findsOneWidget);
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('render-option-2')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byKey(const ValueKey('render-option-2')));
    await t.pump(const Duration(milliseconds: 400));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('render-notes')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byKey(const ValueKey('render-notes')), 'More blur');
    await t.pump();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('render-send')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('render-send')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final r = sync.rendersOf(p.id).single;
    expect(r.pick, 2);
    expect(r.notes, 'More blur');
    expect(r.waiting, isFalse);
  });

  test('A question you answered stops showing; a new one shows', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime.utc(2026, 12, 25, 6),
    );
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    final sync = VibeSync(store, get: (u) async => (404, <int>[]));
    VibeSync.use(store, sync);
    await sync.link(p.id, 'me/app');
    Future<void> ask(String q) => store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode(
        VibeSnapshot(
          repo: 'me/app',
          note: VibeNote(state: 'question', question: q),
        ).toJson(),
      ),
    );
    await ask('A or B?');
    expect(sync.stateOf(p.id)!.kind, VibeKind.question);
    await sync.markAnswered(p.id);
    expect(sync.stateOf(p.id)!.kind, VibeKind.working);
    await ask('C or D?');
    expect(sync.stateOf(p.id)!.kind, VibeKind.question);
  });
}
