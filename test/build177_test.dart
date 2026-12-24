import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/link_import.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/supplies.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/link_fetch.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _michaels = '''
<html><head>
<meta property="og:site_name" content="Michaels">
<script type="application/ld+json">
{"@context":"https://schema.org","@graph":[
 {"@type":"BreadcrumbList","itemListElement":[]},
 {"@type":"Product","name":"Sculpey III&reg; Polymer Clay, 2oz. White, Pack of 3",
  "image":["/img/sculpey.jpg"],"brand":{"@type":"Brand","name":"Sculpey"},
  "offers":{"@type":"AggregateOffer","lowPrice":"7.49","offers":[
    {"@type":"Offer","price":"8.99","seller":{"name":"Michaels"}},
    {"@type":"Offer","price":7.49,"seller":{"name":"Amazon"}}]}}
]}
</script></head><body></body></html>''';

const _ikeaList = '''
<script type="application/ld+json">
{"@type":"ItemList","itemListElement":[
 {"@type":"ListItem","item":{"@type":"Product","name":"KALLAX Shelf unit",
  "image":"https://img.example/kallax.jpg","offers":{"price":"69.99"}}},
 {"@type":"ListItem","item":{"@type":"Product","name":"LACK Side table",
  "image":"https://img.example/lack.jpg","offers":{"price":"14.99"}}}]}
</script>''';

const _amazon = '''
<span id="productTitle" class="a-size-large">  Hatchbox PLA 3D Printer Filament, 1.75mm, 1 kg  </span>
<span class="a-price"><span class="a-offscreen">\$22.99</span></span>
<img id="landingImage" data-old-hires="https://m.media-amazon.com/images/I/fil.jpg" src="x">''';

const _og = '''
<head><title>Cordless Drill | The Home Depot</title>
<meta property="og:title" content="20V Cordless Drill Kit | The Home Depot">
<meta property="og:image" content="https://images.thd.example/drill.jpg">
<meta property="product:price:amount" content="99.00"></head>''';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load(seed: false);
  return store;
}

Future<NavigatorState> _app(WidgetTester tester, TaskStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
  return Navigator.of(tester.element(find.byType(Scaffold).first));
}

void _fakePages() {
  LinkFetch.get = (u) async => switch (u.host) {
    'www.michaels.com' => _michaels,
    'www.ikea.com' => _ikeaList,
    'www.amazon.com' => _amazon,
    'www.homedepot.com' => _og,
    _ => throw Exception('blocked'),
  };
}

