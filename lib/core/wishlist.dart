library;

/// Wishlist price comparison (build 265). Prices come from CheapShark,
/// which follows Steam, GOG, Epic, Humble, Fanatical, Green Man Gaming,
/// GamesPlanet, WinGameStore and other official key stores. Pure Dart.

class Deal {
  const Deal({
    required this.store,
    required this.price,
    required this.retail,
    this.dealId = '',
  });
  final String store;
  final double price;
  final double retail;
  final String dealId;

  int get savings =>
      retail <= 0 ? 0 : (100 - price / retail * 100).round().clamp(0, 100);

  /// Opens the store page through CheapShark's link.
  String get link => dealId.isEmpty
      ? ''
      : 'https://www.cheapshark.com/redirect?dealID=${Uri.encodeQueryComponent(dealId)}';

  Map<String, Object?> toJson() => {
    's': store,
    'p': price,
    'r': retail,
    if (dealId.isNotEmpty) 'id': dealId,
  };

  static Deal? fromJson(Object? j) {
    if (j is! Map || j['s'] is! String || j['p'] is! num) return null;
    return Deal(
      store: j['s'] as String,
      price: (j['p'] as num).toDouble(),
      retail: (j['r'] as num?)?.toDouble() ?? 0,
      dealId: j['id'] is String ? j['id'] as String : '',
    );
  }
}

class WishItem {
  const WishItem({
    required this.id,
    required this.title,
    this.dealsId = '',
    this.steamAppId = '',
    this.target = 0,
    this.deals = const [],
    this.lowest = 0,
    this.checked,
    this.notified = 0,
  });

  final String id;
  final String title;

  /// CheapShark's game id ('' until found).
  final String dealsId;
  final String steamAppId;

  /// Tell me when it's this or less (0 = any sale).
  final double target;

  /// Cheapest first.
  final List<Deal> deals;

  /// Lowest price ever seen anywhere.
  final double lowest;
  final DateTime? checked;

  /// The price we last told you about (so each drop notifies once).
  final double notified;

  Deal? get best => deals.isEmpty ? null : deals.first;

  /// Worth a notification: at or under your price, or on sale when you
  /// didn't set one, and cheaper than what we last told you.
  bool get alert {
    final b = best;
    if (b == null) return false;
    final hit = target > 0 ? b.price <= target : b.savings >= 1;
    return hit && (notified == 0 || b.price < notified);
  }

  WishItem copyWith({
    String? title,
    String? dealsId,
    String? steamAppId,
    double? target,
    List<Deal>? deals,
    double? lowest,
    DateTime? checked,
    double? notified,
  }) => WishItem(
    id: id,
    title: title ?? this.title,
    dealsId: dealsId ?? this.dealsId,
    steamAppId: steamAppId ?? this.steamAppId,
    target: target ?? this.target,
    deals: deals ?? this.deals,
    lowest: lowest ?? this.lowest,
    checked: checked ?? this.checked,
    notified: notified ?? this.notified,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    't': title,
    if (dealsId.isNotEmpty) 'cs': dealsId,
    if (steamAppId.isNotEmpty) 'sa': steamAppId,
    if (target != 0) 'tg': target,
    if (deals.isNotEmpty) 'd': [for (final d in deals) d.toJson()],
    if (lowest != 0) 'lo': lowest,
    if (checked != null) 'ck': checked!.toIso8601String(),
    if (notified != 0) 'n': notified,
  };

  static WishItem? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['t'] is! String) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    double n(String k) => (j[k] as num?)?.toDouble() ?? 0;
    return WishItem(
      id: j['id'] as String,
      title: j['t'] as String,
      dealsId: s('cs'),
      steamAppId: s('sa'),
      target: n('tg'),
      deals: [for (final x in (j['d'] as List?) ?? const []) ?Deal.fromJson(x)],
      lowest: n('lo'),
      checked: DateTime.tryParse(s('ck')),
      notified: n('n'),
    );
  }
}

double _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// CheapShark `/stores`: storeID → name (active stores only).
Map<String, String> parseStores(Object? j) => {
  if (j is List)
    for (final s in j)
      if (s is Map &&
          s['storeID'] != null &&
          s['storeName'] is String &&
          '${s['isActive'] ?? 1}' != '0')
        '${s['storeID']}': s['storeName'] as String,
};

/// CheapShark `/games?title=` or `?steamAppID=`: (gameID, title, steamAppID).
List<({String id, String title, String steamAppId, double cheapest})>
parseGameSearch(Object? j) => [
  if (j is List)
    for (final g in j)
      if (g is Map && g['gameID'] != null && g['external'] is String)
        (
          id: '${g['gameID']}',
          title: g['external'] as String,
          steamAppId: g['steamAppID'] == null ? '' : '${g['steamAppID']}',
          cheapest: _num(g['cheapest']),
        ),
];

/// CheapShark `/games?id=`: every store's deal (cheapest first) and the
/// lowest price ever. Unknown stores keep their number.
({List<Deal> deals, double lowest, String title, String steamAppId})
parseGameDeals(Object? j, Map<String, String> stores) {
  if (j is! Map) {
    return (deals: const [], lowest: 0, title: '', steamAppId: '');
  }
  final info = j['info'] is Map ? j['info'] as Map : const {};
  final ever = j['cheapestPriceEver'] is Map
      ? j['cheapestPriceEver'] as Map
      : const {};
  final byStore = <String, Deal>{};
  for (final d in (j['deals'] as List?) ?? const []) {
    if (d is! Map) continue;
    final id = '${d['storeID']}';
    final deal = Deal(
      store: stores[id] ?? 'Store $id',
      price: _num(d['price']),
      retail: _num(d['retailPrice']),
      dealId: d['dealID'] is String ? d['dealID'] as String : '',
    );
    final had = byStore[deal.store];
    if (had == null || deal.price < had.price) byStore[deal.store] = deal;
  }
  final deals = byStore.values.toList()
    ..sort((a, b) => a.price.compareTo(b.price));
  return (
    deals: deals,
    lowest: _num(ever['price']),
    title: info['title'] is String ? info['title'] as String : '',
    steamAppId: info['steamAppID'] == null ? '' : '${info['steamAppID']}',
  );
}

/// Steam `IWishlistService/GetWishlist`: app ids, your priority order.
List<String> parseSteamWishlist(Object? j) {
  final r = j is Map ? j['response'] : null;
  final items = r is Map && r['items'] is List ? r['items'] as List : const [];
  final list = [
    for (final i in items)
      if (i is Map && i['appid'] != null) i,
  ]..sort((a, b) => _num(a['priority']).compareTo(_num(b['priority'])));
  return [for (final i in list) '${i['appid']}'];
}

/// A SteamID64 from what you pasted: the number itself or a
/// `steamcommunity.com/profiles/…` link (custom /id/ names need lookup).
String? steamId64(String input) {
  final m = RegExp(r'(7656119\d{10})').firstMatch(input.trim());
  return m?.group(1);
}

String money(double v) => '\$${v.toStringAsFixed(2)}';
