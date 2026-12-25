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
    this.link = '',
    this.platform = '',
    this.history = const [],
    this.release = '',
    this.releaseDay,
    this.calendarTask,
    this.art = '',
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

  /// Build 300: the store page you pasted or shared ('' if none).
  final String link;

  /// Where it's from: steam, gog, epic, xbox, playstation, nintendo,
  /// humble, other ('' = searched by name).
  final String platform;

  /// Best price over time (one point per day it changed), oldest first.
  final List<({DateTime at, double price})> history;

  /// Build 300: the store's release text ('Jan 5, 2027', 'Q2 2027',
  /// 'Coming soon'); '' = not known.
  final String release;

  /// A day you typed (wins over [release]).
  final DateTime? releaseDay;

  /// The Calendar task made for the release day.
  final int? calendarTask;

  /// Build 318: Steam's own picture address (newer games and DLC keep
  /// their art at addresses that can't be guessed from the app id).
  final String art;

  /// When it comes out, as well as it's known.
  Release? get releaseInfo => releaseDay != null
      ? Release(releaseDay!, exact: true, label: '')
      : parseRelease(release);

  bool get onSale => (best?.savings ?? 0) > 0;
  bool get atLowest =>
      best != null && lowest > 0 && best!.price <= lowest + 0.005;
  bool get hitTarget => best != null && target > 0 && best!.price <= target;

  /// The same price history with [price] added for [now] (same day =
  /// replaced; at most 60 points).
  List<({DateTime at, double price})> withPoint(DateTime now, double price) {
    final h = [...history];
    if (h.isNotEmpty) {
      final l = h.last;
      final sameDay =
          l.at.year == now.year &&
          l.at.month == now.month &&
          l.at.day == now.day;
      if (sameDay) {
        h.removeLast();
      } else if ((l.price - price).abs() < 0.005) {
        return h;
      }
    }
    h.add((at: now, price: price));
    return h.length > 60 ? h.sublist(h.length - 60) : h;
  }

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
    String? link,
    String? platform,
    List<({DateTime at, double price})>? history,
    String? release,
    DateTime? releaseDay,
    bool clearReleaseDay = false,
    int? calendarTask,
    bool clearCalendar = false,
    String? art,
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
    link: link ?? this.link,
    platform: platform ?? this.platform,
    history: history ?? this.history,
    release: release ?? this.release,
    releaseDay: clearReleaseDay ? null : releaseDay ?? this.releaseDay,
    calendarTask: clearCalendar ? null : calendarTask ?? this.calendarTask,
    art: art ?? this.art,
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
    if (link.isNotEmpty) 'l': link,
    if (platform.isNotEmpty) 'pf': platform,
    if (release.isNotEmpty) 'rl': release,
    if (releaseDay != null) 'rd': releaseDay!.toIso8601String(),
    if (calendarTask != null) 'ct': calendarTask,
    if (art.isNotEmpty) 'ar': art,
    if (history.isNotEmpty)
      'h': [
        for (final p in history) [p.at.toIso8601String(), p.price],
      ],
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
      link: s('l'),
      platform: s('pf'),
      release: s('rl'),
      releaseDay: DateTime.tryParse(s('rd')),
      calendarTask: j['ct'] is int ? j['ct'] as int : null,
      art: steamPicture(s('ar')),
      history: [
        for (final x in (j['h'] as List?) ?? const [])
          if (x is List &&
              x.length == 2 &&
              x[0] is String &&
              x[1] is num &&
              DateTime.tryParse(x[0] as String) != null)
            (
              at: DateTime.parse(x[0] as String),
              price: (x[1] as num).toDouble(),
            ),
      ],
    );
  }
}

/// How interesting a deal is right now (build 300): your price hit, the
/// lowest ever, how much off, how much you'd save. 0 = not on sale.
double dealScore(WishItem i) {
  final b = i.best;
  if (b == null || (b.savings <= 0 && !i.hitTarget)) return 0;
  var s = b.savings.toDouble();
  if (i.hitTarget) s += 60;
  if (i.atLowest) s += 40;
  // A big saving in dollars counts a little too.
  s += ((b.retail - b.price).clamp(0, 60)) / 3;
  // A fresh drop (price went down at the last check).
  if (i.history.length >= 2 &&
      i.history.last.price < i.history[i.history.length - 2].price) {
    s += 10;
  }
  return s;
}

