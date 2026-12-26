import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/gaming_today.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retro or modern from the name, or as set', () {
    expect(guessRetro('Trimui Brick', DeviceShape.handheld), isTrue);
    expect(guessRetro('Miyoo Mini Plus', DeviceShape.handheld), isTrue);
    expect(guessRetro('Legion Go', DeviceShape.handheld), isFalse);
    expect(guessRetro('Steam Deck OLED', DeviceShape.handheld), isFalse);
    expect(guessRetro('Desk PC', DeviceShape.handheld), isFalse);
    expect(
      const Device(id: 'a', name: 'Legion Go', era: 'retro').retro,
      isTrue,
    );
    final d = Device.fromJson(
      const Device(id: 'a', name: 'Trimui Brick', era: 'modern').toJson(),
    )!;
    expect(d.era, 'modern');
    expect(d.retro, isFalse);
  });

  testWidgets('Gaming Today card: chomper, rows, retro/modern devices', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        const GamingData(
          devices: [
            Device(
              id: 'go',
              name: 'Legion Go',
              drives: [DriveInfo('C:', 1000000, 250000)],
              romCount: 2237,
            ),
            Device(id: 'tb', name: 'Trimui Brick', romCount: 812),
          ],
          games: [
            Game(
              id: 'ct',
              title: 'Chrono Trigger',
              emulated: true,
              system: 'SNES',
              status: GameStatus.playing,
              progress: 62,
            ),
            Game(
              id: 'h',
              title: 'Hades II',
              system: 'Steam',
              status: GameStatus.playing,
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: GamingTodayCard(area: store.index.list(l!.id)!),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('gaming-today-chomper')), findsOneWidget);
    expect(find.byKey(const ValueKey('glow-controller')), findsOneWidget);
    expect(find.byKey(const ValueKey('glow-play')), findsOneWidget);
    expect(find.byKey(const ValueKey('glow-apps')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-today-game-ct')), findsOneWidget);
    // Build 381: one ring per device (vibe-code layout), the first open.
    expect(find.byKey(const ValueKey('gaming-ring-go')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-ring-tb')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-ring-panel-go')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('gaming-today-battery-go')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('gaming-ring-tb')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('gaming-ring-panel-tb')), findsOneWidget);
    expect(find.byKey(ValueKey('card-dock-${l.id}')), findsOneWidget);
    final out = Platform.environment['SHOT'];
    if (out != null) {
      await tester.runAsync(() async {
        final b = tester.renderObject(
          find.byKey(const ValueKey('shot')),
        ) as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.pumpAndSettle();
  });
}