void main() {
  test(
    'reads products: JSON-LD stores and prices, lists, Amazon, Open Graph',
    () {
      final m = parseProductPage(
        _michaels,
        Uri.parse('https://www.michaels.com/p/1'),
      );
      expect(m, hasLength(1));
      expect(m.single.name, 'Sculpey III® Polymer Clay, 2oz. White, Pack of 3');
      expect(m.single.brand, 'Sculpey');
      expect(m.single.image, 'https://www.michaels.com/img/sculpey.jpg');
      expect(m.single.pack, 3);
      expect(m.single.size, 'Pack of 3');
      expect(
        [for (final p in m.single.prices) (p.store, p.price)],
        [('Michaels', 8.99), ('Amazon', 7.49)],
      );
      expect(m.single.best!.store, 'Amazon');
      expect(m.single.toOffer().price, 7.49);

      final l = parseProductPage(
        _ikeaList,
        Uri.parse('https://www.ikea.com/us/x'),
      );
      expect(l.map((p) => p.name), ['KALLAX Shelf unit', 'LACK Side table']);
      expect(l.first.prices.single.store, 'IKEA');

      final a = parseProductPage(
        _amazon,
        Uri.parse('https://www.amazon.com/dp/B0'),
      );
      expect(a.single.name, 'Hatchbox PLA 3D Printer Filament, 1.75mm, 1 kg');
      expect(a.single.prices.single.price, 22.99);
      expect(a.single.image, 'https://m.media-amazon.com/images/I/fil.jpg');
      expect(a.single.size, '1 kg');

      final o = parseProductPage(
        _og,
        Uri.parse('https://www.homedepot.com/p/9'),
      );
      expect(o.single.name, '20V Cordless Drill Kit');
      expect(o.single.prices.single.store, 'The Home Depot');
      expect(o.single.prices.single.price, 99);

      expect(
        parseProductPage('<p>nothing</p>', Uri.parse('https://x.dev')),
        isEmpty,
      );
      expect(
        extractLinks('get https://a.co/d/abc, and (https://www.ikea.com/x).')
            .map((u) => u.toString()),
        ['https://a.co/d/abc', 'https://www.ikea.com/x'],
      );
      expect(storeFromHost('a.co'), 'Amazon');
      expect(packOf('Brush Set 12-Pack')!.$1, 12);
      expect(packOf('Set of 4 knobs')!.$2, 'Set of 4');
    },
  );

  testWidgets('Shopping: import from links, change quantity, add', (
    tester,
  ) async {
    final store = await _store();
    _fakePages();
    final nav = await _app(tester, store);
    nav.push(ShoppingScreen.route());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-import')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('import-links')),
      'https://www.michaels.com/p/1\nhttps://www.ikea.com/us/x https://blocked.example/p',
    );
    await tester.tap(find.byKey(const ValueKey('import-read')));
    await tester.pumpAndSettle();
    expect(
      find.text('Sculpey III® Polymer Clay, 2oz. White, Pack of 3'),
      findsOneWidget,
    );
    expect(find.text('Amazon · \$7.49 · best'), findsOneWidget);
    expect(find.text('KALLAX Shelf unit'), findsOneWidget);
    expect(find.text('Couldn’t read Blocked'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-qty-up-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-qty-0')), findsOneWidget);
    expect(find.text('\$14.98 for 2 (6 pieces)'), findsOneWidget);
    // Skip the side table; keep the blocked link by its link only.
    final page = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('import-keep-2')),
      200,
      scrollable: page,
    );
    await tester.tap(find.byKey(const ValueKey('import-keep-2')));
    await tester.scrollUntilVisible(
      find.text('Add link only'),
      -200,
      scrollable: page,
    );
    await tester.tap(find.text('Add link only'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-add')));
    await tester.pumpAndSettle();
    final list = ShoppingList.of(store);
    expect(list.items.map((i) => i.name), [
      'Sculpey III® Polymer Clay, 2oz. White, Pack of 3',
      'KALLAX Shelf unit',
      'Blocked',
    ]);
    final clay = list.items.first;
    expect(clay.qty, 2);
    expect(clay.offer!.store, 'Amazon');
    expect(clay.offer!.image, 'https://www.michaels.com/img/sculpey.jpg');
    final o = list.optionOf(clay)!;
    expect(o.image, isNotEmpty);
    expect(o.prices.keys, containsAll(['michaels', 'amazon']));
    expect(o.prices.values, containsAll([8.99, 7.49]));
    expect(find.text('Amazon · \$14.98'), findsOneWidget);
    LinkFetch.get = (u) async => throw Exception('off');
  });

  testWidgets('Project Materials import from a link; options from a link', (
    tester,
  ) async {
    final store = await _store();
    _fakePages();
    final p = await store.addList('3D prints', kind: ListKind.project);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([
        const ProjectBlock(
          BlockKind.supplies,
          role: SupplyRole.materials,
          label: 'Filament',
        ),
      ]),
    );
    // Build 261: "3D prints" gets the 3D printing page; this test is
    // about supplies, so the page goes plain.
    await store.setPref('theme.${p.id}', 'none');
    final nav = await _app(tester, store);
    nav.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('supply-import-materials')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('supply-import-materials')));
    await tester.pumpAndSettle();
    expect(find.text('Import to Filament'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('import-links')),
      'https://www.amazon.com/dp/B0',
    );
    await tester.tap(find.byKey(const ValueKey('import-read')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-add')));
    await tester.pumpAndSettle();
    final list = ShoppingList.of(store);
    final s = list.supplies(p.id, SupplyRole.materials);
    expect(s.single.name, 'Hatchbox PLA 3D Printer Filament, 1.75mm, 1 kg');
    expect(s.single.offer!.price, 22.99);
    expect(s.single.sub, 'Filament');

    // More options for that item, from another link.
    await list.importOptions(
      s.single,
      parseProductPage(_og, Uri.parse('https://www.homedepot.com/p/9')),
    );
    expect(list.productOf(s.single).options, hasLength(2));
    LinkFetch.get = (u) async => throw Exception('off');
  });
}
