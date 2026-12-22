import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/shop_options.dart';
import 'package:calm_tasks/data/nutrition_store.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/tools/tools_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _app(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 22, 8),
  );
  await store.load(seed: true);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> _pill(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(
    find.text(label),
    120,
    scrollable: find.descendant(
      of: find.byType(ToolsBar),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('food journal: make a food, log it, Today card shows', (
    tester,
  ) async {
    final store = await _app(tester);
    await _pill(tester, 'Food journal');
    expect(find.text('2,000'), findsOneWidget); // kcal left

    await tester.tap(find.byTooltip('Add to Breakfast'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a food'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Oatmeal');
    await tester.enterText(find.widgetWithText(TextField, 'Calories'), '150');
    await tester.enterText(find.widgetWithText(TextField, 'Protein'), '5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // The food sheet: two servings.
    await tester.tap(find.widgetWithText(ChoiceChip, '2'));
    await tester.pumpAndSettle();
    expect(find.text('300 kcal'), findsOneWidget);
    await tester.tap(find.text('Add to Breakfast').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Oatmeal'), findsOneWidget);
    expect(find.text('1,700'), findsOneWidget);

    final n = NutritionStore.of(store);
    expect(n.totalsOn(store.now)['protein'], 10);
    // Back on Today the card shows.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Food · 300 kcal'), findsOneWidget);
    expect(find.text('1,700'), findsOneWidget);
  });

  testWidgets('shopping list: add, link by pasted link, tick off', (
    tester,
  ) async {
    final store = await _app(tester);
    await _pill(tester, 'Shopping');
    await tester.enterText(find.byType(TextField), '2 eggs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('eggs'), findsOneWidget);
    expect(find.text('×2'), findsOneWidget);
    await tester.tap(find.text('eggs'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Walmart product link'),
      'https://www.walmart.com/ip/Great-Value-Eggs/145051970',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Linked to Walmart item 145051970'), findsOneWidget);
    Navigator.of(tester.element(find.text('How many'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Send 1 to Walmart cart'), findsOneWidget);
    expect(ShoppingList.of(store).items.single.walmartId, '145051970');
  });

  testWidgets('packages: add one without a key', (tester) async {
    await _app(tester);
    await _pill(tester, 'Packages');
    expect(find.textContaining('free UPS and FedEx'), findsOneWidget);
    await tester.tap(find.text('Add a package'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tracking number'),
      '1Z999AA10123456784',
    );
    await tester.pumpAndSettle();
    expect(find.text('Looks like UPS'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'What is it? (optional)'),
      'Headphones',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Headphones'), findsOneWidget);
    expect(find.text('Waiting for news'), findsOneWidget);
  });

  testWidgets('shopping: options with H-E-B and Walmart prices and aisles', (
    tester,
  ) async {
    final store = await _app(tester);
    await _pill(tester, 'Shopping');
    await tester.enterText(find.byType(TextField), 'milk');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('milk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add an option'));
    await tester.pumpAndSettle();
    Future<void> type(String label, String v, [int i = 0]) =>
        tester.enterText(find.widgetWithText(TextField, label).at(i), v);
    await type('Brand', 'Great Value 2%');
    await type('Size', 'Gallon');
    await type('Price', '3.48');
    await type('Aisle', '12');
    await type('Price', '3.12', 1);
    await type('Aisle', 'A7', 1);
    await type(
      'Walmart product link (for the cart)',
      'https://www.walmart.com/ip/Great-Value-2-Milk/10450114',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final list = ShoppingList.of(store);
    final item = list.items.single;
    final o = list.optionOf(item)!;
    expect(o.label, 'Great Value 2% · Gallon');
    expect(o.cheaper, ShopStore.walmart);
    expect(item.walmartId, '10450114');
    Navigator.of(tester.element(find.text('How many'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Great Value 2% · Gallon'), findsOneWidget);
    expect(find.text('cheaper', findRichText: true), findsNothing);
    expect(find.textContaining('aisle A7', findRichText: true), findsOneWidget);
    expect(find.text('Send 1 to Walmart cart'), findsOneWidget);
    // Next time milk comes with the same option.
    await list.remove(item.id);
    await list.add('milk');
    expect(list.optionOf(list.items.single)?.label, 'Great Value 2% · Gallon');
    // At H-E-B: only its price and aisle.
    await tester.tap(find.text('At H-E-B'));
    await tester.pumpAndSettle();
    expect(find.textContaining('aisle 12', findRichText: true), findsOneWidget);
    expect(find.textContaining('aisle A7', findRichText: true), findsNothing);
  });

  test('aisles sort the way you walk them', () {
    final l = ['A12', '', '10', 'A3', '2', 'Dairy'];
    l.sort(compareAisles);
    expect(l, ['2', '10', 'A3', 'A12', 'Dairy', '']);
    expect(parsePrice(r'$3.48'), 3.48);
    expect(parsePrice('x'), isNull);
  });
}
