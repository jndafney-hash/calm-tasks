import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/bugs/bug_button.dart';
import 'package:calm_tasks/ui/bugs/bug_report.dart';
import 'package:calm_tasks/ui/bugs/markup.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/voice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await s.load(seed: false);
  return s;
}

Future<String> _png() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(
    const Rect.fromLTWH(0, 0, 200, 400),
    Paint()..color = const Color(0xFF22265A),
  );
  final img = await rec.endRecording().toImage(200, 400);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  final f = File('${Directory.systemTemp.createTempSync('bug').path}/shot.png');
  await f.writeAsBytes(bytes!.buffer.asUint8List());
  return f.path;
}

void main() {
  test('spoken words join what was typed', () {
    expect(joinSpoken('', 'the chart is wrong'), 'The chart is wrong');
    expect(joinSpoken('Specs', 'are old'), 'Specs are old');
    expect(joinSpoken('It broke.', 'again today'), 'It broke. Again today');
    expect(joinSpoken('Keep', '  '), 'Keep');
  });

  test('pages are named for the bug report', () {
    expect(BugScreenObserver.words('GamingDevicePage'), 'Gaming device page');
    expect(BugScreenObserver.words('_TestRunScreen'), 'Test run screen');
    expect(BugScreenObserver.words('GameShelfPage<int>'), 'Game shelf page');
  });

  testWidgets('a shared screenshot opens the bug report page (build 320)', (
    t,
  ) async {
    final store = (await t.runAsync(_store))!;
    final shot = (await t.runAsync(_png))!;
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openBugReport(c, files: [shot], screen: 'Device page'),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pump();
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
    expect(find.byKey(const ValueKey('bug-page')), findsOneWidget);
    expect(find.textContaining('Device page'), findsOneWidget);
    // Circle something in yellow (build 349: red already has a meaning):
    // it asks what yellow means.
    // Build 378: the circle is under Shapes.
    await t.ensureVisible(find.byKey(const ValueKey('tool-shapes')));
    await t.tap(find.byKey(const ValueKey('tool-shapes')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('tool-circle')));
    await t.tap(find.byKey(const ValueKey('tool-circle')));
    await t.pump(const Duration(milliseconds: 300));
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
    await t.pump();
    await t.tap(find.byKey(const ValueKey('bug-meaning-done')));
    await t.pumpAndSettle();
    expect(find.text('Hard to read'), findsOneWidget);
    // Build 349: the pen key lists every pen with its meaning.
    expect(find.byKey(const ValueKey('pen-key')), findsOneWidget);
    expect(find.text('Remove / change this'), findsOneWidget);
    expect(find.text('Keep / love this'), findsOneWidget);
    expect(find.byKey(const ValueKey('pen-key-add')), findsOneWidget);
    // A note with a #shortcut, then save.
    // The board is taller now (pen key) and a drag on it draws, so jump
    // the page down instead.
    final page = t.state<ScrollableState>(find.byType(Scrollable).first);
    page.position.jumpTo(page.position.maxScrollExtent);
    await t.pump();
    await t.enterText(
      find.byKey(const ValueKey('bug-note')),
      'Specs show the old model. Mine is the Go 2 ',
    );
    await t.pump();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('bug-tag-render')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('bug-tag-render')));
    await t.pump();
    await t.scrollUntilVisible(
      find.byKey(const ValueKey('bug-build')),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.byKey(const ValueKey('bug-build')));
    for (
      var i = 0;
      i < 40 && find.byKey(const ValueKey('bug-page')).evaluate().isNotEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    final run = TestRun.of(store);
    final bugs = [
      for (final s in run.suggestions)
        if (run.isBugIdea(s)) s,
    ];
    expect(bugs, hasLength(1));
    expect(bugs.single.text, contains('Mine is the Go 2 #render'));
    expect(bugs.single.brief.files.single, isNot(shot));
    expect(bugs.single.brief.areas, ['Calm Tasks › Device page']);
    expect(bugs.single.brief.kind, 'bug');
    expect(run.inBatch(bugs.single.key), isTrue);
    expect(bugs.single.brief.now, contains('1 yellow = Hard to read'));
    expect(
      bugs.single.brief.now,
      contains('#render = make a mockup for me to review in the app first'),
    );
    expect(find.textContaining('Added to the next build'), findsOneWidget);
  });

  testWidgets('mark up draws on the picture and saves a new one', (t) async {
    final store = (await t.runAsync(_store))!;
    final shot = (await t.runAsync(_png))!;
    String? out;
    final note = TextEditingController();
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () async => out = await markUp(c, shot, note: note),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pump();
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
    expect(find.byKey(const ValueKey('markup-canvas')), findsOneWidget);
    expect(find.byKey(const ValueKey('markup-note')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('tool-circle')));
    await t.pump(const Duration(milliseconds: 300));
    final c = t.getCenter(find.byKey(const ValueKey('markup-canvas')));
    await t.dragFrom(c - const Offset(30, 30), const Offset(60, 60));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('markup-done')));
    for (var i = 0; i < 40 && out == null; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(out, isNotNull);
    expect(out, isNot(shot));
    expect(File(out!).existsSync(), isTrue);
  });

  testWidgets('the mic hides when voice typing is off', (t) async {
    final store = (await t.runAsync(_store))!;
    final c = TextEditingController();
    Widget page() => StoreScope(
      store: store,
      child: MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextField(
              controller: c,
              decoration: InputDecoration(suffixIcon: micSuffix(ctx, c)),
            ),
          ),
        ),
      ),
    );
    await t.pumpWidget(page());
    expect(find.byKey(const ValueKey('mic')), findsOneWidget);
    await t.runAsync(() => store.setPref('voice.on', 'off'));
    await t.pump();
    expect(find.byKey(const ValueKey('mic')), findsNothing);
  });
}
