import 'dart:convert';

/// A store you shop at: its name, colors and how to search it. Built-in
/// ones know their site's search link; your own use a web search limited
/// to the store's site (or a search link you give, with {q}).
class StoreDef {
  const StoreDef({
    required this.id,
    required this.name,
    this.site = '',
    this.search = '',
    this.color = 0xFF5E7C8C,
    this.kind = 'retail',
  });

  final String id;
  final String name;

  /// The store's website, "michaels.com".
  final String site;

  /// Search link with {q} for the words.
  final String search;
  final int color;

  /// 'grocery' or 'retail'.
  final String kind;

  bool get custom => !storePresets.any((p) => p.id == id);

  /// Where to look for [q] at this store.
  Uri searchUri(String q) {
    final enc = Uri.encodeQueryComponent(q.trim());
    if (search.contains('{q}')) {
      final u = Uri.tryParse(search.replaceAll('{q}', enc));
      if (u != null && u.hasScheme) return u;
    }
    final s = site.trim();
    return Uri.https('www.google.com', '/search', {
      'q': s.isEmpty ? '$name ${q.trim()}' : '${q.trim()} site:$s',
    });
  }

  /// Whether a pasted link is from this store.
  bool owns(Uri u) {
    final h = u.host.toLowerCase();
    final s = site.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    return s.isNotEmpty && (h == s || h.endsWith('.$s'));
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (site.isNotEmpty) 'site': site,
    if (search.isNotEmpty) 'search': search,
    'color': color,
    'kind': kind,
  };

  static StoreDef? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    return StoreDef(
      id: j['id'] as String,
      name: j['name'] as String,
      site: '${j['site'] ?? ''}',
      search: '${j['search'] ?? ''}',
      color: (j['color'] as num?)?.toInt() ?? 0xFF5E7C8C,
      kind: j['kind'] == 'grocery' ? 'grocery' : 'retail',
    );
  }
}

/// Stores the app knows. Search links are each store's own site search.
const storePresets = <StoreDef>[
  StoreDef(
    id: 'walmart',
    name: 'Walmart',
    site: 'walmart.com',
    search: 'https://www.walmart.com/search?q={q}',
    color: 0xFF0071DC,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'heb',
    name: 'H-E-B',
    site: 'heb.com',
    search: 'https://www.heb.com/search/?q={q}',
    color: 0xFFDC291E,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'target',
    name: 'Target',
    site: 'target.com',
    search: 'https://www.target.com/s?searchTerm={q}',
    color: 0xFFCC0000,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'bestbuy',
    name: 'Best Buy',
    site: 'bestbuy.com',
    search: 'https://www.bestbuy.com/site/searchpage.jsp?st={q}',
    color: 0xFF0046BE,
  ),
  StoreDef(
    id: 'amazon',
    name: 'Amazon',
    site: 'amazon.com',
    search: 'https://www.amazon.com/s?k={q}',
    color: 0xFFFF9900,
  ),
  StoreDef(
    id: 'michaels',
    name: 'Michaels',
    site: 'michaels.com',
    search: 'https://www.michaels.com/search?q={q}',
    color: 0xFFD52B1E,
  ),
  StoreDef(
    id: 'costco',
    name: 'Costco',
    site: 'costco.com',
    search: 'https://www.costco.com/CatalogSearch?keyword={q}',
    color: 0xFF005DAA,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'samsclub',
    name: "Sam's Club",
    site: 'samsclub.com',
    search: 'https://www.samsclub.com/s/{q}',
    color: 0xFF0067A0,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'kroger',
    name: 'Kroger',
    site: 'kroger.com',
    search: 'https://www.kroger.com/search?query={q}',
    color: 0xFF21409A,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'aldi',
    name: 'Aldi',
    site: 'aldi.us',
    search: 'https://www.aldi.us/results?q={q}',
    color: 0xFF00005F,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'wholefoods',
    name: 'Whole Foods',
    site: 'wholefoodsmarket.com',
    search: 'https://www.wholefoodsmarket.com/search?text={q}',
    color: 0xFF00674B,
    kind: 'grocery',
  ),
  StoreDef(
    id: 'homedepot',
    name: 'Home Depot',
    site: 'homedepot.com',
    search: 'https://www.homedepot.com/s/{q}',
    color: 0xFFF96302,
  ),
  StoreDef(
    id: 'lowes',
    name: "Lowe's",
    site: 'lowes.com',
    search: 'https://www.lowes.com/search?searchTerm={q}',
    color: 0xFF004990,
  ),
  StoreDef(
    id: 'hobbylobby',
    name: 'Hobby Lobby',
    site: 'hobbylobby.com',
    search: 'https://www.hobbylobby.com/search/?text={q}',
    color: 0xFFE87722,
  ),
  StoreDef(
    id: 'walgreens',
    name: 'Walgreens',
    site: 'walgreens.com',
    search: 'https://www.walgreens.com/search/results.jsp?Ntt={q}',
    color: 0xFFE31837,
  ),
  StoreDef(
    id: 'cvs',
    name: 'CVS',
    site: 'cvs.com',
    search: 'https://www.cvs.com/search?searchTerm={q}',
    color: 0xFFCC0000,
  ),
  StoreDef(
    id: 'ikea',
    name: 'IKEA',
    site: 'ikea.com',
    search: 'https://www.ikea.com/us/en/search/?q={q}',
    color: 0xFF0058A3,
  ),
  StoreDef(
    id: 'etsy',
    name: 'Etsy',
    site: 'etsy.com',
    search: 'https://www.etsy.com/search?q={q}',
    color: 0xFFF1641E,
  ),
];

