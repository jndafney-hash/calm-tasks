import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/nutrition.dart';
import 'task_store.dart';

/// The food journal: foods, recipes, what was eaten. One per store
/// ([NutritionStore.of]); loads the first time it's needed.
///
/// Prefs: `nutri_goals` (JSON key → daily goal), `nutri_card` (nutrient
/// keys on the Today card and home screen widget), `usda_key`.
class NutritionStore extends ChangeNotifier {
  NutritionStore(this._store) {
    ready = _load();
  }

  static final _forStore = Expando<NutritionStore>();
  static NutritionStore of(TaskStore store) =>
      _forStore[store] ??= NutritionStore(store);

  final TaskStore _store;
  late final Future<void> ready;
  bool loaded = false;

  final foods = <int, Food>{};
  final _log = <int, FoodEntry>{};
  final _recipes = <int, List<(int, double)>>{};

  Future<void> _load() async {
    final repo = _store.repo;
    for (final f in await repo.loadFoods()) {
      foods[f.id] = f;
    }
    for (final e in await repo.loadFoodLog()) {
      _log[e.id] = e;
    }
    _recipes.addAll(await repo.loadRecipeItems());
    loaded = true;
    notifyListeners();
  }

  void _changed() {
    notifyListeners();
    unawaited(_store.onChanged?.call());
  }

  DateTime get now => _store.now;

  // ------------------------------------------------------------ the log