/// The [n] most interesting deals, best first.
List<WishItem> topDeals(Iterable<WishItem> items, {int n = 10}) {
  final on = [
    for (final i in items)
      if (dealScore(i) > 0) i,
  ]..sort((a, b) => dealScore(b).compareTo(dealScore(a)));
  return on.take(n).toList();
}

/// A store page link you pasted or shared (build 300).
typedef StoreLink = ({
  String url,
  String platform,
  String steamAppId,
  String title,
});

const platformNames = {
  'steam': 'Steam',
  'gog': 'GOG',
  'epic': 'Epic',
  'xbox': 'Xbox',
  'playstation': 'PlayStation',
  'nintendo': 'Nintendo',
  'humble': 'Humble',
  'other': 'Link',
};

/// Your wishlist on each store's own site (for sharing games from it).
const platformWishlists = {
  'gog': 'https://www.gog.com/account/wishlist',
  'epic': 'https://store.epicgames.com/wishlist',
  'xbox': 'https://www.xbox.com/wishlist',
  'playstation': 'https://library.playstation.com/wishlist',
  'nintendo': 'https://www.nintendo.com/us/wish-list/',
  'humble': 'https://www.humblebundle.com/store/wishlist',
};

String _titleOfSlug(String slug) {
  final words = Uri.decodeComponent(slug)
      .replaceAll(RegExp(r'[_+]'), '-')
      .split('-')
      .where((w) => w.isNotEmpty)
      .toList();
  // Store suffixes and ids are not part of the name.
  const drop = {
    'switch',
    'pc',
    'ps4',
    'ps5',
    'xbox',
    'one',
    'series',
    'x',
    's',
  };
  while (words.isNotEmpty &&
      (drop.contains(words.last.toLowerCase()) ||
          RegExp(r'^[0-9a-z]{9,}$').hasMatch(words.last.toLowerCase()) &&
              RegExp(r'\d').hasMatch(words.last))) {
    words.removeLast();
  }
  return [
    for (final w in words)
      w.length <= 2 && RegExp(r'^[ivx]+$', caseSensitive: false).hasMatch(w)
          ? w.toUpperCase()
          : w[0].toUpperCase() + w.substring(1),
  ].join(' ');
}

