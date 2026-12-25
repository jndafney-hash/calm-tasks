import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/clay_library.dart';
import 'package:calm_tasks/ui/projects/clay_piece_parts.dart';
import 'package:calm_tasks/ui/projects/clay_shelf.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _red = 'Sculpey|Premo|Cadmium Red Hue';
const _granite = 'Sculpey|Premo|Gray Granite';

ClayStock _stock(String key, int color, int count, {bool low = false}) {
  final p = key.split('|');
  return ClayStock(
    brand: p[0],
    line: p[1],
    name: p[2],
    color: color,
    count: count,
    low: low,
  );
}

ClayData _data() => ClayData(
  library: [
    _stock(_red, 0xFFD8262C, 2),
    _stock('Sculpey|Premo|White', 0xFFFFFFFF, 1, low: true),
    _stock('Sculpey|Premo|Burnt Umber', 0xFF5C3A25, 3),
    _stock('Sculpey|Premo|Ultramarine Blue Hue', 0xFF283C9A, 1),
    const ClayStock(
      brand: 'Sculpey',
      line: 'Premo',
      name: 'Gray Granite',
      color: 0xFF8A8A88,
      finish: ClayFinish.stone,
      count: 1,
    ),
    const ClayStock(
      brand: 'Sculpey',
      line: 'Premo',
      name: 'Pearl',
      color: 0xFFF4EFE6,
      finish: ClayFinish.pearl,
      count: 1,
    ),
    _stock('Fimo|Fimo Soft|Sunflower', 0xFFF5C518, 2),
    const ClayStock(
      brand: 'Fimo',
      line: 'Fimo Soft',
      name: 'Peppermint',
      color: 0xFF9FD8C4,
      wish: true,
    ),
  ],
);

/// A photo: paper ([paper]) all around, a block ([block]) in the middle,
/// optionally with black and white flecks.
(Uint8List, int, int) _photo(
  List<int> paper,
  List<int> block, {
  bool flecks = false,
}) {
  const w = 60, h = 60;
  final px = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final inside = x > 15 && x < 45 && y > 15 && y < 45;
      var c = inside ? block : paper;
      if (inside && flecks && (x * 7 + y * 13) % 6 == 0) {
        c = (x + y).isEven ? [0, 0, 0] : [255, 255, 255];
      }
      final i = (y * w + x) * 4;
      px[i] = c[0];
      px[i + 1] = c[1];
      px[i + 2] = c[2];
      px[i + 3] = 255;
    }
  }
  return (px, w, h);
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
  await tester.runAsync(() => saveClay(store, l.id, _data()));
  return (store, l.id);
}

Widget _app(TaskStore store, Widget child) => StoreScope(
  store: store,
  child: MaterialApp(
    home: RepaintBoundary(key: const ValueKey('shot'), child: child),
  ),
);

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

