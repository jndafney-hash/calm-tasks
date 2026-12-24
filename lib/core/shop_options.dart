import 'dart:convert';

import 'shopping.dart';

/// The two stores the shopping list compares.
enum ShopStore { heb, walmart }

String storeName(ShopStore s) => switch (s) {
  ShopStore.heb => 'H-E-B',
  ShopStore.walmart => 'Walmart',
};

/// One way to buy a thing ("Great Value 2% · Gallon"), with what it costs
/// and where it is in each store. Typed in by the user once: neither store
/// gives apps prices with aisles.
class ShopOption {
  const ShopOption({
    required this.id,
    this.brand = '',
    this.size = '',
    this.hebPrice,
    this.hebAisle = '',
    this.walmartPrice,
    this.walmartAisle = '',
    this.walmartId,
    this.links = const {},
    this.prices = const {},
    this.image = '',
    this.names = const {},
  });

  /// A picture of it (https), e.g. from an imported link.
  final String image;

  /// Names of stores that aren't in your stores (store id → name).
  final Map<String, String> names;

  /// Your exact product at each store (store id → link).
  final Map<String, String> links;

  /// Prices at your other stores (store id → price).
  final Map<String, double> prices;

  /// Its price at any store by id ('heb', 'walmart', 'target'…).
  double? priceAt(String storeId) => switch (storeId) {
    'heb' => hebPrice,
    'walmart' => walmartPrice,
    _ => prices[storeId],
  };

  /// The cheapest store with a price, and that price.
  (String, double)? get cheapest {
    final all = {'heb': ?hebPrice, 'walmart': ?walmartPrice, ...prices};
    if (all.isEmpty) return null;
    final e = all.entries.reduce((a, b) => b.value < a.value ? b : a);
    return (e.key, e.value);
  }

  ShopOption withLink(String storeId, String? url) => ShopOption(
    id: id,
    brand: brand,
    size: size,
    hebPrice: hebPrice,
    hebAisle: hebAisle,
    walmartPrice: walmartPrice,
    walmartAisle: walmartAisle,
    walmartId: walmartId,
    links: {
      for (final e in links.entries)
        if (e.key != storeId) e.key: e.value,
      if (url != null && url.isNotEmpty) storeId: url,
    },
    prices: prices,
    image: image,
    names: names,
  );

  ShopOption withPrice(String storeId, double? price) => ShopOption(
    id: id,
    brand: brand,
    size: size,
    hebPrice: storeId == 'heb' ? price : hebPrice,
    hebAisle: hebAisle,
    walmartPrice: storeId == 'walmart' ? price : walmartPrice,
    walmartAisle: walmartAisle,
    walmartId: walmartId,
    links: links,
    image: image,
    names: names,
    prices: {
      for (final e in prices.entries)
        if (e.key != storeId) e.key: e.value,
      if (price != null && storeId != 'heb' && storeId != 'walmart')
        storeId: price,
    },
  );

  final String id;
  final String brand;
  final String size;
  final double? hebPrice;
  final String hebAisle;
  final double? walmartPrice;
  final String walmartAisle;

  /// Walmart product, for the add-to-cart link.
  final String? walmartId;

  String get label {
    final parts = [brand.trim(), size.trim()].where((s) => s.isNotEmpty);
    return parts.isEmpty ? 'Option' : parts.join(' · ');
  }

  double? price(ShopStore s) => switch (s) {
    ShopStore.heb => hebPrice,
    ShopStore.walmart => walmartPrice,
  };

  String aisle(ShopStore s) => switch (s) {
    ShopStore.heb => hebAisle,
    ShopStore.walmart => walmartAisle,
  };

  /// The store where it's cheaper; null if a price is missing or equal.
  ShopStore? get cheaper {
    final h = hebPrice, w = walmartPrice;
    if (h == null || w == null || h == w) return null;
    return h < w ? ShopStore.heb : ShopStore.walmart;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    if (brand.isNotEmpty) 'brand': brand,
    if (size.isNotEmpty) 'size': size,
    'hp': ?hebPrice,
    if (hebAisle.isNotEmpty) 'ha': hebAisle,
    'wp': ?walmartPrice,
    if (walmartAisle.isNotEmpty) 'wa': walmartAisle,
    'w': ?walmartId,
    if (links.isNotEmpty) 'l': links,
    if (prices.isNotEmpty) 'p': prices,
    if (image.isNotEmpty) 'img': image,
    if (names.isNotEmpty) 'n': names,
  };

