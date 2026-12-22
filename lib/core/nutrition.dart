import 'dart:convert';

/// Whether a goal is something to reach (protein) or stay under (sodium).
enum GoalKind { reach, limit }

class Nutrient {
  const Nutrient(
    this.key,
    this.label,
    this.unit,
    this.goal,
    this.kind, {
    this.group = 'Vitamins and minerals',
    this.off,
    this.offScale = 1,
    this.usda,
  });

  final String key;
  final String label;
  final String unit;

  /// Default daily goal (FDA daily values for a 2,000 kcal diet).
  final double goal;
  final GoalKind kind;
  final String group;

  /// Open Food Facts nutriment name (`<off>_100g`), its unit is grams
  /// unless [offScale] says otherwise.
  final String? off;
  final double offScale;

  /// USDA FoodData Central nutrient number.
  final String? usda;
}

const _mg = 1000.0, _ug = 1000000.0;

/// Everything the journal tracks, in display order.
const nutrients = <Nutrient>[
  Nutrient(
    'kcal',
    'Calories',
    'kcal',
    2000,
    GoalKind.limit,
    group: 'Main',
    off: 'energy-kcal',
    usda: '208',
  ),
  Nutrient(
    'protein',
    'Protein',
    'g',
    50,
    GoalKind.reach,
    group: 'Main',
    off: 'proteins',
    usda: '203',
  ),
  Nutrient(
    'carbs',
    'Carbs',
    'g',
    275,
    GoalKind.limit,
    group: 'Main',
    off: 'carbohydrates',
    usda: '205',
  ),
  Nutrient(
    'fat',
    'Fat',
    'g',
    78,
    GoalKind.limit,
    group: 'Main',
    off: 'fat',
    usda: '204',
  ),
  Nutrient(
    'fiber',
    'Fiber',
    'g',
    28,
    GoalKind.reach,
    group: 'Details',
    off: 'fiber',
    usda: '291',
  ),
  Nutrient(
    'sugar',
    'Sugar',
    'g',
    50,
    GoalKind.limit,
    group: 'Details',
    off: 'sugars',
    usda: '269',
  ),
  Nutrient(
    'added_sugar',
    'Added sugar',
    'g',
    50,
    GoalKind.limit,
    group: 'Details',
    off: 'added-sugars',
    usda: '539',
  ),
  Nutrient(
    'sat_fat',
    'Saturated fat',
    'g',
    20,
    GoalKind.limit,
    group: 'Details',
    off: 'saturated-fat',
    usda: '606',
  ),
  Nutrient(
    'trans_fat',
    'Trans fat',
    'g',
    2,
    GoalKind.limit,
    group: 'Details',
    off: 'trans-fat',
    usda: '605',
  ),
  Nutrient(
    'cholesterol',
    'Cholesterol',
    'mg',
    300,
    GoalKind.limit,
    group: 'Details',
    off: 'cholesterol',
    offScale: _mg,
    usda: '601',
  ),
  Nutrient(
    'sodium',
    'Sodium',
    'mg',
    2300,
    GoalKind.limit,
    group: 'Details',
    off: 'sodium',
    offScale: _mg,
    usda: '307',
  ),
  Nutrient(
    'potassium',
    'Potassium',
    'mg',
    4700,
    GoalKind.reach,
    off: 'potassium',
    offScale: _mg,
    usda: '306',
  ),
  Nutrient(
    'calcium',
    'Calcium',
    'mg',
    1300,
    GoalKind.reach,
    off: 'calcium',
    offScale: _mg,
    usda: '301',
  ),
  Nutrient(
    'iron',
    'Iron',
    'mg',
    18,
    GoalKind.reach,
    off: 'iron',
    offScale: _mg,
    usda: '303',
  ),
  Nutrient(
    'magnesium',
    'Magnesium',
    'mg',
    420,
    GoalKind.reach,
    off: 'magnesium',
    offScale: _mg,
    usda: '304',
  ),
  Nutrient(
    'zinc',
    'Zinc',
    'mg',
    11,
    GoalKind.reach,
    off: 'zinc',
    offScale: _mg,
    usda: '309',
  ),
  Nutrient(
    'phosphorus',
    'Phosphorus',
    'mg',
    1250,
    GoalKind.reach,
    off: 'phosphorus',
    offScale: _mg,
    usda: '305',
  ),
  Nutrient(
    'vit_a',
    'Vitamin A',
    'µg',
    900,
    GoalKind.reach,
    off: 'vitamin-a',
    offScale: _ug,
    usda: '320',
  ),
  Nutrient(
    'vit_c',
    'Vitamin C',
    'mg',
    90,
    GoalKind.reach,
    off: 'vitamin-c',
    offScale: _mg,
    usda: '401',
  ),
  Nutrient(
    'vit_d',
    'Vitamin D',
    'µg',
    20,
    GoalKind.reach,
    off: 'vitamin-d',
    offScale: _ug,
    usda: '328',
  ),
  Nutrient(
    'vit_e',
    'Vitamin E',
    'mg',
    15,
    GoalKind.reach,
    off: 'vitamin-e',
    offScale: _mg,
    usda: '323',
  ),
  Nutrient(
    'vit_k',
    'Vitamin K',
    'µg',
    120,
    GoalKind.reach,
    off: 'vitamin-k',
    offScale: _ug,
    usda: '430',
  ),
  Nutrient(
    'b1',
    'Thiamin (B1)',
    'mg',
    1.2,
    GoalKind.reach,
    off: 'vitamin-b1',
    offScale: _mg,
    usda: '404',
  ),
  Nutrient(
    'b2',
    'Riboflavin (B2)',
    'mg',
    1.3,
    GoalKind.reach,
    off: 'vitamin-b2',
    offScale: _mg,
    usda: '405',
  ),
  Nutrient(
    'b3',
    'Niacin (B3)',
    'mg',
    16,
    GoalKind.reach,
    off: 'vitamin-pp',
    offScale: _mg,
    usda: '406',
  ),
  Nutrient(
    'b6',
    'Vitamin B6',
    'mg',
    1.7,
    GoalKind.reach,
    off: 'vitamin-b6',
    offScale: _mg,
    usda: '415',
  ),
  Nutrient(
    'folate',
    'Folate',
    'µg',
    400,
    GoalKind.reach,
    off: 'vitamin-b9',
    offScale: _ug,
    usda: '435',
  ),
  Nutrient(
    'b12',
    'Vitamin B12',
    'µg',
    2.4,
    GoalKind.reach,
    off: 'vitamin-b12',
    offScale: _ug,
    usda: '418',
  ),
];

