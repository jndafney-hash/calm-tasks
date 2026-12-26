import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/print3d.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/clay_today.dart';
import 'package:calm_tasks/ui/home/gaming_today.dart';
import 'package:calm_tasks/ui/home/print_today.dart';
import 'package:calm_tasks/ui/home/ring_card.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/print_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Build 381 (render r-cards-vibe-layout, approved): every project card on
/// Today in the vibe-code layout: pop-out icon, title, summary, a row of
/// rings, tap one for its panel.

Future<(TaskStore, int)> _store(WidgetTester tester, String name) async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 26, 9),
  );
  await tester.runAsync(() => store.load(seed: false));
  final l = (await tester.runAsync(
    () => store.addList(name, kind: ListKind.project),
  ))!;
  return (store, l.id);
}

Widget _app(TaskStore store, Widget child) => StoreScope(
  store: store,
  child: MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: RepaintBoundary(key: const ValueKey('shot'), child: child),
      ),
    ),
  ),
);

Future<void> _shot(WidgetTester tester, String name) async {
  final out = Platform.environment['SHOTS'];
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

/// Every Text in [f] uses one of the card's own fonts, never the plain
/// app font (user: "generic font and it's driving me crazy").
void _themed(WidgetTester tester, Finder f, Set<String> fonts) {
  for (final e
      in find.descendant(of: f, matching: find.byType(Text)).evaluate()) {
    final t = e.widget as Text;
    if (t.data == null || t.data!.trim().isEmpty) continue;
    if (RegExp(r'^[^A-Za-z0-9]+$').hasMatch(t.data!)) {
      continue;
    }
    final family = DefaultTextStyle.of(e).style.merge(t.style).fontFamily;
    if (!fonts.contains(family)) debugPrint('PLAIN: "${t.data}" $family');
  }
  var plain = 0;
  for (final e
      in find.descendant(of: f, matching: find.byType(Text)).evaluate()) {
    final t = e.widget as Text;
    if (t.data == null || t.data!.trim().isEmpty) continue;
    if (RegExp(r'^[^A-Za-z0-9]+$').hasMatch(t.data!)) {
      continue;
    }
    final family = DefaultTextStyle.of(e).style.merge(t.style).fontFamily;
    if (!fonts.contains(family)) plain++;
  }
  expect(plain, 0);
}

void main() {
  testWidgets('Gaming: a ring per device, battery panel, themed fonts', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, 'Gaming');
    await tester.runAsync(
      () => saveGaming(
        store,
        id,
        const GamingData(
          devices: [
            Device(id: 'go', name: 'Legion Go'),
            Device(id: 'tb', name: 'Trimui Brick'),
          ],
          games: [
            Game(
              id: 'ct',
              title: 'Chrono Trigger',
              emulated: true,
              status: GameStatus.playing,
              installedOn: {'tb'},
            ),
            Game(id: 'h', title: 'Hades II', status: GameStatus.playing),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      _app(store, GamingTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ProjectRingCard), findsOneWidget);
    expect(find.byKey(ValueKey('ring-card-icon-$id')), findsOneWidget);
    expect(find.text('GAMING'), findsOneWidget);
    expect(find.textContaining('// 2 DEVICES · 2 PLAYING'), findsOneWidget);
    // Not paired yet: a dashed ring that says so, never a made-up number.
    expect(find.text('NO BATTERY READING YET'), findsOneWidget);
    await _shot(tester, 'gaming');
    _themed(tester, find.byType(GamingTodayCard), {
      'ChakraPetch',
      'PressStart2P',
    });
    // The Brick has Chrono Trigger on it: just that one in its panel.
    await tester.tap(find.byKey(const ValueKey('gaming-ring-tb')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('gaming-today-game-ct')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-today-game-h')), findsNothing);
    expect(find.byKey(const ValueKey('gaming-today-open-tb')), findsOneWidget);
  });

  test('playingOn: games on the device, else every game you play', () {
    const a = Game(id: 'a', title: 'A', installedOn: {'go'});
    const b = Game(id: 'b', title: 'B');
    expect(
      GamingTodayCard.playingOn(const Device(id: 'go', name: 'Go'), [a, b]),
      [a],
    );
    expect(
      GamingTodayCard.playingOn(const Device(id: 'tb', name: 'TB'), [a, b]),
      [a, b],
    );
  });

  testWidgets('Gaming with no devices: a ring per game you play', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, 'Gaming');
    await tester.runAsync(
      () => saveGaming(
        store,
        id,
        const GamingData(
          games: [
            Game(
              id: 'ct',
              title: 'Chrono Trigger',
              status: GameStatus.playing,
              progress: 62,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      _app(store, GamingTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('gaming-ring-g-ct')), findsOneWidget);
    expect(find.text('62%'), findsOneWidget);
  });

  testWidgets('Modeling Clay: green mat, clay fonts, no Pottery switch', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, 'Modeling Clay');
    await tester.runAsync(
      () => saveClay(
        store,
        id,
        const ClayData(
          pieces: [
            ClayPiece(id: 'bob', name: 'Bob the Tomato', emoji: '🍅', stage: 1),
            ClayPiece(id: 'pot', name: 'Bowl', pottery: true, stage: 1),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      _app(store, ClayTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ProjectRingCard), findsOneWidget);
    expect(find.byKey(ValueKey('ring-card-icon-$id')), findsOneWidget);
    expect(find.byKey(const ValueKey('hobby-piece-bob')), findsOneWidget);
    // Pottery pieces stay on the page but off the card for now.
    expect(find.byKey(const ValueKey('hobby-piece-pot')), findsNothing);
    expect(find.byKey(const ValueKey('clay-today-mode-pottery')), findsNothing);
    final title = tester.widget<Text>(
      find.byKey(ValueKey('ring-card-title-$id')),
    );
    expect(
      title.style?.fontFamily ?? clayRingLook.titleStyle.fontFamily,
      'Modak',
    );
    await _shot(tester, 'clay');
    _themed(tester, find.byType(ClayTodayCard), {'Modak', 'Fredoka'});
  });

  testWidgets('3D printing: a ring per print and printer, layer panel', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, '3D printing');
    await tester.runAsync(
      () => savePrint(
        store,
        id,
        const PrintData(
          prints: [
            PrintJob(id: 'hook', name: 'Hook', stage: 0),
            PrintJob(
              id: 'dragon',
              name: 'Dragon',
              emoji: '🐉',
              stage: 3,
              grams: 85,
            ),
            PrintJob(id: 'planter', name: 'Planter', stage: 2),
          ],
          spools: [
            Spool(id: 'black', name: 'Black', color: 0xFF1F1F1F, grams: 60),
          ],
          printers: [PrinterInfo(id: 'p1', name: 'P1S', model: 'P1S')],
        ),
      ),
    );
    await tester.pumpWidget(
      _app(store, PrintTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(ValueKey('ring-card-icon-$id')), findsOneWidget);
    expect(find.text('3D PRINTING'), findsOneWidget);
    expect(
      find.textContaining('// 1 printing · 1 queued · 1 spool low'),
      findsOneWidget,
    );
    for (final r in ['dragon', 'planter', 'hook', 'printer-p1']) {
      expect(find.byKey(ValueKey('print-ring-$r')), findsOneWidget);
    }
    // The one printing now opens first.
    expect(
      find.byKey(const ValueKey('print-today-panel-dragon')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('print-today-low')), findsOneWidget);
    await _shot(tester, 'print');
    await tester.tap(find.byKey(const ValueKey('print-ring-printer-p1')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('to see it live here'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('print-ring-dragon')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('print-today-open-dragon')));
    await tester.pumpAndSettle();
    expect(find.byType(PrintPage), findsOneWidget);
  });

  testWidgets('the pop-out icon opens the project page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, '3D printing');
    await tester.pumpWidget(
      _app(store, PrintTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(ValueKey('ring-card-icon-$id')));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectScreen), findsOneWidget);
  });

  testWidgets('speed: 30 devices, 40 prints build fast', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _store(tester, 'Gaming');
    await tester.runAsync(
      () => saveGaming(
        store,
        id,
        GamingData(
          devices: [
            for (var i = 0; i < 30; i++) Device(id: 'd$i', name: 'Device $i'),
          ],
        ),
      ),
    );
    final (store2, id2) = await _store(tester, '3D printing');
    await tester.runAsync(
      () => savePrint(
        store2,
        id2,
        PrintData(
          prints: [
            for (var i = 0; i < 40; i++)
              PrintJob(id: 'p$i', name: 'Print $i', stage: i % 5),
          ],
        ),
      ),
    );
    final sw = Stopwatch()..start();
    await tester.pumpWidget(
      _app(store, GamingTodayCard(area: store.index.list(id)!)),
    );
    await tester.pump();
    await tester.pumpWidget(
      _app(store2, PrintTodayCard(area: store2.index.list(id2)!)),
    );
    await tester.pump();
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(2500));
  });
}
