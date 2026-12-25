/// A project's shopping fields: Materials, Tools, Furniture, Equipment.
/// Each holds things to buy (shopping list items with ref
/// `proj:<listId>:<role>`), shows in Shopping under the project's section
/// with its own subsection, and can be filled from a price search.
/// Pure Dart.
library;

enum SupplyRole { materials, tools, furniture, equipment }

String roleLabel(SupplyRole r) => switch (r) {
  SupplyRole.materials => 'Materials',
  SupplyRole.tools => 'Tools',
  SupplyRole.furniture => 'Furniture',
  SupplyRole.equipment => 'Equipment',
};

/// "proj:12:materials"
String supplyRef(int listId, SupplyRole r) => 'proj:$listId:${r.name}';

/// (listId, role) from a ref; null for other items.
(int, SupplyRole)? parseSupplyRef(String? ref) {
  final m = RegExp(r'^proj:(\d+):(\w+)$').firstMatch(ref ?? '');
  if (m == null) return null;
  final r = SupplyRole.values.where((v) => v.name == m.group(2)).firstOrNull;
  return r == null ? null : (int.parse(m.group(1)!), r);
}

/// What the field could be called for this project ("Clay" for a clay
/// project, "Filament" for 3D printing); null if nothing fits.
String? suggestLabel(String project, SupplyRole r) {
  final p = project.toLowerCase();
  bool has(List<String> w) => w.any(p.contains);
  return switch (r) {
    SupplyRole.materials when has(['clay', 'pottery', 'ceramic']) => 'Clay',
    SupplyRole.materials when has(['3d', 'print']) => 'Filament',
    SupplyRole.materials when has(['knit', 'crochet', 'yarn']) => 'Yarn',
    SupplyRole.materials when has(['sew', 'quilt', 'fabric']) => 'Fabric',
    SupplyRole.materials when has(['paint', 'canvas', 'art']) => 'Paints',
    SupplyRole.materials when has(['resin', 'epoxy']) => 'Resin',
    SupplyRole.materials when has(['wood', 'carpent', 'build']) => 'Lumber',
    SupplyRole.materials when has(['candle', 'soap']) => 'Wax',
    SupplyRole.materials when has(['jewel', 'bead']) => 'Beads',
    SupplyRole.materials when has(['garden', 'plant']) => 'Soil & seeds',
    SupplyRole.materials when has(['electronic', 'arduino', 'robot']) =>
      'Parts',
    _ => null,
  };
}

/// Well-known brands for what you're looking for, so you can prefer or
/// skip them. By the words in the search (or the field's name).
const _brands = <List<String>, List<String>>{
  ['polymer clay', 'clay']: [
    'Sculpey',
    'Fimo',
    'Premo',
    'Cernit',
    'Kato Polyclay',
    'Amaco',
    'Crayola',
  ],
  ['filament', 'pla', 'petg']: [
    'Bambu Lab',
    'Polymaker',
    'Prusament',
    'Hatchbox',
    'Overture',
    'eSun',
    'Sunlu',
  ],
  ['3d printer', 'printer']: ['Bambu Lab', 'Prusa', 'Creality', 'Elegoo'],
  ['yarn']: ['Lion Brand', 'Red Heart', 'Bernat', 'Caron', 'Paintbox'],
  ['acrylic paint', 'paint']: [
    'Golden',
    'Liquitex',
    'Winsor & Newton',
    'Arteza',
    'Apple Barrel',
  ],
  ['resin', 'epoxy']: ['ArtResin', "Let's Resin", 'Pro Marine', 'TotalBoat'],
  ['fabric']: ['Robert Kaufman', 'Moda', 'Riley Blake', 'Kona'],
  ['wax', 'candle']: ['CandleScience', 'Golden Brands', 'Cargill'],
  ['kiln']: ['Skutt', 'Paragon', 'L&L', 'Jen-Ken'],
  ['pottery wheel', 'wheel']: ['Shimpo', 'Brent', 'Speedball', 'Skutt'],
  ['sewing machine']: ['Brother', 'Singer', 'Janome', 'Juki'],
  ['drill', 'saw', 'sander', 'power tool']: [
    'DeWalt',
    'Milwaukee',
    'Makita',
    'Ryobi',
    'Bosch',
  ],
  ['sculpting tool', 'clay tool', 'tool']: [
    'Kemper',
    'Sculpey',
    'Xiem',
    'Dolan',
    'Speedball',
  ],
  ['pasta machine']: ['Atlas', 'Sculpey', 'Imperia'],
  ['desk', 'table', 'chair', 'shelf', 'shelving', 'cabinet']: [
    'IKEA',
    'Sauder',
    'Seville Classics',
    'Husky',
    'Flash Furniture',
  ],
  ['lamp', 'light']: ['Ottlite', 'Daylight', 'BenQ', 'TaoTronics'],
};

/// Top brands for [query] (falls back to the field's [label]).
List<String> topBrands(String query, {String label = ''}) {
  for (final text in [query.toLowerCase(), label.toLowerCase()]) {
    if (text.trim().isEmpty) continue;
    for (final e in _brands.entries) {
      if (e.key.any(text.contains)) return e.value;
    }
  }
  return const [];
}

/// One way to buy it: a store's listing with its price and picture.
class Offer {
  const Offer({
    required this.title,
    this.store = '',
    this.price,
    this.link = '',
    this.image = '',
    this.rating,
  });

  final String title;

  /// "Michaels", "Amazon.com"…
  final String store;
  final double? price;
  final String link;
  final String image;
  final double? rating;

  Map<String, Object?> toJson() => {
    't': title,
    if (store.isNotEmpty) 's': store,
    'p': ?price,
    if (link.isNotEmpty) 'l': link,
    if (image.isNotEmpty) 'i': image,
    'r': ?rating,
  };

