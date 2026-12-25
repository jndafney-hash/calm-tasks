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

/// Says [words] when the mic is tapped.
class _FakeVoice implements VoiceEngine {
  _FakeVoice(this.words);
  final String words;
  @override
  Future<bool> start({
    required void Function(String words, bool done) onWords,
    required void Function() onEnd,
    void Function(double level)? onLevel,
    bool onDevice = true,
  }) async {
    final half = words.split(' ').take(2).join(' ');
    onWords(half, false);
    onWords(words, true);
    return true;
  }

  @override
  Future<void> stop() async {}
}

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

  testWidgets('a shared screenshot becomes a bug report in Test Run', (
    t,
  ) async {
    final store = (await t.runAsync(_store))!;
    final shot = (await t.runAsync(_png))!;
    voiceEngine = _FakeVoice('specs show the old model');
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
    await t.pumpAndSettle();
    // The note box is ready, with the screen and build filled in.
    expect(find.byKey(const ValueKey('bug-note')), findsOneWidget);
    expect(find.text('Device page'), findsOneWidget);
    expect(find.byKey(const ValueKey('bug-pic-0')), findsOneWidget);
    // Talk: the words type themselves; then type a little more.
    await t.tap(find.byKey(const ValueKey('mic')));
    await t.pump();
    expect(find.text('Specs show the old model'), findsOneWidget);
    await t.enterText(
      find.byKey(const ValueKey('bug-note')),
      'Specs show the old model. Mine is the Go 2',
    );
    await t.tap(find.byKey(const ValueKey('bug-save')));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    final run = TestRun.of(store);
    final bugs = [
      for (final s in run.suggestions)
        if (run.isBugIdea(s)) s,
    ];
    expect(bugs, hasLength(1));
    expect(bugs.single.text, contains('Mine is the Go 2'));
    expect(bugs.single.brief.files, [shot]);
    expect(bugs.single.brief.areas, ['Device page']);
    expect(find.textContaining('Test Run › Bug reports'), findsOneWidget);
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
