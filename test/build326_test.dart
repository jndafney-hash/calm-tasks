import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/clay_library.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Clay Stash: catalog lines, counts, low, wishlist, custom colors', () {
    var d = const ClayData();
    expect(clayBrands(d).first, 'Sculpey');
    expect(clayLines(d, 'Sculpey'), contains('Premo'));
    expect(clayLines(d, 'Fimo'), contains('Fimo Effect'));
    final premo = lineColors(d, 'Sculpey', 'Premo');
    expect(premo.length, clayCatalog['Sculpey']!['Premo']!.length);
    final white = premo.firstWhere((c) => c.name == 'White');
    expect(white.status, ColorStatus.out);

    d = putStock(d, white.copyWith(count: 3));
    d = putStock(
      d,
      lineColors(
        d,
        'Sculpey',
        'Premo',
      ).firstWhere((c) => c.name == 'Turquoise').copyWith(count: 1, low: true),
    );
    expect(clayColor(d, white.key)!.count, 3);
    expect(lowClay(d), ['Turquoise']);
    final sum = librarySummary(d);
    expect((sum.blocks, sum.colors, sum.low), (4, 2, 1));

    // A catalog color you no longer have or want leaves the stash.
    d = putStock(d, clayColor(d, white.key)!.copyWith(count: 0));
    expect(d.library.where((s) => s.name == 'White'), isEmpty);
    // Wishlist keeps it.
    d = putStock(d, white.copyWith(wish: true));
    expect(clayColor(d, white.key)!.wish, isTrue);

    // Your own brand / line / color.
    d = d.copyWith(
      extraLines: {
        'Pardo': ['Art Clay'],
      },
    );
    d = putStock(
      d,
      const ClayStock(
        brand: 'Pardo',
        line: 'Art Clay',
        name: 'Moss',
        color: 0xFF6B8F3A,
        count: 2,
        custom: true,
      ),
    );
    expect(clayBrands(d), contains('Pardo'));
    expect(lineColors(d, 'Pardo', 'Art Clay').single.name, 'Moss');
    expect(
      clayShoppingName(clayColor(d, clayKey('Pardo', 'Art Clay', 'Moss'))!),
      'Pardo Art Clay Moss polymer clay',
    );
    expect(clayShoppingName(white), 'Sculpey Premo White polymer clay');

    // Round trip, with a piece's colors and a new primary brand.
    d = d.copyWith(
      primary: 'Fimo',
      pieces: [
        ClayPiece(id: 'f', name: 'Frog', colors: [white.key]),
      ],
    );
    final back = ClayData.fromJson(d.toJson());
    expect(back.primary, 'Fimo');
    expect(clayBrands(back).first, 'Fimo');
    expect(back.pieces.single.colors, [white.key]);
    expect(back.library.length, d.library.length);
    expect(back.extraLines['Pardo'], ['Art Clay']);
    expect(clayColor(back, clayKey('Pardo', 'Art Clay', 'Moss'))!.count, 2);
  });

  test('The old Clay stash moves into the Clay Stash once', () {
    final old = {
      'stash': [
        {'n': 'Mint', 'c': 0xFF7CC4B8, 'l': true},
        {'n': 'Oat', 'c': 0xFFD9C3A0},
      ],
    };
    final d = ClayData.fromJson(old);
    expect(d.library.length, 2);
    expect(d.library.first.brand, myClayBrand);
    expect(d.library.first.status, ColorStatus.low);
    expect(lowClay(d), ['Mint']);
    // Saved again: no second copy.
    expect(ClayData.fromJson(d.toJson()).library.length, 2);
  });

  testWidgets('Clay Stash: dropdown brand, line, count, and piece colors', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await store.load();
    final l = await store.addList('Clay', kind: ListKind.project);
    await saveClay(
      store,
      l.id,
      const ClayData(
        pieces: [ClayPiece(id: 'p1', name: 'Frog')],
      ),
    );
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: ClayPanel(listId: l.id)),
          ),
        ),
      ),
    );
    expect(find.text('🎨 CLAY STASH'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-open-library')));
    await tester.pumpAndSettle();
    expect(find.text('Clay Stash'), findsOneWidget);
    // Sculpey › Premo opens first.
    expect(find.byKey(const ValueKey('clay-color-Wasabi')), findsOneWidget);

    // Dropdown: pick Fimo, then its Effect line.
    await tester.tap(find.byKey(const ValueKey('clay-brand-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-brand-Fimo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-line-Fimo Effect')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clay-color-Granite')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-finish-metallic')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clay-color-Granite')), findsNothing);
    expect(
      find.byKey(const ValueKey('clay-color-Metallic Gold')),
      findsOneWidget,
    );

    // A color's sheet: two blocks, running low.
    await tester.tap(find.byKey(const ValueKey('clay-color-Metallic Gold')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-count-plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-count-plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-low')));
    await tester.pumpAndSettle();
    final gold = clayColor(
      clayOf(store, l.id),
      clayKey('Fimo', 'Fimo Effect', 'Metallic Gold'),
    )!;
    expect((gold.count, gold.status), (2, ColorStatus.low));
    await tester.tap(find.byKey(const ValueKey('clay-add-shopping')));
    await tester.pumpAndSettle();
    expect(
      ShoppingList.of(store).items
          .any((i) => i.name.contains('Fimo Effect Metallic Gold')),
      isTrue,
    );
  });

  testWidgets('A piece picks its colors and sees what you have', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await store.load();
    final l = await store.addList('Clay', kind: ListKind.project);
    final white = clayKey('Sculpey', 'Premo', 'White');
    final teal = clayKey('Sculpey', 'Premo', 'Turquoise');
    var d = const ClayData(
      pieces: [ClayPiece(id: 'p1', name: 'Frog')],
    );
    d = putStock(d, clayColor(d, white)!.copyWith(count: 3));
    await saveClay(store, l.id, d);
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: ClayLibraryPage(listId: l.id, pieceId: 'p1'),
        ),
      ),
    );
    expect(find.text('Colors for Frog'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-color-White')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-color-Turquoise')));
    await tester.pumpAndSettle();
    expect(clayOf(store, l.id).pieces.single.colors, [white, teal]);
    expect(find.text('Done · 2 colors'), findsOneWidget);
    // Tap again: off.
    await tester.tap(find.byKey(const ValueKey('clay-color-Turquoise')));
    await tester.pumpAndSettle();
    expect(clayOf(store, l.id).pieces.single.colors, [white]);
  });
}