/// The first game store link in [text] (a paste or a share), or null.
StoreLink? parseStoreLink(String text) {
  final m = RegExp(r'https?://[^\s<>"]+').firstMatch(text);
  if (m == null) return null;
  final uri = Uri.tryParse(m.group(0)!.replaceAll(RegExp(r'[).,]+$'), ''));
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  final seg = [
    for (final p in uri.pathSegments)
      if (p.isNotEmpty) p,
  ];
  String after(String key) {
    final i = seg.indexOf(key);
    return i >= 0 && i + 1 < seg.length ? seg[i + 1] : '';
  }

  StoreLink out(String platform, {String appId = '', String slug = ''}) => (
    url: uri.toString(),
    platform: platform,
    steamAppId: appId,
    title: slug.isEmpty ? '' : _titleOfSlug(slug),
  );
  if (host.endsWith('steampowered.com') ||
      host.endsWith('steamcommunity.com')) {
    final id = after('app');
    if (!RegExp(r'^\d+$').hasMatch(id)) return null;
    final i = seg.indexOf('app');
    return out('steam', appId: id, slug: i + 2 < seg.length ? seg[i + 2] : '');
  }
  if (host.endsWith('gog.com')) {
    final slug = after('game');
    return slug.isEmpty ? null : out('gog', slug: slug);
  }
  if (host.endsWith('epicgames.com')) {
    final slug = after('p');
    return slug.isEmpty ? null : out('epic', slug: slug);
  }
  if (host.endsWith('xbox.com') || host.endsWith('microsoft.com')) {
    final i = seg.indexOf('store');
    final slug = i >= 0 && i + 1 < seg.length ? seg[i + 1] : '';
    return slug.isEmpty ? null : out('xbox', slug: slug);
  }
  if (host.endsWith('playstation.com')) {
    // Product pages only carry an id; the name comes from you or the page.
    return seg.contains('product') ||
            seg.contains('concept') ||
            seg.contains('games')
        ? out('playstation', slug: after('games'))
        : null;
  }
  if (host.endsWith('nintendo.com')) {
    final slug = after('products');
    return slug.isEmpty ? null : out('nintendo', slug: slug);
  }
  if (host.endsWith('humblebundle.com')) {
    final slug = after('store');
    return slug.isEmpty ? null : out('humble', slug: slug);
  }
  return null;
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

/// When a game comes out (build 300). [exact] = a real day; otherwise
/// [day] is the start of the month, quarter, season or year in [label].
class Release {
  const Release(this.day, {required this.exact, required this.label});
  final DateTime day;
  final bool exact;
  final String label;

  bool isOut(DateTime now) => exact
      ? !day.isAfter(now)
      : DateTime(day.year, day.month + 1).isBefore(now);
}

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

/// Steam's release text in its many shapes: '5 Jan, 2027', 'Jan 5, 2027',
/// 'January 2027', 'Q2 2027', 'Spring 2027', '2027'. Null for 'Coming
/// soon' / 'To be announced' or anything without a year.
Release? parseRelease(String text) {
  final t = text.trim().toLowerCase().replaceAll(',', ' ').replaceAll('.', ' ');
  final y = RegExp(r'\b(20\d\d)\b').firstMatch(t);
  if (y == null) return null;
  final year = int.parse(y.group(1)!);
  int? month;
  for (final m in _months.entries) {
    if (RegExp('\\b${m.key}').hasMatch(t)) {
      month = m.value;
      break;
    }
  }
  final words = t.replaceAll(y.group(0)!, ' ').split(RegExp(r'\s+'));
  final dayNum = words
      .map((w) => int.tryParse(w))
      .whereType<int>()
      .where((d) => d >= 1 && d <= 31)
      .firstOrNull;
  if (month != null && dayNum != null) {
    return Release(DateTime(year, month, dayNum), exact: true, label: '');
  }
  if (month != null) {
    const names = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return Release(
      DateTime(year, month),
      exact: false,
      label: '${names[month]} $year',
    );
  }
  final q = RegExp(r'\bq([1-4])\b').firstMatch(t);
  if (q != null) {
    final n = int.parse(q.group(1)!);
    return Release(DateTime(year, n * 3 - 2), exact: false, label: 'Q$n $year');
  }
  const seasons = {
    'spring': 3,
    'summer': 6,
    'fall': 9,
    'autumn': 9,
    'winter': 12,
  };
  for (final e in seasons.entries) {
    if (t.contains(e.key)) {
      final name = e.key == 'autumn'
          ? 'Fall'
          : e.key[0].toUpperCase() + e.key.substring(1);
      return Release(
        DateTime(year, e.value),
        exact: false,
        label: '$name $year',
      );
    }
  }
  return Release(DateTime(year), exact: false, label: '$year');
}

/// Steam `appdetails` (filters basic,release_date): the name and the
/// release text ('' when Steam doesn't answer for that app).
({String name, String release, bool comingSoon, String art}) parseSteamDetails(
  Object? j,
  String appId,
) {
  final a = j is Map ? j[appId] : null;
  final d = a is Map && a['success'] == true && a['data'] is Map
      ? a['data'] as Map
      : const {};
  final r = d['release_date'] is Map ? d['release_date'] as Map : const {};
  return (
    name: d['name'] is String ? d['name'] as String : '',
    release: r['date'] is String ? r['date'] as String : '',
    comingSoon: r['coming_soon'] == true,
    art: steamPicture(d['header_image']),
  );
}

/// [u] if it's an https picture on Steam's own image servers, else ''.
String steamPicture(Object? u) {
  if (u is! String) return '';
  final p = Uri.tryParse(u);
  if (p == null || p.scheme != 'https') return '';
  final h = p.host;
  return h == 'steamstatic.com' || h.endsWith('.steamstatic.com') ? u : '';
}
