import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/game_shelf.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/shelf_page.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final b = tester.renderObject(
      find.byKey(const ValueKey('shot')),
    ) as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

const _store = [
  'Celeste', 'Dead Cells', 'Dredge', 'Hades', 'Hollow Knight', 'Inscryption', //
  'Minecraft', 'Outer Wilds', 'Stardew Valley', 'Tunic', '7 Days to Die',
];
const _roms = [
  ('Chrono Trigger', 'SNES'),
  ('Earthbound', 'SNES'),
  ('F-Zero', 'SNES'),
  ('Golden Sun', 'GBA'),
  ('Metroid Fusion', 'GBA'),
  ('Mother 3', 'GBA'),
  ('Ocarina of Time', 'N64'),
  ('Super Metroid', 'SNES'),
  ('Tetris', 'GB'),
  ('Wario Land', 'GB'),
  ('Yoshi\'s Island', 'SNES'),
  ('Zelda', 'NES'),
  ('Pokemon Pearl', 'DS'),
  ('Kirby', 'GB'),
  ('Banjo-Kazooie', 'N64'),
  ('Advance Wars', 'GBA'),
  ('Bomberman', 'SNES'),
  ('Contra', 'NES'),
  ('Donkey Kong', 'SNES'),
  ('Excitebike', 'NES'),
  ('Final Fight', 'SNES'),
];

Future<(TaskStore, int)> _open(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 860));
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
      GamingData(
        devices: const [
          Device(id: 'go', name: 'Legion Go', reportedGames: _store),
        ],
        games: [
          for (final (t, s) in _roms)
            Game(id: 'r$t', title: t, emulated: true, system: s),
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
        home: GameShelfPage(listId: l!.id),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  return (store, l.id);
}

void main() {
  test('titles file under a letter or #', () {
    expect(shelfLetter('Hades'), 'H');
    expect(shelfLetter('7 Days to Die'), '#');
    expect(shelfLetter(' zelda'), 'Z');
  });

  testWidgets('bookcase: games on full shelves, A–Z, ROMs switch', (t) async {
    await _open(t);
    // Build 304: opens on All; pick Games.
    await t.tap(find.byKey(const ValueKey('shelf-kind-games')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    // Games first, filed #, C, D… with letter tabs.
    expect(
      find.byKey(const ValueKey('library-card-7 Days to Die')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('shelf-letter-#')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-card-Chrono Trigger')),
      findsNothing,
    );
    await _shot(t, 'games');
    // The side switch flips to ROMs.
    await t.tap(find.byKey(const ValueKey('shelf-kind-roms')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(
      find.byKey(const ValueKey('library-card-Advance Wars')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('library-card-Hades')), findsNothing);
    // Drag to the bottom of A–Z: jumps to the end of the shelf.
    final az = find.byKey(const ValueKey('shelf-az'));
    await t.tapAt(t.getBottomLeft(az) + const Offset(10, -3));
    await t.pump();
    expect(find.byKey(const ValueKey('shelf-bubble')), findsOneWidget);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('library-card-Zelda')), findsOneWidget);
    await _shot(t, 'roms');
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('shelf-bubble')), findsNothing);
  });

  testWidgets('system chips and the controller bumpers', (t) async {
    await _open(t);
    // All → Games → ROMs with RB.
    await t.sendKeyEvent(LogicalKeyboardKey.gameButtonRight1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.gameButtonRight1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(
      find.byKey(const ValueKey('library-card-Advance Wars')),
      findsOneWidget,
    );
    await t.ensureVisible(find.byKey(const ValueKey('shelf-chip-r:GB')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('shelf-chip-r:GB')));
    await t.pump(const Duration(milliseconds: 400));
    expect(
      find.byKey(const ValueKey('library-card-Advance Wars')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('library-card-Kirby')), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.gameButtonLeft1);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(find.byKey(const ValueKey('library-card-Celeste')), findsOneWidget);
  });

  testWidgets('build 304: All shows games and ROMs; icons only', (t) async {
    await _open(t);
    // Every piece from # on, games and ROMs together.
    expect(
      find.byKey(const ValueKey('library-card-7 Days to Die')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('library-card-Advance Wars')),
      findsOneWidget,
    );
    expect(find.text('GAMES'), findsNothing);
    expect(find.text('ROMS'), findsNothing);
    expect(find.byKey(const ValueKey('shelf-kind-all')), findsOneWidget);
    expect(find.text('📚 Game shelf'), findsOneWidget);
    await _shot(t, 'all');
  });
}