  static ShopOption? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    double? num_(Object? v) => v is num ? v.toDouble() : null;
    String str(Object? v) => v is String ? v : '';
    final w = j['w'];
    return ShopOption(
      id: j['id'] as String,
      brand: str(j['brand']),
      size: str(j['size']),
      hebPrice: num_(j['hp']),
      hebAisle: str(j['ha']),
      walmartPrice: num_(j['wp']),
      walmartAisle: str(j['wa']),
      walmartId: w is String && isWalmartId(w) ? w : null,
      links: {
        if (j['l'] is Map)
          for (final e in (j['l'] as Map).entries)
            if (e.value is String) '${e.key}': e.value as String,
      },
      prices: {
        if (j['p'] is Map)
          for (final e in (j['p'] as Map).entries)
            if (e.value is num) '${e.key}': (e.value as num).toDouble(),
      },
      image: str(j['img']),
      names: {
        if (j['n'] is Map)
          for (final e in (j['n'] as Map).entries)
            if (e.value is String) '${e.key}': e.value as String,
      },
    );
  }
}

/// Everything remembered about one product name ("milk"): its options and
/// the one picked last time.
class ShopProduct {
  const ShopProduct({this.options = const [], this.last});
  final List<ShopOption> options;
  final String? last;

  ShopOption? option(String? id) =>
      options.where((o) => o.id == id).firstOrNull;

  Map<String, Object?> toJson() => {
    'options': [for (final o in options) o.toJson()],
    'last': ?last,
  };

  static ShopProduct fromJson(Object? j) {
    if (j is! Map) return const ShopProduct();
    final o = j['options'];
    final last = j['last'];
    return ShopProduct(
      options: o is List ? [for (final e in o) ?ShopOption.fromJson(e)] : [],
      last: last is String ? last : null,
    );
  }
}

/// Pref `shop_options`: product name key → product.
Map<String, ShopProduct> parseProducts(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return {};
    return {
      for (final e in j.entries)
        if (e.key is String) e.key as String: ShopProduct.fromJson(e.value),
    };
  } on FormatException {
    return {};
  }
}

String encodeProducts(Map<String, ShopProduct> p) => jsonEncode({
  for (final e in p.entries)
    if (e.value.options.isNotEmpty) e.key: e.value.toJson(),
});

/// "$3.48"; "" for null.
String money(double? v) => v == null ? '' : '\$${v.toStringAsFixed(2)}';

/// "3.48", "\$3.48", " 3,48 " → 3.48; null if not a price.
double? parsePrice(String s) {
  final t = s.trim().replaceAll('\$', '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  return v == null || v < 0 ? null : v;
}

/// Sorts aisles the way you walk them: "2" < "10" < "A3" < "A12"; no
/// aisle last.
int compareAisles(String a, String b) {
  if (a.isEmpty || b.isEmpty) {
    return a.isEmpty == b.isEmpty ? 0 : (a.isEmpty ? 1 : -1);
  }
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final pb = re.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]), nb = int.tryParse(pb[i]);
    final c = na != null && nb != null
        ? na.compareTo(nb)
        : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// What the open items cost at each store (only items with a price there)
/// and how many have one.
({double total, int priced}) storeTotal(
  Iterable<(ShopOption?, int)> items,
  ShopStore s,
) {
  var total = 0.0;
  var priced = 0;
  for (final (o, qty) in items) {
    final p = o?.price(s);
    if (p == null) continue;
    total += p * qty;
    priced++;
  }
  return (total: total, priced: priced);
}

/// Store sections in the order most stores are walked (H-E-B and Walmart
/// both put produce first and frozen near the end).
const storeSections = [
  'Produce',
  'Bakery',
  'Deli',
  'Meat & seafood',
  'Dairy & eggs',
  'Pantry',
  'Snacks',
  'Drinks',
  'Frozen',
  'Household',
  'Health & beauty',
  'Baby & pets',
];