final nutrientByKey = {for (final n in nutrients) n.key: n};

/// Shown on the Today card and the home screen widget by default.
const defaultCardNutrients = ['protein', 'carbs', 'fat'];

/// Amounts by nutrient key.
typedef Amounts = Map<String, double>;

Amounts scaled(Amounts a, double by) => {
  for (final e in a.entries) e.key: e.value * by,
};

Amounts summed(Iterable<Amounts> all) {
  final out = <String, double>{};
  for (final a in all) {
    for (final e in a.entries) {
      out[e.key] = (out[e.key] ?? 0) + e.value;
    }
  }
  return out;
}

Amounts parseAmounts(Object? j) {
  if (j is String) {
    try {
      j = jsonDecode(j);
    } on FormatException {
      return {};
    }
  }
  if (j is! Map) return {};
  return {
    for (final e in j.entries)
      if (nutrientByKey.containsKey(e.key) &&
          e.value is num &&
          (e.value as num).isFinite &&
          e.value >= 0)
        e.key as String: (e.value as num).toDouble(),
  };
}

String encodeAmounts(Amounts a) => jsonEncode({
  for (final e in a.entries) e.key: double.parse(e.value.toStringAsFixed(3)),
});

String formatNutrient(double v) {
  if (v >= 100) {
    return v.round().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
  }
  if (v >= 10) return v.toStringAsFixed(0);
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(1);
}

enum FoodSource { custom, recipe, off, usda }

