import 'package:calm_tasks/app.dart';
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
}