void main() {
  test('color groups and shelf order', () {
    expect(hueGroup(0xFFD8262C), 'reds');
    expect(hueGroup(0xFFF08A1C), 'oranges');
    expect(hueGroup(0xFFF2C200), 'yellows');
    expect(hueGroup(0xFF2F9A4A), 'greens');
    expect(hueGroup(0xFF283C9A), 'blues');
    expect(hueGroup(0xFF5B2D86), 'purples');
    expect(hueGroup(0xFFF2B5B8), 'pinks');
    expect(hueGroup(0xFF5C3A25), 'browns');
    expect(hueGroup(0xFFFFFFFF), 'w+k');
    expect(hueGroup(0xFF1B1B1B), 'w+k');
    final d = _data();
    final shelf = sortShelf(shelfStock(d), ShelfSort.color);
    expect(shelf.first.name, 'Cadmium Red Hue');
    expect(shelf.map((s) => s.name), contains('Peppermint'));
    expect(sortShelf(shelfStock(d), ShelfSort.low).map((s) => s.name), [
      'White',
    ]);
    expect(sortShelf(shelfStock(d), ShelfSort.az).first.name, 'Burnt Umber');
    expect(shelfNeeds(shelfStock(d)), (low: 1, wanted: 1));
    expect(shelfBrands(d).first, ('Sculpey', 9));
    final ghosts = chartGhosts(d, 'Sculpey', 'Premo');
    expect(ghosts.map((g) => g.name), contains('Wasabi'));
    expect(ghosts.map((g) => g.name), isNot(contains('Cadmium Red Hue')));
  });

  test('barcodes: known adds one; new is remembered', () {
    expect(cleanCode(' 7 15634 05566 2 '), '715634055662');
    expect(cleanCode('hello'), isNull);
    expect(cleanCode('123'), isNull);
    var d = _data();
    expect(scanPacket(d, '715634055662'), isNull);
    final (d2, s) = rememberPacket(d, '715634055662', _red)!;
    expect(s.count, 3);
    expect(d2.barcodes['715634055662'], _red);
    final (d3, s3) = scanPacket(d2, '715634055662')!;
    expect(s3.count, 4);
    // A catalog color you didn't have yet joins the shelf.
    d = d3;
    final (d4, w) = rememberPacket(d, '0000111122223', 'Sculpey|Premo|Wasabi')!;
    expect(w.count, 1);
    expect(shelfStock(d4).map((x) => x.name), contains('Wasabi'));
    // Saved and read back.
    final back = ClayData.fromJson(d4.toJson());
    expect(back.barcodes.length, 2);
    expect(clayColor(back, _red)!.count, 4);
  });

  test('match my block: white balance from the paper, speckles', () {
    // Warm indoor light: the paper looks yellowish; the block is red.
    final (px, w, h) = _photo([240, 225, 190], [200, 40, 35]);
    final m = matchBlock(px, w, h)!;
    final r = (m.color >> 16) & 0xFF, b = m.color & 0xFF;
    expect(r, greaterThan(190));
    // The yellow cast is taken out: blue goes up from 35.
    expect(b, greaterThan(38));
    expect(m.speckled, isFalse);
    final g = matchBlock(
      _photo([250, 250, 250], [138, 138, 136], flecks: true).$1,
      60,
      60,
    )!;
    expect(g.speckled, isTrue);
    // No paper (dark all round) or nothing but paper: can't read it.
    expect(matchBlock(_photo([40, 40, 40], [200, 40, 35]).$1, 60, 60), isNull);
    expect(
      matchBlock(_photo([250, 250, 250], [250, 250, 250]).$1, 60, 60),
      isNull,
    );
    // A matched color keeps its photo color and is saved.
    final s = clayColor(_data(), _red)!.copyWith(color: m.color, matched: true);
    final back = ClayStock.fromJson(s.toJson())!;
    expect(back.matched, isTrue);
    expect(back.color, m.color);
    expect(chartColor(back)!.color, 0xFFD8262C);
  });

  testWidgets('the shelf: All by color, brand tab, chart ghosts, shop', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(_app(store, ClayLibraryPage(listId: id)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Clay Stash'), findsOneWidget);
    // All opens first when you have clay, grouped by color with a rail.
    expect(
      find.byKey(const ValueKey('clay-shelf-Sculpey|Premo|Cadmium Red Hue')),
      findsOneWidget,
    );
    expect(find.text('reds'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-rail-blues')), findsOneWidget);
    expect(find.byType(ClayPacket), findsNWidgets(8));
    await _shot(tester, 'shelf-all');
    // Low only.
    await tester.tap(find.byKey(const ValueKey('clay-sort-low')));
    await tester.pump();
    expect(find.byType(ClayPacket), findsOneWidget);
    // Sculpey: its Premo shelf, then the rest of the chart as ghosts.
    await tester.tap(find.byKey(const ValueKey('clay-shelf-brand-Sculpey')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('// NOT ON YOUR SHELF YET · Premo chart'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-color-Wasabi')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('clay-packet-count-Burnt Umber')),
      findsOneWidget,
    );
    await _shot(tester, 'shelf-brand');
    await tester.tap(find.byKey(const ValueKey('clay-shelf-shop')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(
      ShoppingList.of(store).items.map((i) => i.name).join(' '),
      contains('White'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('scan a packet: new code → pick its color → remembered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldScan = ClayScan.scan, oldChoose = ClayScan.choose;
    addTearDown(() {
      ClayScan.scan = oldScan;
      ClayScan.choose = oldChoose;
    });
    ClayScan.scan = (_) async => '715634055662';
    var asked = 0;
    ClayScan.choose = (_, _) async {
      asked++;
      return _red;
    };
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(_app(store, ClayLibraryPage(listId: id)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('clay-scan')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('+1 · you have 3'), findsOneWidget);
    // Keep scanning: the same code now adds right away.
    await tester.tap(find.byKey(const ValueKey('clay-scan-again')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('+1 · you have 4'), findsOneWidget);
    expect(asked, 1);
    await tester.tap(find.byKey(const ValueKey('clay-scan-done')));
    await tester.pumpAndSettle();
    final d = clayOf(store, id);
    expect(d.barcodes['715634055662'], _red);
    expect(clayColor(d, _red)!.count, 4);

    // "Which color is this?": tapping a packet answers with its key.
    String? picked;
    await tester.pumpWidget(
      _app(
        store,
        Builder(
          builder: (c) => TextButton(
            key: const ValueKey('go'),
            onPressed: () async =>
                picked = await Navigator.of(c)
                    .push(ClayLibraryPage.chooseRoute(id)),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    expect(find.text('Which color is this?'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-scan')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('clay-color-Wasabi')));
    await tester.pumpAndSettle();
    expect(picked, 'Sculpey|Premo|Wasabi');
  });

  testWidgets('📷 match my block from the color sheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldPick = ClayPhotos.pick, oldRead = ClayMatch.read;
    addTearDown(() {
      ClayPhotos.pick = oldPick;
      ClayMatch.read = oldRead;
    });
    ClayPhotos.pick = (_, {paste = false}) async => '/nope/block.jpg';
    ClayMatch.read = (_) async =>
        _photo([250, 250, 250], [140, 136, 132], flecks: true);
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(_app(store, ClayLibraryPage(listId: id)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('clay-shelf-$_granite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-match-go')));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clay-match-ball')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-match-ok')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    final g = clayColor(clayOf(store, id), _granite)!;
    expect(g.matched, isTrue);
    expect(g.finish, ClayFinish.stone);
    expect(g.color, isNot(0xFF8A8A88));
    expect(find.byKey(const ValueKey('clay-match-reset')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-match-reset')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(clayColor(clayOf(store, id), _granite)!.color, 0xFF8A8A88);
  });

  testWidgets('speed: a shelf of 120 packets', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = (await tester.runAsync(
      () => store.addList('Clay', kind: ListKind.project),
    ))!;
    final lib = [
      for (var i = 0; i < 120; i++)
        ClayStock(
          brand: 'Sculpey',
          line: 'Premo',
          name: 'C$i',
          color: 0xFF000000 | ((i * 2654435761) & 0xFFFFFF),
          finish: ClayFinish.values[i % ClayFinish.values.length],
          count: 1 + i % 3,
          custom: true,
        ),
    ];
    await tester.runAsync(() => saveClay(store, l.id, ClayData(library: lib)));
    final sw = Stopwatch()..start();
    await tester.pumpWidget(_app(store, ClayLibraryPage(listId: l.id)));
    await tester.pump(const Duration(milliseconds: 300));
    sw.stop();
    // ignore: avoid_print
    print('shelf of 120: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(3000));
    expect(tester.takeException(), isNull);
  });
}