/// A food or recipe. [amounts] are for one serving ([servingLabel],
/// [servingGrams] grams when known).
class Food {
  const Food({
    this.id = 0,
    required this.name,
    this.brand = '',
    this.barcode,
    this.source = FoodSource.custom,
    this.sourceId,
    this.servingLabel = '1 serving',
    this.servingGrams,
    this.amounts = const {},
    this.favorite = false,
    this.recipeServings = 1,
    this.lastUsed,
  });

  final int id;
  final String name;
  final String brand;
  final String? barcode;
  final FoodSource source;
  final String? sourceId;
  final String servingLabel;
  final double? servingGrams;
  final Amounts amounts;
  final bool favorite;

  /// A recipe makes this many servings ([amounts] = one of them).
  final double recipeServings;
  final DateTime? lastUsed;

  bool get isRecipe => source == FoodSource.recipe;
  double get kcal => amounts['kcal'] ?? 0;

  /// "Cheerios · General Mills"
  String get fullName => brand.isEmpty ? name : '$name · $brand';

  Food copyWith({
    int? id,
    String? name,
    String? brand,
    String? servingLabel,
    double? servingGrams,
    bool clearGrams = false,
    Amounts? amounts,
    bool? favorite,
    double? recipeServings,
    DateTime? lastUsed,
  }) => Food(
    id: id ?? this.id,
    name: name ?? this.name,
    brand: brand ?? this.brand,
    barcode: barcode,
    source: source,
    sourceId: sourceId,
    servingLabel: servingLabel ?? this.servingLabel,
    servingGrams: clearGrams ? null : servingGrams ?? this.servingGrams,
    amounts: amounts ?? this.amounts,
    favorite: favorite ?? this.favorite,
    recipeServings: recipeServings ?? this.recipeServings,
    lastUsed: lastUsed ?? this.lastUsed,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'name': name,
    'brand': brand,
    'barcode': barcode,
    'source': source.name,
    'source_id': sourceId,
    'serving_label': servingLabel,
    'serving_grams': servingGrams,
    'nutrients': encodeAmounts(amounts),
    'favorite': favorite ? 1 : 0,
    'recipe_servings': recipeServings,
    'last_used': lastUsed?.millisecondsSinceEpoch,
  };

  static Food fromRow(Map<String, Object?> r) => Food(
    id: r['id']! as int,
    name: r['name']! as String,
    brand: r['brand'] as String? ?? '',
    barcode: r['barcode'] as String?,
    source:
        FoodSource.values.where((s) => s.name == r['source']).firstOrNull ??
        FoodSource.custom,
    sourceId: r['source_id'] as String?,
    servingLabel: r['serving_label'] as String? ?? '1 serving',
    servingGrams: (r['serving_grams'] as num?)?.toDouble(),
    amounts: parseAmounts(r['nutrients']),
    favorite: r['favorite'] == 1,
    recipeServings: (r['recipe_servings'] as num?)?.toDouble() ?? 1,
    lastUsed: r['last_used'] is int
        ? DateTime.fromMillisecondsSinceEpoch(r['last_used']! as int)
        : null,
  );
}

enum Meal { breakfast, lunch, dinner, snacks }

String mealLabel(Meal m) => switch (m) {
  Meal.breakfast => 'Breakfast',
  Meal.lunch => 'Lunch',
  Meal.dinner => 'Dinner',
  Meal.snacks => 'Snacks',
};

/// The meal for the time of day.
Meal mealAt(DateTime t) => t.hour < 11
    ? Meal.breakfast
    : t.hour < 15
    ? Meal.lunch
    : t.hour < 21
    ? Meal.dinner
    : Meal.snacks;

/// One thing eaten. Name and amounts are copied when logged, so editing
/// or deleting the food later doesn't change past days.
class FoodEntry {
  const FoodEntry({
    this.id = 0,
    required this.day,
    required this.meal,
    this.foodId,
    required this.name,
    required this.servings,
    required this.servingLabel,
    required this.perServing,
    required this.createdAt,
  });

  final int id;

  /// yyyy-MM-dd
  final String day;
  final Meal meal;
  final int? foodId;
  final String name;
  final double servings;
  final String servingLabel;
  final Amounts perServing;
  final DateTime createdAt;

