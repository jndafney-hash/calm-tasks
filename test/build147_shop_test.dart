import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/shop_stores.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/recipe_fetch.dart';
import 'package:calm_tasks/ui/tools/shop_extras.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

var _now = DateTime(2026, 12, 23, 9);

Future<TaskStore> _store() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => _now.add(Duration(seconds: tick++)),
  );
  await store.load(seed: false);
  return store;
}

Future<void> _pump(WidgetTester tester, TaskStore store) async {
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
  final home = tester.element(find.byType(Scaffold).first);
  Navigator.of(home)
      .push(MaterialPageRoute<void>(builder: (_) => const ShoppingScreen()));
  await tester.pumpAndSettle();
}

const _page = '''<html><head>
<script type="application/ld+json">{"@context":"https://schema.org","@graph":[
 {"@type":"WebPage","name":"x"},
 {"@type":["Recipe"],"name":"Spinach Dip &amp; More",
  "recipeIngredient":["1 (10 oz) box frozen spinach","8 oz cream cheese","1 cup <b>sour cream</b>"]}
]}</script></head></html>''';

void main() {
  test('stores: yours by default, search links, owned links', () {
    final mine = parseStores(null);
    expect(mine.map((s) => s.name), [
      'Walmart',
      'H-E-B',
      'Target',
      'Best Buy',
      'Amazon',
      'Michaels',
    ]);
    final target = mine[2];
    expect(
      target.searchUri('laundry detergent').toString(),
      'https://www.target.com/s?searchTerm=laundry+detergent',
    );
    expect(target.owns(Uri.parse('https://www.target.com/p/x/-/A-1')), isTrue);
    expect(target.owns(Uri.parse('https://notarget.com/p')), isFalse);
    const own = StoreDef(id: 'my-1', name: 'Joe', site: 'joes.com');
    expect(
      own.searchUri('nails').toString(),
      'https://www.google.com/search?q=nails+site%3Ajoes.com',
    );
    final back = parseStores(encodeStores([mine[0], own]));
    expect(back.map((s) => s.name), ['Walmart', 'Joe']);
    expect(siteOf('https://www.Joes.com/shop'), 'joes.com');
  });

  test('how often you buy something', () {
    expect(buyEvery([100]), isNull);
    expect(buyEvery([100, 130, 160, 200]), 30);
    expect(buyEvery([100], every: 14), 14);
    expect(dueIn([100, 130], 150), 10);
    expect(dueIn([100, 130], 165), -5);
  });

  test('recipe ingredients from a page', () {
    final r = recipeFromHtml(_page)!;
    expect(r.name, 'Spinach Dip & More');
    expect(r.ingredients, [
      '1 (10 oz) box frozen spinach',
      '8 oz cream cheese',
      '1 cup sour cream',
    ]);
    expect(recipeFromHtml('<html>no recipe</html>'), isNull);
  });

  test('bought twice: shows as running low when due', () async {
    _now = DateTime(2026, 11, 1, 9);
    final store = await _store();
    final list = ShoppingList.of(store);
    await list.add('Towels');
    await list.toggle(list.items.single.id);
    await list.clearDone();
    _now = DateTime(2026, 11, 22, 9);
    await list.add('Towels');
    await list.toggle(list.items.single.id);
    await list.clearDone();
    expect(list.usuals.single.every, 21);
    expect(list.runningLow, isEmpty);
    _now = DateTime(2026, 12, 14, 9);
    expect(list.runningLow.single.name, 'Towels');
    await list.snooze('Towels');
    expect(list.runningLow, isEmpty);
    _now = DateTime(2026, 12, 23, 9);
  });

  test('a saved product link opens that product at its store', () async {
    final store = await _store();
    final list = ShoppingList.of(store);
    await list.add('Laundry detergent');
    var item = list.items.single;
    final target = list.storeById('target')!;
    expect(list.linkFor(item, target).host, 'www.target.com');
    final s = await list.saveLink(
      item,
      'Check this out https://www.target.com/p/tide-pods/-/A-123 shared',
    );
    expect(s?.id, 'target');
    item = list.items.single;
    expect(
      list.linkFor(item, target).toString(),
      'https://www.target.com/p/tide-pods/-/A-123',
    );
    // Next time it's added, the same product comes with it.
    await list.remove(item.id);
    await list.add('laundry detergent');
    expect(
      list.linkFor(list.items.single, target).toString(),
      'https://www.target.com/p/tide-pods/-/A-123',
    );
    expect(await list.saveLink(item, 'https://unknown.example/x'), isNull);
  });

  testWidgets('add a store, buy at it, add a recipe, add usuals', (
    tester,
  ) async {
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('calm_tasks/links'),
      (c) async {
        opened.add('${(c.arguments as Map)['uri']}');
        return true;
      },
    );
    fetchRecipe = (u) async => recipeFromHtml(_page);
    final store = await _store();
    final list = ShoppingList.of(store);
    await list.addUsual('Paper towels');
    await _pump(tester, store);

    // My stores › Add › Costco.
    await tester.tap(find.byKey(const ValueKey('shop-stores')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('store-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('store-preset-costco')));
    await tester.pumpAndSettle();
    expect(list.stores.last.name, 'Costco');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // From a recipe: untick one, add the rest to Grocery.
    await tester.tap(find.byKey(const ValueKey('shop-recipe')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('recipe-link')),
      'https://example.com/dip',
    );
    await tester.tap(find.byKey(const ValueKey('recipe-get')));
    await tester.pumpAndSettle();
    expect(find.text('Spinach Dip & More'), findsOneWidget);
    await tester.tap(find.text('8 oz cream cheese'));
    await tester.tap(find.byKey(const ValueKey('recipe-add')));
    await tester.pumpAndSettle();
    expect(list.items.map((i) => i.name), [
      '1 cup sour cream',
      '1 (10 oz) box frozen spinach',
    ]);
    expect(list.items.first.section, 'Grocery');
    expect(list.items.first.ref, 'recipe:Spinach Dip & More');

    // My usuals: tick one, Add.
    await tester.tap(find.byKey(const ValueKey('shop-usuals')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('usual-Paper towels')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('usuals-add')));
    await tester.pumpAndSettle();
    expect(list.items.map((i) => i.name), contains('Paper towels'));

    // Where to buy: Costco searches for it.
    await tester.tap(find.text('Paper towels'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('buy-at-costco')));
    await tester.tap(find.byKey(const ValueKey('buy-at-costco')));
    await tester.pumpAndSettle();
    expect(
      opened.last,
      'https://www.costco.com/CatalogSearch?keyword=Paper+towels',
    );
    expect(find.byType(WhereToBuy), findsOneWidget);
  });
}
