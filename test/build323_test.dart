import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/ui/projects/render_review.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<String> _png() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(
    const Rect.fromLTWH(0, 0, 300, 400),
    Paint()..color = const Color(0xFF22265A),
  );
  final img = await rec.endRecording().toImage(300, 400);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('${Directory.systemTemp.createTempSync('r').path}/r1.png');
  await f.writeAsBytes(bytes!.buffer.asUint8List());
  return f.path;
}

void main() {
  test('render answers list marks and #tag meanings', () {
    const r = VibeRender(
      id: 'r1',
      title: 'Sheet',
      image: '.calm/renders/r1.png',
      options: ['A one', 'B two'],
    );
    final t = r.answerText(
      pick: 1,
      notes: 'Dates #font',
      extra: ['Marks on the picture: 1 red = Hard to read'],
    );
    expect(t, contains('Pick: B · B two'));
    expect(t, contains('Notes: Dates #font'));
    expect(t, endsWith('\n\nMarks on the picture: 1 red = Hard to read'));
    expect(r.answerText(), contains('Looks good.'));
  });

  testWidgets('Render page: # tags and color markup go into the answer', (
    t,
  ) async {
    final store = (await t.runAsync(() async {
      final s = TaskStore(
        MemoryTaskRepository(),
        clock: () => DateTime.utc(2026, 12, 25, 6),
      );
      await s.load();
      return s;
    }))!;
    final shot = (await t.runAsync(_png))!;
    final p = (await t.runAsync(
      () => store.addList('App', kind: ListKind.project),
    ))!;
    final sync = VibeSync(store, get: (u) async => (404, <int>[]));
    VibeSync.use(store, sync);
    await t.runAsync(() async {
      await sync.link(p.id, 'me/app');
      await store.setPref(
        'vibe.renders.${p.id}',
        encodeRenders([
          VibeRender(
            id: 'r1',
            title: 'Sheet',
            image: '.calm/renders/r1.png',
            options: const ['Month', 'Week'],
            branch: 'main',
            file: shot,
          ),
        ]),
      );
    });
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'Clipboard.setData') {
          copied = (c.arguments as Map)['text'] as String?;
        }
        return null;
      },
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
    // Terminal look by default.
    expect(find.text('~/sheet'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('render-markup')));
    for (
      var i = 0;
      i < 30 && find.byKey(const ValueKey('markup-canvas')).evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    // Build 378: the circle is under Shapes.
    await t.ensureVisible(find.byKey(const ValueKey('tool-shapes')));
    await t.tap(find.byKey(const ValueKey('tool-shapes')));
    await t.pump(const Duration(milliseconds: 400));
    await t.ensureVisible(find.byKey(const ValueKey('tool-circle')));
    await t.tap(find.byKey(const ValueKey('tool-circle')));
    await t.pump(const Duration(milliseconds: 300));
    // Build 349: red already means "Remove / change this"; yellow has
    // no meaning yet, so it asks.
    await t.ensureVisible(find.byKey(ValueKey('color-${0xFFFFD166}')));
    await t.tap(find.byKey(ValueKey('color-${0xFFFFD166}')));
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.byKey(const ValueKey('markup-canvas')));
    await t.pump(const Duration(milliseconds: 100));
    final c = t.getCenter(find.byKey(const ValueKey('markup-canvas')));
    await t.dragFrom(c - const Offset(30, 30), const Offset(60, 60));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bug-meaning-sheet')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bug-meaning-Hard to read')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('bug-meaning-done')));
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Hard to read'), findsOneWidget);
    // Done drawing, then a note with a tag.
    await t.tap(find.byKey(const ValueKey('render-markup')));
    await t.pump(const Duration(milliseconds: 300));
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('render-notes')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(find.byKey(const ValueKey('render-notes')), 'Dates');
    await t.pump();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('bug-tag-font')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('bug-tag-font')));
    await t.pump();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('render-send')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('render-send')));
    for (var i = 0; i < 20 && copied == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(seconds: 1));
    expect(copied, contains('Notes: Dates #font'));
    expect(copied, contains('1 yellow = Hard to read'));
    expect(copied, contains("#font = I don't like the font choice"));
    expect(sync.rendersOf(p.id).single.notes, 'Dates #font');
  });
}
