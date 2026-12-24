import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/game_media.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/game_shelf.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = tester.renderObject(
      find.byKey(const ValueKey('shot')),
    ) as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  test('ROMs are Retro, store games Modern, and the right media', () {
    expect(isRetro('rom'), isTrue);
    expect(isRetro('emulators'), isTrue);
    expect(isRetro('steam'), isFalse);
    expect(isRetro('steam', override: true), isTrue);
    expect(isRetro('rom', override: false), isFalse);
    expect(mediaFor(retro: false, system: 'PS1'), GameMedia.gameCase);
    expect(mediaFor(retro: true, system: 'SNES'), GameMedia.cart);
    expect(mediaFor(retro: true, system: 'PS1'), GameMedia.disc);
    expect(mediaFor(retro: true, system: 'Sega Saturn'), GameMedia.disc);
    expect(mediaFor(retro: true, system: 'GBA'), GameMedia.miniCart);
    expect(mediaFor(retro: true, system: 'Nintendo DS'), GameMedia.miniCart);
    expect(mediaFor(retro: true), GameMedia.cart);
    expect(caseBand('xbox').$1, 'XBOX');
    expect(steamLogo('620'), endsWith('/620/logo.png'));
    expect(
      steamIdFromArt(
        'https://cdn.cloudflare.steamstatic.com/steam/apps/1145360/library_600x900.jpg',
      ),
      '1145360',
    );
    final m = parseEraOverrides(
      encodeEraOverrides({'hades': true, 'tetris': false}),
    );
    expect(m, {'hades': true, 'tetris': false});
  });

  testWidgets('Game shelf: cases, carts, discs; a case opens on its page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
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
          devices: [Device(id: 'go', name: 'Legion Go')],
          games: [
            Game(
              id: 'h',
              title: 'Hades',
              steamId: '1145360',
              installedOn: {'go'},
            ),
            Game(
              id: 'c',
              title: 'Chrono Trigger',
              emulated: true,
              system: 'SNES',
              installedOn: {'go'},
            ),
            Game(
              id: 'f',
              title: 'Final Fantasy VII',
              emulated: true,
              system: 'PS1',
              installedOn: {'go'},
            ),
            Game(
              id: 'p',
              title: 'Pokemon Emerald',
              emulated: true,
              system: 'GBA',
              installedOn: {'go'},
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          builder: (_, child) =>
              RepaintBoundary(key: const ValueKey('shot'), child: child),
          home: DevicePage(listId: l!.id, deviceId: 'go'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    final shelf = find.byKey(const ValueKey('game-shelf'));
    await tester.scrollUntilVisible(
      shelf,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Game shelf'), findsOneWidget);
    // Build 302: Games and ROMs are switched, not stacked.
    expect(find.byKey(const ValueKey('library-card-Hades')), findsOneWidget);
    await _shot(tester, 'shelf');
    await tester.tap(find.byKey(const ValueKey('shelf-kind-roms')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('library-card-Hades')), findsNothing);
    // Long press switches a ROM to Modern (it becomes a case).
    await tester.longPress(
      find.byKey(const ValueKey('library-card-Chrono Trigger')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(GameShelf.overrides(store, l.id)['chrono trigger'], isFalse);
    await tester.tap(find.byKey(const ValueKey('shelf-kind-games')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('library-card-Chrono Trigger')),
      findsOneWidget,
    );
    // Open Hades: the case flies in, opens, and the disc comes out.
    await tester.tap(find.byKey(const ValueKey('library-card-Hades')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('game-case-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-disc')), findsOneWidget);
    expect(find.byKey(const ValueKey('game-logo-text')), findsWidgets);
    await _shot(tester, 'game');
    // Modern ⇄ Retro on the page.
    await tester.tap(find.byKey(const ValueKey('game-era')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(gamingOf(store, l.id).game('h')!.emulated, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
