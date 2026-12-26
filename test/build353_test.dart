import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/clay_today.dart';
import 'package:calm_tasks/ui/projects/clay_board.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  final out = Platform.environment['SHOT'];
  if (out == null) return;
  await tester.runAsync(() async {
    final b = tester.renderObject(
      find.byKey(const ValueKey('shot')),
    ) as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<(TaskStore, int)> _setup(WidgetTester tester) async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await tester.runAsync(() => store.load(seed: false));
  final l = (await tester.runAsync(
    () => store.addList('Polymer clay', kind: ListKind.project),
  ))!;
  final d = ClayData(
    pieces: [
      ClayPiece(
        id: 'frog',
        name: 'Frog earrings',
        emoji: '🐸',
        stage: 2,
        started: DateTime(2026, 12, 24),
        steps: const [ClayStep('Sand the edges'), ClayStep('Glaze')],
      ),
      const ClayPiece(id: 'mush', name: 'Mushroom', emoji: '🍄', stage: 1),
      const ClayPiece(id: 'cat', name: 'Cat magnet', emoji: '🐱', stage: 3),
      const ClayPiece(id: 'clip', name: 'Hair clip', emoji: '🌸', stage: 4),
    ],
    bake: BakeTimer(
      label: 'Frog earrings',
      total: const Duration(minutes: 30),
      endsAt: DateTime.now().add(const Duration(minutes: 14)),
    ),
  );
  await tester.runAsync(() => saveClay(store, l.id, d));
  return (store, l.id);
}

void main() {
  test('pieces keep their start, steps and log; board columns', () {
    final p = ClayPiece(
      id: 'a',
      name: 'Frog',
      stage: 1,
      started: DateTime(2026, 12, 22),
      steps: const [ClayStep('Sand', done: true), ClayStep('Glaze')],
      log: [ClayLogEntry(DateTime(2026, 12, 22), 'Started')],
    );
    final back = ClayPiece.fromJson(p.toJson())!;
    expect(back.started, DateTime(2026, 12, 22));
    expect(back.steps.first.done, isTrue);
    expect(back.steps.last.text, 'Glaze');
    expect(back.log.single.text, 'Started');
    // Old pieces read fine without them.
    expect(ClayPiece.fromJson({'id': 'x', 'n': 'Old'})!.steps, isEmpty);
    expect(boardColumnOf(p), 0);
    expect(boardColumnOf(p.copyWith(stage: 2)), 1);
    expect(boardColumnOf(p.copyWith(stage: 4)), 3);
    expect(boardColumns(pottery: true).first.$1, 'THROW');
    expect(p.progress, 0.25);
    var d = ClayData(pieces: [p]);
    d = movePiece(d, 'a', 2, DateTime(2026, 12, 25));
    expect(d.pieces.single.stageLabel, 'Baking');
    expect(d.pieces.single.log.last.text, 'Moved to Baking');
    // Moving to the stage it's on logs nothing.
    expect(
      movePiece(d, 'a', 2, DateTime(2026, 12, 25)).pieces.single.log,
      hasLength(2),
    );
  });

  testWidgets('Today card: a ring per piece, tap one for its panel', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: ClayTodayCard(area: store.index.list(id)!),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    // Finished pieces have no ring.
    for (final p in ['frog', 'mush', 'cat']) {
      expect(find.byKey(ValueKey('hobby-piece-$p')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('hobby-piece-clip')), findsNothing);
    // The oven's piece is open first.
    expect(find.byKey(const ValueKey('clay-today-panel-frog')), findsOneWidget);
    expect(find.textContaining('left in the oven'), findsOneWidget);
    expect(find.textContaining('Glaze'), findsOneWidget);
    await _shot(tester, 'today');
    await tester.tap(find.byKey(const ValueKey('hobby-piece-mush')));
    await tester.pump(const Duration(milliseconds: 700));
    // Build 376: the old panel fades out first.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('clay-today-panel-mush')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-today-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 700));
    final mush = clayOf(store, id).pieces.firstWhere((p) => p.id == 'mush');
    expect(mush.stageLabel, 'Baking');
    expect(mush.log.last.text, 'Moved to Baking');
    await tester.tap(find.byKey(const ValueKey('clay-today-open')));
    await tester.pumpAndSettle();
    expect(find.byType(ClayPiecePage), findsOneWidget);
    expect(find.text('MUSHROOM'), findsOneWidget);
  });

  testWidgets('Clay page: Mat board columns, next ›, piece page tabs', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: ClayPanel(listId: id),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('clay-board')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-board-oven')), findsOneWidget);
    // Each piece sits in its stage's column.
    expect(find.byKey(const ValueKey('clay-cut-mush-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-cut-frog-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-cut-cat-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-cut-clip-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-next-clip')), findsNothing);
    await _shot(tester, 'page');
    await tester.tap(find.byKey(const ValueKey('clay-next-cat')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('clay-cut-cat-3')), findsOneWidget);
    // Open a piece: stage track and tabs.
    await tester.tap(find.byKey(const ValueKey('clay-piece-frog')));
    await tester.pumpAndSettle();
    expect(find.text('FROG EARRINGS'), findsOneWidget);
    expect(find.text('// molding · day 2'), findsOneWidget);
    expect(find.text('In the oven'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-tab-steps')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('clay-step-0')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    var frog = clayOf(store, id).pieces.firstWhere((p) => p.id == 'frog');
    expect(frog.steps.first.done, isTrue);
    expect(frog.log.last.text, 'Done: Sand the edges');
    await tester.tap(find.byKey(const ValueKey('clay-stage-3')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    frog = clayOf(store, id).pieces.firstWhere((p) => p.id == 'frog');
    expect(frog.stageLabel, 'Sanding');
    await tester.tap(find.byKey(const ValueKey('clay-tab-log')));
    await tester.pump();
    expect(find.text('Moved to Sanding'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-tab-clay')));
    await tester.pump();
    expect(find.byKey(const ValueKey('clay-piece-colors')), findsOneWidget);
  });

  testWidgets('speed: a board with 60 pieces builds fast', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = (await tester.runAsync(
      () => store.addList('Clay', kind: ListKind.project),
    ))!;
    final d = ClayData(
      pieces: [
        for (var i = 0; i < 60; i++)
          ClayPiece(
            id: 'p$i',
            name: 'Piece $i',
            stage: i % 5,
            steps: [for (var s = 0; s < 6; s++) ClayStep('Step $s')],
          ),
      ],
    );
    await tester.runAsync(() => saveClay(store, l.id, d));
    final sw = Stopwatch()..start();
    for (var pass = 0; pass < 5; pass++) {
      await tester.pumpWidget(
        StoreScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                key: ValueKey(pass),
                child: Column(
                  children: [
                    ClayTodayCard(area: store.index.list(l.id)!),
                    ClayPanel(listId: l.id),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    sw.stop();
    // ignore: avoid_print
    print('clay board 60 pieces x5: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });
}