const _sectionWords = <String, List<String>>{
  'Produce': [
    'apple',
    'banana',
    'lettuce',
    'spinach',
    'tomato',
    'onion',
    'potato',
    'avocado',
    'lime',
    'lemon',
    'berr',
    'grape',
    'carrot',
    'pepper',
    'cilantro',
    'garlic',
    'fruit',
    'veg',
    'celery',
    'cucumber',
    'broccoli',
    'orange',
    'mango',
    'herb',
    'salad',
    'kale',
    'jalape',
  ],
  'Bakery': [
    'bread',
    'bagel',
    'tortilla',
    'bun',
    'roll',
    'muffin',
    'croissant',
    'cake',
    'donut',
  ],
  'Deli': ['deli', 'sliced turkey', 'ham', 'salami', 'hummus', 'rotisserie'],
  'Meat & seafood': [
    'chicken',
    'beef',
    'pork',
    'steak',
    'ground',
    'bacon',
    'sausage',
    'fish',
    'salmon',
    'shrimp',
    'turkey',
    'tuna steak',
  ],
  'Dairy & eggs': [
    'milk',
    'cheese',
    'yogurt',
    'butter',
    'egg',
    'cream',
    'sour cream',
    'creamer',
  ],
  'Frozen': ['frozen', 'ice cream', 'pizza', 'waffle', 'popsicle'],
  'Drinks': [
    'water',
    'soda',
    'juice',
    'coffee',
    'tea',
    'beer',
    'wine',
    'sparkling',
    'gatorade',
    'drink',
  ],
  'Snacks': [
    'chip',
    'cracker',
    'cookie',
    'candy',
    'popcorn',
    'pretzel',
    'nuts',
    'granola bar',
    'snack',
  ],
  'Pantry': [
    'rice',
    'pasta',
    'bean',
    'flour',
    'sugar',
    'oil',
    'sauce',
    'cereal',
    'oat',
    'soup',
    'spice',
    'salt',
    'peanut butter',
    'can',
    'vinegar',
    'honey',
    'syrup',
    'salsa',
    'ketchup',
    'mustard',
    'mayo',
  ],
  'Household': [
    'paper towel',
    'toilet paper',
    'detergent',
    'soap',
    'trash',
    'bag',
    'foil',
    'wrap',
    'cleaner',
    'sponge',
    'battery',
    'bulb',
    'napkin',
  ],
  'Health & beauty': [
    'shampoo',
    'conditioner',
    'toothpaste',
    'toothbrush',
    'deodorant',
    'lotion',
    'vitamin',
    'medicine',
    'floss',
    'razor',
    'sunscreen',
    'tylenol',
    'advil',
    'bandage',
  ],
  'Baby & pets': ['diaper', 'wipes', 'formula', 'dog', 'cat', 'pet', 'litter'],
};

/// The store section an item most likely sits in, from its name ('' if
/// no idea). Used when no aisle is known.
String storeSectionOf(String name) {
  final n = name.toLowerCase();
  // Most specific first: "frozen pizza" is Frozen, "ice cream" not Dairy.
  for (final s in [
    'Frozen',
    'Household',
    'Health & beauty',
    'Baby & pets',
    'Snacks',
    'Drinks',
    'Deli',
    'Bakery',
    'Meat & seafood',
    'Dairy & eggs',
    'Produce',
    'Pantry',
  ]) {
    if (_sectionWords[s]!.any(n.contains)) return s;
  }
  return '';
}

/// Walking order for an item: its aisle if known, else its section.
int compareWalk(String aisleA, String nameA, String aisleB, String nameB) {
  if (aisleA.isNotEmpty && aisleB.isNotEmpty) {
    return compareAisles(aisleA, aisleB);
  }
  int rank(String a, String name) {
    if (a.isNotEmpty) return -1;
    final i = storeSections.indexOf(storeSectionOf(name));
    return i < 0 ? 99 : i;
  }

  final c = rank(aisleA, nameA).compareTo(rank(aisleB, nameB));
  return c != 0 ? c : compareAisles(aisleA, aisleB);
}