/// The stores you start with: the ones you told me you use.
const defaultStoreIds = [
  'walmart',
  'heb',
  'target',
  'bestbuy',
  'amazon',
  'michaels',
];

/// Pref `shop_stores`: your stores, in your order. Preset ids or your own.
List<StoreDef> parseStores(String? raw) {
  if (raw == null || raw.isEmpty) {
    return [
      for (final id in defaultStoreIds)
        storePresets.firstWhere((p) => p.id == id),
    ];
  }
  try {
    final j = jsonDecode(raw);
    if (j is! List) return parseStores(null);
    return [
      for (final e in j)
        if (e is String)
          ?storePresets.where((p) => p.id == e).firstOrNull
        else
          ?StoreDef.fromJson(e),
    ];
  } on FormatException {
    return parseStores(null);
  }
}

String encodeStores(List<StoreDef> l) =>
    jsonEncode([for (final s in l) s.custom ? s.toJson() : s.id]);

/// A store from your website text: "michaels.com", "https://www.x.com/y".
String siteOf(String text) {
  var t = text.trim().toLowerCase();
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  return (u?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
}

/// The first web link in [text] (what a share or paste brings).
Uri? linkIn(String text) {
  final m = RegExp(r'https?://[^\s<>"]+').firstMatch(text);
  return m == null ? null : Uri.tryParse(m.group(0)!);
}

// ------------------------------------------------------------ usuals

/// How often you buy something, from the days you ticked it off: the
/// middle gap between buys (at least 2 days), or [every] if you set one.
/// Null until it's been bought twice.
int? buyEvery(List<int> days, {int? every}) {
  if (every != null && every > 0) return every;
  final d = days.toSet().toList()..sort();
  if (d.length < 2) return null;
  final gaps = [for (var i = 1; i < d.length; i++) d[i] - d[i - 1]]..sort();
  final mid = gaps[gaps.length ~/ 2];
  return mid < 2 ? 2 : mid;
}

/// Days until it's due again (0 or less: due).
int? dueIn(List<int> days, int today, {int? every}) {
  final e = buyEvery(days, every: every);
  if (e == null || days.isEmpty) return null;
  final last = days.reduce((a, b) => a > b ? a : b);
  return last + e - today;
}

/// Day number for [d] (days since 1970, local).
int dayNumber(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

// ------------------------------------------------------------ recipes

/// Ingredients a recipe page lists (schema.org Recipe JSON-LD, which most
/// recipe sites publish), and its name.
({String name, List<String> ingredients})? recipeFromHtml(String html) {
  final re = RegExp(
    r'<script[^>]*type=["'
    "'"
    r']application/ld\+json["'
    "'"
    r'][^>]*>([\s\S]*?)</script>',
    caseSensitive: false,
  );
  for (final m in re.allMatches(html)) {
    Object? j;
    try {
      j = jsonDecode(m.group(1)!.trim());
    } on FormatException {
      continue;
    }
    final r = _findRecipe(j);
    if (r != null) return r;
  }
  return null;
}

({String name, List<String> ingredients})? _findRecipe(Object? j) {
  if (j is List) {
    for (final e in j) {
      final r = _findRecipe(e);
      if (r != null) return r;
    }
  } else if (j is Map) {
    final t = j['@type'];
    final isRecipe = t == 'Recipe' || (t is List && t.contains('Recipe'));
    final ing = j['recipeIngredient'] ?? j['ingredients'];
    if (isRecipe && ing is List) {
      return (
        name: _clean('${j['name'] ?? 'Recipe'}'),
        ingredients: [
          for (final i in ing)
            if (_clean('$i').isNotEmpty) _clean('$i'),
        ],
      );
    }
    if (j['@graph'] != null) return _findRecipe(j['@graph']);
  }
  return null;
}

String _clean(String s) => s
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
