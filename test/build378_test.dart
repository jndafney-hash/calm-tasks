import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/bug_marks.dart';
import 'package:calm_tasks/core/bug_shortcuts.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/bug_drafts.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/bugs/bug_page.dart';
import 'package:calm_tasks/ui/bugs/markup.dart';
import 'package:calm_tasks/ui/bugs/markup_board.dart';
import 'package:calm_tasks/ui/bugs/section_picker.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  // Ticks, so two ideas never get the same id.
  var n = 0;
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 22).add(Duration(milliseconds: n++)),
  );
  await s.load(seed: false);
  return s;
}

Future<ui.Image> _image() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(
    const Rect.fromLTWH(0, 0, 400, 400),
    Paint()..color = const Color(0xFF22265A),
  );
  return rec.endRecording().toImage(400, 400);
}

Future<String> _png() async {
  final bytes = await (await _image()).toByteData(
    format: ui.ImageByteFormat.png,
  );
  final f = File('${Directory.systemTemp.createTempSync('bug').path}/s.png');
  await f.writeAsBytes(bytes!.buffer.asUint8List());
  return f.path;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _open(WidgetTester t, TaskStore s, Widget page) async {
  await t.pumpWidget(
    StoreScope(
      store: s,
      child: MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(c)
                      .push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('go'));
  await t.pump();
  for (var i = 0; i < 30 && _key('markup-canvas').evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, String k) async {
  await t.ensureVisible(_key(k));
  await t.pumpAndSettle();
  await t.tap(_key(k));
  await t.pumpAndSettle();
}

void main() {
  test('touch points read out in the report', () {
    final text = bugReportText(
      note: 'Stuck',
      marks: const [],
      shortcuts: const [],
      touches: const [
        TouchPoint(want: 'a fresh status', got: 'nothing'),
        TouchPoint(gesture: 'Animate', want: 'bounce in'),
      ],
      device: 'Calm Tasks build 378 · Phone',
    );
    expect(
      text,
      'Stuck\n'
      'Touch points on the picture:\n'
      '1. Single tap\n'
      '   Expected: a fresh status\n'
      '   Happened: nothing\n'
      '2. Animate this\n'
      '   Expected: bounce in\n'
      'On: Calm Tasks build 378 · Phone',
    );
  });

  test('four priorities: Urgent goes first, saved Highs stay High', () async {
    expect(
      [for (final l in ideaLevels) ideaLevelName(l)],
      ['Urgent', 'High', 'Medium', 'Low'],
    );
    expect(ItemMeta.fromJson(const {'l': 1}).level, 1);
    final u = const ItemMeta().withLevel(urgentLevel);
    expect(ItemMeta.fromJson(u.toJson()).level, urgentLevel);
    final run = TestRun.of(await _store());
    final high = (await run.addIdea('high'))!;
    await run.setIdeaLevel(high, 1);
    final urgent = (await run.addIdea('urgent'))!;
    await run.setIdeaLevel(urgent, urgentLevel);
    await run.addToBatch([high, urgent]);
    expect(run.batch, [urgent, high]);
  });

  test('sections nest, can be found, and start where you were', () async {
    final s = await _store();
    final hobby = await s.addList('Crafts', kind: ListKind.folder);
    final clay = await s.addList(
      'Clay',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    expect(
      joinSection(sectionHere(s, 'Clay library page', clay.id)),
      'Projects › Crafts › Clay › Clay Stash',
    );
    expect(sectionHere(s, 'Project screen', clay.id).last, 'Clay');
    expect(sectionHere(s, 'Calendar screen', null), ['Calendar']);
    final found = findSections(calmSections(s), 'clay stash');
    expect(found.map(joinSection), contains(endsWith('Clay › Clay Stash')));
    expect(splitSection('A › B'), ['A', 'B']);
  });

  test('eraser, undo and redo', () async {
    final c = MarkupController()..image = await _image();
    c.checkpoint();
    c.marks.add(
      Mark(MarkTool.rect, markColors.first, 4, const [
        Offset(100, 100),
        Offset(300, 300),
      ]),
    );
    // The edge counts, the empty middle doesn't.
    expect(c.markAt(const Offset(200, 100)), 0);
    expect(c.markAt(const Offset(200, 200)), -1);
    c.undo();
    expect(c.marks, isEmpty);
    expect((c.canUndo, c.canRedo), (false, true));
    c.redo();
    expect(c.marks, hasLength(1));
    final back = Mark.fromJson(c.marks.single.toJson())!;
    expect(back.tool, MarkTool.rect);
    expect(back.points.last, const Offset(300, 300));
    c.dispose();
  });

  testWidgets('touch point, then Save for later and carry on', (t) async {
    final s = (await t.runAsync(_store))!;
    final shot = (await t.runAsync(_png))!;
    await _open(t, s, BugReportPage(files: [shot], screen: 'Calendar screen'));
    await _tap(t, 'tool-touch');
    await t.ensureVisible(_key('markup-canvas'));
    await t.pumpAndSettle();
    await t.tapAt(t.getCenter(_key('markup-canvas')));
    await t.pumpAndSettle();
    expect(_key('touch-sheet'), findsOneWidget);
    await t.tap(_key('touch-Hold'));
    await t.pumpAndSettle();
    await t.ensureVisible(_key('touch-want'));
    await t.enterText(_key('touch-want'), 'the menu opens');
    await _tap(t, 'touch-save');
    expect(_key('bug-touch-1'), findsOneWidget);
    expect(find.text('Hold'), findsOneWidget);
    await _tap(t, 'bug-kind-change');
    await _tap(t, 'bug-level-$urgentLevel');
    await _tap(t, 'bug-save');
    expect(_key('bug-page'), findsNothing);
    final d = BugDrafts(s).all.single;
    expect((d.change, d.level, d.section), (true, urgentLevel, 'Calendar'));
    expect(d.marks, hasLength(1));

    // Opening it again brings everything back.
    await t.pumpWidget(const SizedBox());
    await _open(t, s, BugReportPage(draft: d));
    await t.ensureVisible(_key('bug-section'));
    await t.pumpAndSettle();
    expect(find.text('Hold'), findsOneWidget);
    expect(find.textContaining('the menu opens'), findsOneWidget);
  });

  testWidgets('leaving keeps a draft; full screen shares the marks', (t) async {
    final s = (await t.runAsync(_store))!;
    final shot = (await t.runAsync(_png))!;
    await _open(t, s, BugReportPage(files: [shot]));
    await _tap(t, 'markup-full');
    expect(_key('markup-full-page'), findsOneWidget);
    await t.tap(_key('zoom-in').last);
    await t.pumpAndSettle();
    expect(find.text('140%'), findsOneWidget);
    await t.dragFrom(
      t.getCenter(_key('markup-view').last) - const Offset(20, 20),
      const Offset(40, 40),
    );
    await t.pumpAndSettle();
    await t.tap(_key('markup-full-done'));
    await t.pumpAndSettle();
    expect(_key('markup-full-page'), findsNothing);
    // Back out without sending.
    await t.pageBack();
    await t.pumpAndSettle();
    expect(BugDrafts(s).all.single.marks, hasLength(1));
  });
}
