import 'dart:convert';

import 'package:calm_tasks/core/bug_shortcuts.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/coming_up.dart';
import 'package:calm_tasks/ui/projects/plan_editor.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<(TaskStore, int)> _app() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await store.load(seed: false);
  final app = await store.addList('Alpha App', kind: ListKind.project);
  await VibeSync.of(store).link(app.id, 'someone/alpha');
  await store.setPref(
    'vibe.snap.${app.id}',
    jsonEncode(
      VibeSnapshot(
        repo: 'someone/alpha',
        note: VibeNote(
          coming: [
            const ComingBuild(build: 40, items: ['A', 'B']),
            const ComingBuild(build: 41, items: ['F']),
          ],
        ),
      ).toJson(),
    ),
  );
  return (store, app.id);
}

void main() {
  testWidgets('Builds card: Edit plan opens the plan editor', (t) async {
    final (store, id) = await _app();
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: [BuildsBox(listId: id)]),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.byKey(ValueKey('edit-plan-$id')), findsOneWidget);
    await t.tap(find.byKey(ValueKey('edit-plan-$id')));
    await t.pumpAndSettle();
    expect(find.byType(PlanEditor), findsOneWidget);
    expect(find.text('2/5'), findsOneWidget);
  });

  testWidgets('Holding a planned build opens the editor at that build', (
    t,
  ) async {
    final (store, id) = await _app();
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: [BuildsBox(listId: id)]),
          ),
        ),
      ),
    );
    await t.pump();
    await t.tap(find.byKey(ValueKey('coming-toggle-$id')));
    await t.pumpAndSettle();
    await t.longPress(find.byKey(const ValueKey('coming-build-41')));
    await t.pumpAndSettle();
    final ed = t.widget<PlanEditor>(find.byType(PlanEditor));
    expect(ed.focusBuild, 41);
  });

  test('bug report text spells out colors and shortcuts', () {
    final all = [
      ...defaultShortcuts,
      const BugShortcut('asap', 'do this first'),
    ];
    final t = bugReportText(
      note: 'Title is cramped #font #asap #nope #font',
      marks: [
        (number: 1, name: 'red', meaning: 'I hate this font', count: 2),
        (number: 2, name: 'green', meaning: '', count: 1),
      ],
      shortcuts: all,
    );
    expect(
      t,
      'Title is cramped #font #asap #nope #font\n'
      'Marks on the picture: 1 red = I hate this font (2 marks) · 2 green\n'
      "#font = I don't like the font choice\n"
      '#asap = do this first',
    );
    expect(cleanTag(' #My Tag! '), 'mytag');
    final back = decodeShortcuts(encodeShortcuts(all));
    expect(back.map((s) => s.tag), [
      'render',
      'font',
      'color',
      'broken',
      'disappointed',
      'collab',
      'brainstorm',
      'asap',
    ]);
    expect(decodeShortcuts(null).length, 7);
    expect(decodeMeanings(encodeMeanings({0xFFFF4D5E: 'Hard to read'})), {
      0xFFFF4D5E: 'Hard to read',
    });
  });
}