  static Offer? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    double? n(Object? v) => v is num ? v.toDouble() : null;
    String s(Object? v) => v is String ? v : '';
    return Offer(
      title: j['t'] as String,
      store: s(j['s']),
      price: n(j['p']),
      link: s(j['l']),
      image: s(j['i']),
      rating: n(j['r']),
    );
  }
}

/// Google Shopping results from SerpApi (`engine=google_shopping`):
/// `shopping_results[]` with title, source, extracted_price, link /
/// product_link, thumbnail, rating. Unknown shapes give nothing.
List<Offer> parseShoppingResults(Map<String, Object?> json) {
  final raw = json['shopping_results'];
  if (raw is! List) return const [];
  String s(Object? v) => v is String ? v : '';
  return [
    for (final r in raw)
      if (r is Map && r['title'] is String)
        Offer(
          title: (r['title'] as String).trim(),
          store: s(r['source']),
          price: r['extracted_price'] is num
              ? (r['extracted_price'] as num).toDouble()
              : null,
          link: s(r['product_link']).isNotEmpty
              ? s(r['product_link'])
              : s(r['link']),
          image: s(r['thumbnail']),
          rating: r['rating'] is num ? (r['rating'] as num).toDouble() : null,
        ),
  ];
}

/// The brand in a listing's title: one you know of, else null.
String? brandIn(String title, Iterable<String> known) {
  final t = title.toLowerCase();
  for (final b in known) {
    if (b.isNotEmpty && t.contains(b.toLowerCase())) return b;
  }
  return null;
}

/// Brands you prefer or skip, for one kind of thing ("clay").
class BrandPrefs {
  const BrandPrefs({this.prefer = const [], this.avoid = const []});
  final List<String> prefer;
  final List<String> avoid;

  bool get isEmpty => prefer.isEmpty && avoid.isEmpty;

  /// Tap cycles: no opinion → prefer → skip → no opinion.
  BrandPrefs cycle(String brand) {
    final p = [...prefer]..remove(brand);
    final a = [...avoid]..remove(brand);
    if (prefer.contains(brand)) {
      a.add(brand);
    } else if (!avoid.contains(brand)) {
      p.add(brand);
    }
    return BrandPrefs(prefer: p, avoid: a);
  }

  Map<String, Object?> toJson() => {
    if (prefer.isNotEmpty) 'p': prefer,
    if (avoid.isNotEmpty) 'a': avoid,
  };

  static BrandPrefs fromJson(Object? j) {
    List<String> l(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is String) x,
    ];
    return j is Map
        ? BrandPrefs(prefer: l(j['p']), avoid: l(j['a']))
        : const BrandPrefs();
  }
}

/// The topic brand preferences are kept under: the search's main words
/// ("Sculpey polymer clay 2oz" → "polymer clay"), or the field's name.
String brandTopic(String query, {String label = ''}) {
  final text = '$query $label'.toLowerCase();
  for (final e in _brands.entries) {
    for (final k in e.key) {
      if (text.contains(k)) return e.key.first;
    }
  }
  final l = label.trim().toLowerCase();
  return l.isNotEmpty ? l : query.trim().toLowerCase();
}

/// Results to show: skipped brands out, then your brands first, then
/// your stores, then cheapest. [onlyMine] keeps your stores only.
List<Offer> rankOffers(
  List<Offer> offers, {
  BrandPrefs brands = const BrandPrefs(),
  List<String> myStores = const [],
  bool onlyMine = false,
}) {
  bool mine(Offer o) =>
      myStores.any((s) => o.store.toLowerCase().contains(s.toLowerCase()));
  final kept = [
    for (final o in offers)
      if (brandIn(o.title, brands.avoid) == null && (!onlyMine || mine(o))) o,
  ];
  int score(Offer o) =>
      (brandIn(o.title, brands.prefer) != null ? 0 : 2) + (mine(o) ? 0 : 1);
  kept.sort((a, b) {
    final s = score(a).compareTo(score(b));
    if (s != 0) return s;
    return (a.price ?? double.infinity).compareTo(b.price ?? double.infinity);
  });
  return kept;
}

/// The lowest price among [offers], for the "Best price" tag.
double? bestPrice(List<Offer> offers) {
  double? best;
  for (final o in offers) {
    final p = o.price;
    if (p != null && (best == null || p < best)) best = p;
  }
  return best;
}

/// Build 330: the size in a listing's title, in ounces ("2 oz", "1 lb",
/// "57g", "1.75 oz."); null if none. Packs ("pack of 3", "3-pack") times.
double? ouncesIn(String title) {
  final t = title.toLowerCase();
  double? oz;
  final m = RegExp(r'(\d+(?:\.\d+)?)\s*(oz|ounces?|lbs?|pounds?|g|grams?|kg)\b')
      .firstMatch(t);
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  final u = m.group(2)!;
  oz = switch (u) {
    'oz' || 'ounce' || 'ounces' => n,
    'lb' || 'lbs' || 'pound' || 'pounds' => n * 16,
    'kg' => n * 35.274,
    _ => n / 28.3495,
  };
  final pack = RegExp(
    r'(?:pack of|set of)\s*(\d+)|(\d+)\s*-?\s*(?:pack|pk|ct|count)\b',
  ).firstMatch(t);
  final k = int.tryParse(pack?.group(1) ?? pack?.group(2) ?? '') ?? 1;
  return oz <= 0 ? null : oz * (k < 1 ? 1 : k);
}

/// "$1.75/oz", from a listing's real price and the size in its title.
String perOunce(Offer o) {
  final oz = ouncesIn(o.title);
  final p = o.price;
  if (oz == null || p == null || oz <= 0) return '';
  return '\$${(p / oz).toStringAsFixed(2)}/oz';
}