  Amounts get amounts => scaled(perServing, servings);
  double get kcal => (perServing['kcal'] ?? 0) * servings;

  FoodEntry copyWith({int? id, double? servings, Meal? meal}) => FoodEntry(
    id: id ?? this.id,
    day: day,
    meal: meal ?? this.meal,
    foodId: foodId,
    name: name,
    servings: servings ?? this.servings,
    servingLabel: servingLabel,
    perServing: perServing,
    createdAt: createdAt,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'day': day,
    'meal': meal.index,
    'food_id': foodId,
    'name': name,
    'servings': servings,
    'serving_label': servingLabel,
    'nutrients': encodeAmounts(perServing),
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  static FoodEntry fromRow(Map<String, Object?> r) => FoodEntry(
    id: r['id']! as int,
    day: r['day']! as String,
    meal: Meal.values[((r['meal'] as int?) ?? 3).clamp(0, 3)],
    foodId: r['food_id'] as int?,
    name: r['name']! as String,
    servings: (r['servings'] as num?)?.toDouble() ?? 1,
    servingLabel: r['serving_label'] as String? ?? '',
    perServing: parseAmounts(r['nutrients']),
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      r['created_at'] as int? ?? 0,
    ),
  );
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "2 × 1 cup (240 g)" style for a logged amount.
String servingsText(double servings, String label) {
  final n = servings == servings.roundToDouble()
      ? servings.toStringAsFixed(0)
      : servings
            .toStringAsFixed(servings * 4 == (servings * 4).round() ? 2 : 1)
            .replaceFirst(RegExp(r'0$'), '');
  return servings == 1 ? label : '$n × $label';
}

/// A recipe's ingredient.
class RecipeItem {
  const RecipeItem(this.food, this.servings);
  final Food food;
  final double servings;
}

/// One serving of a recipe from its ingredients.
Amounts recipePerServing(List<RecipeItem> items, double makes) {
  final total = summed([
    for (final i in items) scaled(i.food.amounts, i.servings),
  ]);
  return scaled(total, 1 / (makes <= 0 ? 1 : makes));
}

// ---------------------------------------------------------------- lookup

const offFields =
    'code,product_name,product_name_en,brands,serving_size,serving_quantity,nutriments';

Uri offSearchUri(String q) =>
    Uri.https('world.openfoodfacts.org', '/cgi/search.pl', {
      'search_terms': q,
      'search_simple': '1',
      'action': 'process',
      'json': '1',
      'page_size': '20',
      'fields': offFields,
    });

Uri offBarcodeUri(String code) => Uri.https(
  'world.openfoodfacts.org',
  '/api/v2/product/${Uri.encodeComponent(code)}',
  {'fields': offFields},
);

/// One Open Food Facts product, or null if it has no calories at all.
Food? foodFromOff(Map<String, Object?> p) {
  final n = p['nutriments'];
  if (n is! Map) return null;
  final name = '${p['product_name_en'] ?? ''}'.trim().isNotEmpty
      ? '${p['product_name_en']}'.trim()
      : '${p['product_name'] ?? ''}'.trim();
  if (name.isEmpty) return null;
  final grams = (p['serving_quantity'] is num)
      ? (p['serving_quantity'] as num).toDouble()
      : double.tryParse('${p['serving_quantity'] ?? ''}');
  final hasServing = grams != null && grams > 0;
  final factor = hasServing ? grams / 100 : 1.0;
  final amounts = <String, double>{};
  for (final nu in nutrients) {
    if (nu.off == null) continue;
    final v = n['${nu.off}_100g'];
    final d = v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    if (d == null || !d.isFinite || d < 0) continue;
    amounts[nu.key] = d * nu.offScale * factor;
  }
  if (!amounts.containsKey('kcal')) {
    final kj = n['energy_100g'] ?? n['energy-kj_100g'];
    if (kj is num) amounts['kcal'] = kj / 4.184 * factor;
  }
  if (!amounts.containsKey('kcal')) return null;
  final brand = '${p['brands'] ?? ''}'.split(',').first.trim();
  final label = '${p['serving_size'] ?? ''}'.trim();
  return Food(
    name: name,
    brand: brand,
    barcode: '${p['code'] ?? ''}'.isEmpty ? null : '${p['code']}',
    source: FoodSource.off,
    sourceId: '${p['code'] ?? ''}',
    servingLabel: hasServing
        ? (label.isEmpty ? '${formatNutrient(grams)} g' : label)
        : '100 g',
    servingGrams: hasServing ? grams : 100,
    amounts: amounts,
  );
}

List<Food> parseOffSearch(String body) {
  final j = jsonDecode(body);
  final list = j is Map ? j['products'] : null;
  if (list is! List) return [];
  return [
    for (final p in list)
      if (p is Map<String, Object?>) ?foodFromOff(p),
  ];
}

Food? parseOffProduct(String body) {
  final j = jsonDecode(body);
  if (j is! Map || j['status'] != 1 || j['product'] is! Map) return null;
  return foodFromOff((j['product'] as Map).cast<String, Object?>());
}

Uri usdaSearchUri(String q, String key) =>
    Uri.https('api.nal.usda.gov', '/fdc/v1/foods/search', {
      'query': q,
      'pageSize': '20',
      'dataType': 'Foundation,SR Legacy,Survey (FNDDS),Branded',
      'api_key': key,
    });

Food? foodFromUsda(Map<String, Object?> f) {
  final name = '${f['description'] ?? ''}'.trim();
  final list = f['foodNutrients'];
  if (name.isEmpty || list is! List) return null;
  final byNumber = {
    for (final n in nutrients)
      if (n.usda != null) n.usda!: n,
  };
  final per100 = <String, double>{};
  for (final e in list) {
    if (e is! Map) continue;
    final num0 = '${e['nutrientNumber'] ?? ''}';
    final nu = byNumber[num0];
    final v = e['value'];
    if (nu == null || v is! num || v < 0) continue;
    var d = v.toDouble();
    final unit = '${e['unitName'] ?? ''}'.toUpperCase();
    // Energy can come as kJ; vitamin A as IU (skip, can't convert well).
    if (nu.key == 'kcal' && unit == 'KJ') {
      if (per100.containsKey('kcal')) continue;
      d /= 4.184;
    } else if (unit == 'IU') {
      continue;
    }
    per100[nu.key] = d;
  }
  if (!per100.containsKey('kcal')) return null;
  final size = f['servingSize'];
  final unit = '${f['servingSizeUnit'] ?? ''}'.toLowerCase();
  final grams = size is num && (unit == 'g' || unit == 'grm' || unit == 'ml')
      ? size.toDouble()
      : null;
  final household = '${f['householdServingFullText'] ?? ''}'.trim();
  final factor = grams != null && grams > 0 ? grams / 100 : 1.0;
  return Food(
    name: _titleCase(name),
    brand: '${f['brandName'] ?? f['brandOwner'] ?? ''}'.trim(),
    barcode: f['gtinUpc'] is String ? f['gtinUpc'] as String : null,
    source: FoodSource.usda,
    sourceId: '${f['fdcId'] ?? ''}',
    servingLabel: grams != null && grams > 0
        ? (household.isEmpty
              ? '${formatNutrient(grams)} ${unit == 'ml' ? 'ml' : 'g'}'
              : '$household (${formatNutrient(grams)} g)')
        : '100 g',
    servingGrams: grams != null && grams > 0 ? grams : 100,
    amounts: scaled(per100, factor),
  );
}

List<Food> parseUsdaSearch(String body) {
  final j = jsonDecode(body);
  final list = j is Map ? j['foods'] : null;
  if (list is! List) return [];
  return [
    for (final f in list)
      if (f is Map<String, Object?>) ?foodFromUsda(f),
  ];
}

/// USDA names are often SHOUTED.
String _titleCase(String s) {
  if (s != s.toUpperCase()) return s;
  return s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

/// Per-gram amounts, to change a serving to any number of grams.
Amounts? perGram(Food f) {
  final g = f.servingGrams;
  if (g == null || g <= 0) return null;
  return scaled(f.amounts, 1 / g);
}
