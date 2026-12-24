import 'dart:io';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/shopping.dart';
import 'package:calm_tasks/core/supplies.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/price_search.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

const _serp = {
  'shopping_results': [
    {
      'title': 'Fimo Soft Polymer Clay 57g White',
      'source': 'Amazon.com',
      'extracted_price': 2.49,
      'product_link': 'https://example.com/fimo',
      'thumbnail': 'https://example.com/fimo.jpg',
      'rating': 4.7,
    },
    {
      'title': 'Sculpey III Polymer Clay 2 oz White',
      'source': 'Michaels',
      'extracted_price': 2.99,
      'product_link': 'https://example.com/sculpey',
      'thumbnail': 'https://example.com/sculpey.jpg',
    },
    {
      'title': 'Crayola Air Dry Clay',
      'source': 'Walmart',
      'extracted_price': 1.97,
      'link': 'https://example.com/crayola',
    },
    {'no': 'title'},
  ],
};

void main() {
  test('labels, refs and top brands fit the project', () {
    expect(suggestLabel('Clay figures', SupplyRole.materials), 'Clay');
    expect(suggestLabel('3D printing', SupplyRole.materials), 'Filament');
    expect(suggestLabel('Office', SupplyRole.materials), isNull);
    expect(supplyRef(12, SupplyRole.tools), 'proj:12:tools');
    expect(parseSupplyRef('proj:12:tools'), (12, SupplyRole.tools));
    expect(parseSupplyRef('task:3'), isNull);
    expect(topBrands('white polymer clay').first, 'Sculpey');
    expect(topBrands('', label: 'Filament'), contains('Prusament'));
    expect(brandTopic('Sculpey polymer clay 2oz'), 'polymer clay');
    expect(brandTopic('', label: 'Clay'), 'polymer clay');
  });

  test('results: skipped brands gone, your brand and stores first', () {
    final offers = parseShoppingResults(_serp);
    expect(offers, hasLength(3));
    expect(offers.first.image, 'https://example.com/fimo.jpg');
    expect(offers[2].link, 'https://example.com/crayola');
    var prefs = const BrandPrefs();
    prefs = prefs.cycle('Sculpey'); // prefer
    prefs = prefs.cycle('Crayola').cycle('Crayola'); // skip
    expect(prefs.prefer, ['Sculpey']);
    expect(prefs.avoid, ['Crayola']);
    final ranked = rankOffers(offers, brands: prefs, myStores: ['Amazon']);
    expect(ranked.map((o) => o.store), ['Michaels', 'Amazon.com']);
    expect(
      rankOffers(offers, myStores: ['Walmart'], onlyMine: true).single.store,
      'Walmart',
    );
    expect(bestPrice(offers), 1.97);
    expect(BrandPrefs.fromJson(prefs.toJson()).avoid, ['Crayola']);
  });

  test('supplies are Shopping items under the project and field', () async {
    final store = await _store();
    final list = ShoppingList.of(store);
    final item = await list.addSupply(
      7,
      SupplyRole.materials,
      name: 'Sculpey III white',
      section: 'Clay figures',
      label: 'Clay',
      need: '2 lb',
      qty: 3,
      offer: const Offer(title: 'Sculpey', store: 'Michaels', price: 2.99),
    );
    expect(list.sections, contains('Clay figures'));
    final back = parseShopList(encodeShopList(list.items)).single;
    expect(back.sub, 'Clay');
    expect(back.need, '2 lb');
    expect(back.offer!.price, 2.99);
    expect(back.ref, 'proj:7:materials');
    // A plain add of the same name stays separate.
    await list.add('Sculpey III white');
    expect(list.items, hasLength(2));
    await list.relabel(
      7,
      SupplyRole.materials,
      section: 'Figures',
      label: 'Polymer clay',
    );
    final moved = list.supplies(7, SupplyRole.materials).single;
    expect(moved.id, item.id);
    expect((moved.section, moved.sub), ('Figures', 'Polymer clay'));
    await list.setBrands('polymer clay', const BrandPrefs(prefer: ['Sculpey']));
    expect(list.brandsFor('polymer clay').prefer, ['Sculpey']);
    expect(list.allBrands.keys, ['polymer clay']);
  });

  test('blocks keep the field and its name', () {
    const b = ProjectBlock(
      BlockKind.supplies,
      role: SupplyRole.tools,
      label: 'Sculpting tools',
    );
    final back = parseBlocks(encodeBlocks([b]))!.single;
    expect(back, b);
    expect(back.key, 'supplies:tools');
    final shown = resolveBlocks(
      [
        b,
        b,
        const ProjectBlock(BlockKind.supplies, role: SupplyRole.materials),
      ],
      sectionIds: const [],
      hasLooseTasks: false,
    );
    expect(shown, hasLength(2));
  });

  test('price search sends the words and key, and remembers', () async {
    final store = await _store();
    final seen = <Uri>[];
    final ps = PriceSearch(
      store,
      get: (u) async {
        // (The free account check doesn't count.)
        if (u.path == '/search.json') seen.add(u);
        return _serp;
      },
    );
    expect(await ps.search('clay'), isEmpty); // no key yet
    await ps.setKey(' abc ');
    expect((await ps.search('white clay')), hasLength(3));
    await ps.search('White clay');
    expect(seen, hasLength(1));
    expect(seen.single.host, 'serpapi.com');
    expect(seen.single.queryParameters['q'], 'white clay');
    expect(seen.single.queryParameters['api_key'], 'abc');
    final bad = PriceSearch(
      store,
      get: (_) async => {'error': 'Invalid API key.'},
    );
    expect(
      () => bad.search('x'),
      throwsA(isA<HttpException>().having((e) => e.message, 'm', '401')),
    );
  });

  testWidgets('add Materials named Clay, add an item, see it in Shopping', (
    tester,
  ) async {
    final store = await _store();
    final p = await store.addList('Clay figures', kind: ListKind.project);
    final nav = await _app(tester, store);
    nav.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Materials, tools, furniture, equipment'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Materials, tools, furniture, equipment'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('supply-role-materials')));
    await tester.pumpAndSettle();
    // Suggested from the project's name.
    expect(find.widgetWithText(TextField, 'Clay'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('supply-label-save')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('supply-add-materials')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byKey(const ValueKey('supply-add-materials')),
      'White Sculpey',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('White Sculpey'), findsOneWidget);

    // Amount and price.
    await tester.tap(find.text('White Sculpey'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('supply-need')), '2 lb');
    await tester.tap(find.byKey(const ValueKey('supply-qty-up')));
    await tester.enterText(find.byKey(const ValueKey('supply-price')), '3');
    await tester.tap(find.byKey(const ValueKey('supply-save')));
    await tester.pumpAndSettle();
    expect(find.text('Need 2 lb · ×2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('supply-total-materials')),
      findsOneWidget,
    );

    // In Shopping: project section, Clay subsection.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    nav.push(ShoppingScreen.route());
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-section-Project › Clay figures')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('shop-sub-Clay')), findsOneWidget);
    expect(find.text('White Sculpey'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('find page: brands to prefer, store chips, key banner', (
    tester,
  ) async {
    final store = await _store();
    final p = await store.addList('Clay figures', kind: ListKind.project);
    await store.setPref(
      'blocks.${p.id}',
      encodeBlocks([
        const ProjectBlock(
          BlockKind.supplies,
          role: SupplyRole.materials,
          label: 'Clay',
        ),
      ]),
    );
    final nav = await _app(tester, store);
    nav.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();
    // Build 251: the Clay panel sits above the supplies.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('supply-find-materials')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('supply-find-materials')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('serp-banner')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('brand-Sculpey')));
    await tester.pumpAndSettle();
    expect(ShoppingList.of(store).brandsFor('polymer clay').prefer, [
      'Sculpey',
    ]);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('supply-add-plain')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('offer-add-save')));
    await tester.pumpAndSettle();
    expect(
      ShoppingList.of(store).supplies(p.id, SupplyRole.materials),
      hasLength(1),
    );
    await tester.pump(const Duration(seconds: 5));
  });
}
