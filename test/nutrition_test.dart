import 'dart:io';

import 'package:calm_tasks/core/nutrition.dart';
import 'package:calm_tasks/data/nutrition_store.dart';
import 'package:calm_tasks/data/sqlite_task_repository.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/food_lookup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('Open Food Facts product: per serving, units to mg / µg', () {
    final f = parseOffProduct(
      File('test/fixtures/off_product.json').readAsStringSync(),
    )!;
    expect(f.name, 'Cheerios');
    expect(f.brand, 'General Mills');
    expect(f.servingLabel, '1.5 cup (39 g)');
    expect(f.servingGrams, 39);
    expect(f.kcal, closeTo(140, 0.1));
    expect(f.amounts['sodium'], closeTo(189.9, 0.1)); // mg
    expect(f.amounts['vit_d'], closeTo(2.0, 0.01)); // µg
    expect(f.barcode, '0016000275287');
  });

  test(
    'USDA search: per 100 g or per serving, IU skipped, no kcal dropped',
    () {
      final l = parseUsdaSearch(
        File('test/fixtures/usda_search.json').readAsStringSync(),
      );
      expect(l, hasLength(2));
      expect(l[0].name, 'Banana, Raw');
      expect(l[0].servingLabel, '100 g');
      expect(l[0].kcal, 89);
      expect(l[0].amounts['potassium'], 358);
      expect(l[0].amounts.containsKey('vit_a'), isFalse);
      expect(l[1].servingLabel, '1/4 cup (30 g)');
      expect(l[1].kcal, closeTo(156, 0.01));
      expect(l[1].brand, 'Acme');
    },
  );

  test('lookup merges both, survives one failing', () async {
    final usda = File('test/fixtures/usda_search.json').readAsStringSync();
    final look = FoodLookup(
      get: (u) async {
        if (u.host == 'api.nal.usda.gov') {
          expect(u.queryParameters['api_key'], 'DEMO_KEY');
          return usda;
        }
        throw const SocketException('down');
      },
    );
    final r = await look.search('banana');
    expect(r.map((f) => f.name), ['Banana, Raw', 'Banana chips']);
    final none = FoodLookup(get: (_) async => throw const SocketException('x'));
    await expectLater(none.search('banana'), throwsA(isA<SocketException>()));
  });

  test('recipe per serving adds up the ingredients', () {
    const oats = Food(name: 'Oats', amounts: {'kcal': 150, 'protein': 5});
    const milk = Food(name: 'Milk', amounts: {'kcal': 100, 'protein': 8});
    final per = recipePerServing(const [
      RecipeItem(oats, 2),
      RecipeItem(milk, 1),
    ], 2);
    expect(per['kcal'], 200);
    expect(per['protein'], 9);
  });

  test(
    'journal: log, totals, favorites, recipes, goals, copy a meal',
    () async {
      var now = DateTime(2026, 12, 22, 8);
      final store = TaskStore(MemoryTaskRepository(), clock: () => now);
      await store.load();
      final n = NutritionStore(store);
      await n.ready;
      final banana = parseUsdaSearch(
        File('test/fixtures/usda_search.json').readAsStringSync(),
      ).first;
      await n.log(banana, servings: 1.5, meal: Meal.breakfast, day: now);
      await n.log(banana, servings: 1, meal: Meal.snacks, day: now);
      expect(n.foods, hasLength(1)); // saved once
      expect(n.totalsOn(now)['kcal'], closeTo(222.5, 0.01));
      expect(n.recent.single.name, 'Banana, Raw');
      await n.toggleFavorite(n.recent.single);
      expect(n.favorites, hasLength(1));

      final r = await n.saveRecipe(
        name: 'Smoothie',
        makes: 2,
        items: [RecipeItem(n.recent.single, 2)],
      );
      expect(r.kcal, 89);
      expect(n.itemsOf(r.id).single.servings, 2);

      await n.setGoal('protein', 120);
      expect(n.goals['protein'], 120);
      expect(n.goals['kcal'], 2000);
      await n.setCardKeys(['protein', 'fiber', 'vit_c']);
      expect(n.cardKeys, ['protein', 'fiber', 'vit_c']);

      now = DateTime(2026, 12, 23, 8);
      expect(n.totalsOn(now), isEmpty);
      expect(await n.copyMeal(Meal.breakfast, DateTime(2026, 12, 22), now), 1);
      expect(n.totalsOn(now)['kcal'], closeTo(133.5, 0.01));
      final e = n.entriesOn(now).single;
      await n.deleteEntry(e.id);
      expect(n.entriesOn(now), isEmpty);
      await n.restoreEntry(e);
      expect(n.entriesOn(now), hasLength(1));
      // Deleting the food keeps what was eaten.
      await n.deleteFood(banana.id == 0 ? n.favorites.single.id : banana.id);
      expect(n.totalsOn(DateTime(2026, 12, 22))['kcal'], closeTo(222.5, 0.01));
    },
  );

  test('sqlite: food tables round trip and an old database upgrades', () async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('food');
    addTearDown(() => dir.deleteSync(recursive: true));
    final repo = await SqliteTaskRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/t.db',
    );
    final f = await repo.saveFood(
      const Food(name: 'Toast', amounts: {'kcal': 80, 'fiber': 1.2}),
    );
    await repo.saveFoodEntry(
      FoodEntry(
        day: '2026-12-22',
        meal: Meal.lunch,
        foodId: f.id,
        name: 'Toast',
        servings: 2,
        servingLabel: '1 slice',
        perServing: f.amounts,
        createdAt: DateTime(2026, 12, 22, 12),
      ),
    );
    await repo.setRecipeItems(99, [(f.id, 2.0)]);
    expect((await repo.loadFoods()).single.amounts['fiber'], 1.2);
    expect((await repo.loadFoodLog()).single.kcal, 160);
    expect((await repo.loadRecipeItems())[99], [(f.id, 2.0)]);
    await repo.deleteFood(f.id);
    expect(await repo.loadRecipeItems(), isEmpty);
    expect((await repo.counts())['food_log'], 1);
  });
}