  List<FoodEntry> entriesOn(DateTime day) {
    final k = dayKey(day);
    return [
      for (final e in _log.values)
        if (e.day == k) e,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Amounts totalsOn(DateTime day) =>
      summed([for (final e in entriesOn(day)) e.amounts]);

  /// Days with anything logged (for "streak"-like hints and the history).
  Set<String> get loggedDays => {for (final e in _log.values) e.day};

  /// Logs [servings] of [food] (saving the food first if it came from a
  /// search, so it shows in Recent next time).
  Future<FoodEntry> log(
    Food food, {
    required double servings,
    required Meal meal,
    required DateTime day,
  }) async {
    final saved = await remember(food);
    final e = await _store.repo.saveFoodEntry(
      FoodEntry(
        day: dayKey(day),
        meal: meal,
        foodId: saved.id,
        name: saved.fullName,
        servings: servings,
        servingLabel: saved.servingLabel,
        perServing: saved.amounts,
        createdAt: now,
      ),
    );
    _log[e.id] = e;
    _changed();
    return e;
  }

  /// "Quick calories": an entry with no food behind it.
  Future<void> logQuick(
    String name,
    Amounts amounts, {
    required Meal meal,
    required DateTime day,
  }) async {
    final e = await _store.repo.saveFoodEntry(
      FoodEntry(
        day: dayKey(day),
        meal: meal,
        name: name.trim().isEmpty ? 'Quick add' : name.trim(),
        servings: 1,
        servingLabel: '',
        perServing: amounts,
        createdAt: now,
      ),
    );
    _log[e.id] = e;
    _changed();
  }

  Future<void> updateEntry(FoodEntry e) async {
    _log[e.id] = await _store.repo.saveFoodEntry(e);
    _changed();
  }

  Future<void> deleteEntry(int id) async {
    _log.remove(id);
    await _store.repo.deleteFoodEntry(id);
    _changed();
  }

  /// Undo for [deleteEntry].
  Future<void> restoreEntry(FoodEntry e) async {
    final saved = await _store.repo.saveFoodEntry(e.copyWith(id: 0));
    _log[saved.id] = saved;
    _changed();
  }

  /// Copies everything from one meal of [from] into [to].
  Future<int> copyMeal(Meal meal, DateTime from, DateTime to) async {
    final src = entriesOn(from).where((e) => e.meal == meal).toList();
    for (final e in src) {
      final saved = await _store.repo.saveFoodEntry(
        FoodEntry(
          day: dayKey(to),
          meal: meal,
          foodId: e.foodId,
          name: e.name,
          servings: e.servings,
          servingLabel: e.servingLabel,
          perServing: e.perServing,
          createdAt: now,
        ),
      );
      _log[saved.id] = saved;
    }
    if (src.isNotEmpty) _changed();
    return src.length;
  }

  // ----------------------------------------------------------- foods

  /// Saves a food from a search or scan (once; found again by its source
  /// id or barcode) and marks it used now.
  Future<Food> remember(Food f) async {
    var existing = f.id != 0 ? foods[f.id] : null;
    existing ??= foods.values.where((x) {
      if (f.sourceId != null &&
          f.sourceId!.isNotEmpty &&
          x.source == f.source &&
          x.sourceId == f.sourceId) {
        return true;
      }
      return f.barcode != null && x.barcode == f.barcode && !x.isRecipe;
    }).firstOrNull;
    final next = (existing ?? f).copyWith(lastUsed: now);
    final saved = await _store.repo.saveFood(next);
    foods[saved.id] = saved;
    return saved;
  }

  Future<Food> saveFood(Food f) async {
    final saved = await _store.repo.saveFood(f);
    foods[saved.id] = saved;
    _changed();
    return saved;
  }

  Future<void> toggleFavorite(Food f) async {
    final saved = await remember(f);
    await saveFood(saved.copyWith(favorite: !saved.favorite));
  }

  Future<void> deleteFood(int id) async {
    foods.remove(id);
    _recipes.remove(id);
    for (final l in _recipes.values) {
      l.removeWhere((i) => i.$1 == id);
    }
    await _store.repo.deleteFood(id);
    _changed();
  }

  Food? byBarcode(String code) =>
      foods.values.where((f) => f.barcode == code && !f.isRecipe).firstOrNull;

  List<Food> get recent {
    final l = [
      for (final f in foods.values)
        if (f.lastUsed != null) f,
    ]..sort((a, b) => b.lastUsed!.compareTo(a.lastUsed!));
    return l.take(40).toList();
  }

  List<Food> get favorites => [
    for (final f in foods.values)
      if (f.favorite) f,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<Food> get recipes => [
    for (final f in foods.values)
      if (f.isRecipe) f,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// Your own foods and recipes matching [q] (searched before online).
  List<Food> searchSaved(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return const [];
    return [
      for (final f in foods.values)
        if (f.fullName.toLowerCase().contains(t)) f,
    ]..sort(
      (a, b) =>
          (b.lastUsed ?? DateTime(0)).compareTo(a.lastUsed ?? DateTime(0)),
    );
  }

  // ---------------------------------------------------------- recipes

  List<RecipeItem> itemsOf(int recipeId) => [
    for (final (food, servings)
        in _recipes[recipeId] ?? const <(int, double)>[])
      if (foods[food] case final f?) RecipeItem(f, servings),
  ];

  /// Saves a recipe: its ingredients (saved as foods too) and one
  /// serving's nutrition, worked out from them.
  Future<Food> saveRecipe({
    int id = 0,
    required String name,
    required double makes,
    required List<RecipeItem> items,
  }) async {
    final saved = <RecipeItem>[
      for (final i in items) RecipeItem(await _keep(i.food), i.servings),
    ];
    final per = recipePerServing(saved, makes);
    final old = id == 0 ? null : foods[id];
    final recipe = await _store.repo.saveFood(
      Food(
        id: id,
        name: name.trim().isEmpty ? 'My recipe' : name.trim(),
        source: FoodSource.recipe,
        servingLabel: '1 serving',
        amounts: per,
        favorite: old?.favorite ?? false,
        recipeServings: makes,
        lastUsed: old?.lastUsed,
      ),
    );
    foods[recipe.id] = recipe;
    final list = [for (final i in saved) (i.food.id, i.servings)];
    await _store.repo.setRecipeItems(recipe.id, list);
    _recipes[recipe.id] = list;
    _changed();
    return recipe;
  }

  /// Saves an ingredient without marking it "used".
  Future<Food> _keep(Food f) async {
    if (f.id != 0 && foods.containsKey(f.id)) return foods[f.id]!;
    final existing = foods.values
        .where(
          (x) =>
              f.sourceId != null &&
              f.sourceId!.isNotEmpty &&
              x.source == f.source &&
              x.sourceId == f.sourceId,
        )
        .firstOrNull;
    if (existing != null) return existing;
    final saved = await _store.repo.saveFood(f);
    foods[saved.id] = saved;
    return saved;
  }

  // ------------------------------------------------------------ goals

  Map<String, double> get goals {
    final raw = _store.pref('nutri_goals');
    final out = {for (final n in nutrients) n.key: n.goal};
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = jsonDecode(raw);
        if (j is Map) {
          for (final e in j.entries) {
            if (out.containsKey(e.key) && e.value is num && e.value >= 0) {
              out[e.key as String] = (e.value as num).toDouble();
            }
          }
        }
      } on FormatException {
        // Defaults.
      }
    }
    return out;
  }

  Future<void> setGoal(String key, double value) async {
    final g = goals..[key] = value;
    final changed = {
      for (final e in g.entries)
        if (e.value != nutrientByKey[e.key]!.goal) e.key: e.value,
    };
    await _store.setPref('nutri_goals', jsonEncode(changed));
    _changed();
  }

  Future<void> resetGoals() async {
    await _store.setPref('nutri_goals', '');
    _changed();
  }

  /// Nutrients on the Today card and the widget (after calories).
  List<String> get cardKeys {
    final raw = _store.pref('nutri_card');
    if (raw == null) return defaultCardNutrients;
    return [
      for (final k in raw.split(','))
        if (nutrientByKey.containsKey(k) && k != 'kcal') k,
    ];
  }

  Future<void> setCardKeys(List<String> keys) async {
    await _store.setPref('nutri_card', keys.take(4).join(','));
    _changed();
  }

  /// Show the food card on Today (on once the journal is used).
  bool get onToday => _store.pref('nutri_today') != '0' && _log.isNotEmpty;

  Future<void> setOnToday(bool on) async {
    await _store.setPref('nutri_today', on ? '1' : '0');
    _changed();
  }

  String? get usdaKey {
    final k = _store.pref('usda_key');
    return k == null || k.isEmpty ? null : k;
  }

  Future<void> setUsdaKey(String? k) async {
    await _store.setPref('usda_key', k?.trim() ?? '');
    notifyListeners();
  }
}
