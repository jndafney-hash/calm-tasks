/// Reads product pages you paste a link to: name, picture, each store's
/// price and the pack size. Uses what shops put in the page for search
/// engines (schema.org Product JSON-LD, Open Graph tags), with a few
/// shop-specific fallbacks. Pure Dart: fetching is done elsewhere.
library;

import 'dart:convert';

import 'supplies.dart';

/// One store's price for a product.
class StorePrice {
  const StorePrice(this.store, this.price, {this.link = ''});
  final String store;
  final double? price;
  final String link;
}

/// A product read from a page.
class LinkProduct {
  const LinkProduct({
    required this.name,
    this.brand = '',
    this.image = '',
    this.link = '',
    this.prices = const [],
    this.pack = 1,
    this.size = '',
  });

  final String name;
  final String brand;
  final String image;
  final String link;
  final List<StorePrice> prices;

  /// How many come in one ("Pack of 3" = 3).
  final int pack;

  /// "Pack of 3", "2 oz", "Set of 4"…
  final String size;

  /// The cheapest store with a price (else the first store).
  StorePrice? get best {
    final priced = prices.where((p) => p.price != null).toList();
    if (priced.isEmpty) return prices.firstOrNull;
    return priced.reduce((a, b) => b.price! < a.price! ? b : a);
  }

  Offer toOffer() {
    final b = best;
    return Offer(
      title: name,
      store: b?.store ?? '',
      price: b?.price,
      link: (b?.link.isNotEmpty ?? false) ? b!.link : link,
      image: image,
    );
  }

  LinkProduct copyWith({String? name}) => LinkProduct(
    name: name ?? this.name,
    brand: brand,
    image: image,
    link: link,
    prices: prices,
    pack: pack,
    size: size,
  );
}

/// Every web link in pasted text (several at once is fine), first 20.
List<Uri> extractLinks(String text) {
  final out = <Uri>[];
  for (final m in RegExp(r'https?://[^\s<>"]+').allMatches(text)) {
    var s = m.group(0)!.replaceFirst(RegExp(r'[).,;!?\]]+$'), '');
    final u = Uri.tryParse(s);
    if (u == null || u.host.isEmpty) continue;
    if (out.any((x) => x.toString() == u.toString())) continue;
    out.add(u);
    if (out.length >= 20) break;
  }
  return out;
}

const _storeNames = {
  'amazon': 'Amazon',
  'walmart': 'Walmart',
  'target': 'Target',
  'michaels': 'Michaels',
  'hobbylobby': 'Hobby Lobby',
  'joann': 'JOANN',
  'homedepot': 'The Home Depot',
  'lowes': 'Lowe’s',
  'ikea': 'IKEA',
  'wayfair': 'Wayfair',
  'bestbuy': 'Best Buy',
  'etsy': 'Etsy',
  'heb': 'H-E-B',
  'costco': 'Costco',
  'ebay': 'eBay',
  'acehardware': 'Ace Hardware',
  'harborfreight': 'Harbor Freight',
  'menards': 'Menards',
  'overstock': 'Overstock',
  'temu': 'Temu',
  'aliexpress': 'AliExpress',
  'blick': 'Blick',
  'dickblick': 'Blick',
  'officedepot': 'Office Depot',
  'staples': 'Staples',
};

/// "www.homedepot.com" → "The Home Depot"; unknown → "Sitename".
String storeFromHost(String host) {
  final parts = host.toLowerCase().split('.')
    ..removeWhere((p) => p == 'www' || p == 'm' || p == 'smile');
  if (parts.isEmpty) return '';
  // a.co / amzn.to are Amazon short links.
  if (host.endsWith('a.co') || host.contains('amzn')) return 'Amazon';
  final name = parts.length >= 2 ? parts[parts.length - 2] : parts.first;
  final known = _storeNames[name.replaceAll('-', '')];
  if (known != null) return known;
  return name.isEmpty ? '' : name[0].toUpperCase() + name.substring(1);
}

/// "Pack of 3", "3-Pack", "12 Count", "Set of 4", "24 ct" → 3 / 3 / 12…
(int, String)? packOf(String name) {
  final a = RegExp(
    r'\b(pack|set|box|case|bundle|lot) of (\d{1,3})\b',
    caseSensitive: false,
  ).firstMatch(name);
  if (a != null) {
    final n = int.parse(a.group(2)!);
    final w = a.group(1)!.toLowerCase();
    return (n, '${w[0].toUpperCase()}${w.substring(1)} of $n');
  }
  final b = RegExp(
    r'\b(\d{1,3})[\s-]?(pack|pk|count|ct|pcs|pieces|piece|pc)\b',
    caseSensitive: false,
  ).firstMatch(name);
  if (b != null) {
    final n = int.parse(b.group(1)!);
    return (n, 'Pack of $n');
  }
  return null;
}

/// A size in the name ("2 oz", "1 lb", "500 g", "1.75 kg"), for the label.
String sizeIn(String name) {
  final m = RegExp(
    r'\b(\d+(?:\.\d+)?)\s?(fl\.? ?oz|oz|lbs?|g|kg|ml|l|gal|in|inch|ft|yd)\b',
    caseSensitive: false,
  ).firstMatch(name);
  return m == null ? '' : '${m.group(1)} ${m.group(2)!.toLowerCase()}';
}

String decodeEntities(String s) => s
    .replaceAllMapped(
      RegExp(r'&#x([0-9a-fA-F]+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
    )
    .replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.parse(m.group(1)!)),
    )
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&reg;', '®')
    .replaceAll('&trade;', '™')
    .replaceAll('&copy;', '©')
    .replaceAll('&ndash;', '–')
    .replaceAll('&mdash;', '—')
    .replaceAll('&rsquo;', '’')
    .replaceAll('&lsquo;', '‘')
    .replaceAll('&ldquo;', '“')
    .replaceAll('&rdquo;', '”')
    .replaceAll('&hellip;', '…')
    .replaceAll('&deg;', '°')
    .replaceAll('&frac12;', '½')
    .replaceAll('&amp;', '&');

String _clean(String s) =>
    decodeEntities(s.replaceAll(RegExp(r'<[^>]+>'), ' '))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

double? _price(Object? v) {
  if (v is num) return v > 0 ? v.toDouble() : null;
  if (v is String) {
    final m = RegExp(r'(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)')
        .firstMatch(v.replaceAll(r'$', ''));
    if (m == null) return null;
    final d = double.tryParse(m.group(1)!.replaceAll(',', ''));
    return d != null && d > 0 ? d : null;
  }
  return null;
}

String _abs(String src, Uri base) {
  final s = decodeEntities(src.trim());
  if (s.isEmpty) return '';
  final u = Uri.tryParse(s);
  if (u == null) return '';
  var r = u.hasScheme ? u : base.resolveUri(u);
  if (r.scheme == 'http') r = r.replace(scheme: 'https');
  return r.scheme == 'https' ? r.toString() : '';
}

/// Every product on the page at [url] (most pages: one).
List<LinkProduct> parseProductPage(String html, Uri url) {
  final site = storeFromHost(url.host);
  final metaSite = _meta(html, 'og:site_name');
  final storeName = site.isNotEmpty ? site : metaSite;
  final out = <LinkProduct>[];

  // 1. schema.org JSON-LD.
  for (final m in RegExp(
    r'''<script[^>]*type=["']?application/ld\+json["']?[^>]*>([\s\S]*?)</script>''',
    caseSensitive: false,
  ).allMatches(html)) {
    var body = m.group(1)!.trim();
    body = body
        .replaceAll(RegExp(r'^<!\[CDATA\['), '')
        .replaceAll(RegExp(r'\]\]>$'), '')
        .trim();
    Object? j;
    try {
      j = jsonDecode(body);
    } catch (_) {
      continue;
    }
    _walk(j, (p) {
      final lp = _fromLd(p, url, storeName);
      if (lp != null) out.add(lp);
    });
  }

  // 2. Amazon pages carry no JSON-LD product.
  if (out.isEmpty && storeName == 'Amazon') {
    final t = RegExp(r'id="productTitle"[^>]*>([\s\S]*?)</span>')
        .firstMatch(html)
        ?.group(1);
    if (t != null) {
      final price = _price(
        RegExp(r'class="a-offscreen">\s*\$?([\d,.]+)\s*<')
            .firstMatch(html)
            ?.group(1),
      );
      final img =
          RegExp(r'"hiRes":"(https:[^"]+)"').firstMatch(html)?.group(1) ??
          RegExp(r'data-old-hires="(https:[^"]+)"')
              .firstMatch(html)
              ?.group(1) ??
          RegExp(r'id="landingImage"[^>]*src="(https:[^"]+)"')
              .firstMatch(html)
              ?.group(1) ??
          _meta(html, 'og:image');
      out.add(
        _make(_clean(t), '', _abs(img, url), url, [
          StorePrice('Amazon', price, link: url.toString()),
        ]),
      );
    }
  }

  // 3. Open Graph / meta tags.
  if (out.isEmpty) {
    final title = _meta(html, 'og:title').isNotEmpty
        ? _meta(html, 'og:title')
        : _meta(html, 'twitter:title').isNotEmpty
        ? _meta(html, 'twitter:title')
        : _clean(
            RegExp(
                  r'<title[^>]*>([\s\S]*?)</title>',
                  caseSensitive: false,
                ).firstMatch(html)?.group(1) ??
                '',
          );
    if (title.isNotEmpty) {
      final price = _price(
        [
          _meta(html, 'product:price:amount'),
          _meta(html, 'og:price:amount'),
          _itemprop(html, 'price'),
        ].firstWhere((s) => s.isNotEmpty, orElse: () => ''),
      );
      final img = _meta(html, 'og:image').isNotEmpty
          ? _meta(html, 'og:image')
          : _meta(html, 'twitter:image');
      out.add(
        _make(_trimSite(title, storeName), '', _abs(img, url), url, [
          StorePrice(storeName, price, link: url.toString()),
        ]),
      );
    }
  }

  // Same name twice (a page often has Product + its offer group): keep one.
  final seen = <String>{};
  return [
    for (final p in out)
      if (seen.add(p.name.toLowerCase())) p,
  ];
}

/// "Big Box of Clay | Michaels" → "Big Box of Clay" (only a store suffix).
String _trimSite(String title, String store) {
  final m = RegExp(r'^(.{3,}?)\s+[|–—:-]\s+([^|–—:-]{2,40})$')
      .firstMatch(title);
  if (m == null) return title;
  String k(String x) => x.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  final suf = k(m.group(2)!), st = k(store);
  return st.isNotEmpty && (suf.contains(st) || st.contains(suf))
      ? m.group(1)!.trim()
      : title;
}

LinkProduct _make(
  String name,
  String brand,
  String image,
  Uri url,
  List<StorePrice> prices,
) {
  final pack = packOf(name);
  return LinkProduct(
    name: name,
    brand: brand,
    image: image,
    link: url.toString(),
    prices: prices,
    pack: pack?.$1 ?? 1,
    size: pack?.$2 ?? sizeIn(name),
  );
}

bool _isType(Map m, String t) {
  final ty = m['@type'];
  return ty == t || (ty is List && ty.contains(t));
}

/// Calls [f] for each Product (and variants of a ProductGroup) in [j].
void _walk(Object? j, void Function(Map) f, [int depth = 0]) {
  if (depth > 6) return;
  if (j is List) {
    for (final x in j) {
      _walk(x, f, depth + 1);
    }
  } else if (j is Map) {
    if (_isType(j, 'ProductGroup') && j['hasVariant'] is List) {
      _walk(j['hasVariant'], f, depth + 1);
      return;
    }
    if (_isType(j, 'Product')) {
      f(j);
      return;
    }
    if (j['@graph'] != null) _walk(j['@graph'], f, depth + 1);
    if (j['itemListElement'] != null) _walk(j['itemListElement'], f, depth + 1);
    if (_isType(j, 'ListItem') && j['item'] != null) {
      _walk(j['item'], f, depth + 1);
    }
  }
}

LinkProduct? _fromLd(Map p, Uri url, String storeName) {
  final name = p['name'] is String ? _clean(p['name'] as String) : '';
  if (name.isEmpty) return null;
  String img(Object? v) {
    if (v is String) return v;
    if (v is List && v.isNotEmpty) return img(v.first);
    if (v is Map) return '${v['contentUrl'] ?? v['url'] ?? ''}';
    return '';
  }

  final brand = switch (p['brand']) {
    final String s => s,
    final Map m => '${m['name'] ?? ''}',
    _ => '',
  };
  final link = p['url'] is String ? _abs(p['url'] as String, url) : '';
  final prices = <StorePrice>[];
  void offer(Object? o) {
    if (o is List) {
      for (final x in o) {
        offer(x);
      }
      return;
    }
    if (o is! Map) return;
    if (o['offers'] != null && _isType(o, 'AggregateOffer')) {
      offer(o['offers']);
      if (prices.isNotEmpty) return;
    }
    final v =
        _price(o['price'] ?? o['lowPrice']) ??
        _price(
          (o['priceSpecification'] is Map)
              ? (o['priceSpecification'] as Map)['price']
              : null,
        );
    final seller = switch (o['seller']) {
      final Map m => '${m['name'] ?? ''}'.trim(),
      final String s => s,
      _ => '',
    };
    final store = seller.isNotEmpty ? seller : storeName;
    final at = o['url'] is String ? _abs(o['url'] as String, url) : '';
    final i = prices.indexWhere((x) => x.store == store);
    if (i >= 0) {
      // Same store twice: keep the lower price.
      final old = prices[i].price;
      if (v != null && (old == null || v < old)) {
        prices[i] = StorePrice(store, v, link: at);
      }
    } else {
      prices.add(StorePrice(store, v, link: at));
    }
  }

  offer(p['offers']);
  if (prices.isEmpty) prices.add(StorePrice(storeName, null));
  final lp = _make(
    name,
    brand,
    _abs(img(p['image']), url),
    link.isEmpty ? url : Uri.parse(link),
    prices,
  );
  return lp;
}

String _meta(String html, String prop) {
  final p = RegExp.escape(prop);
  final a = RegExp(
    '<meta[^>]+(?:property|name)=["\']$p["\'][^>]*content=["\']([^"\']*)["\']',
    caseSensitive: false,
  ).firstMatch(html);
  final b =
      a ??
      RegExp(
        '<meta[^>]+content=["\']([^"\']*)["\'][^>]*(?:property|name)=["\']$p["\']',
        caseSensitive: false,
      ).firstMatch(html);
  return b == null ? '' : decodeEntities(b.group(1)!).trim();
}

String _itemprop(String html, String prop) {
  final m = RegExp(
    '<[^>]+itemprop=["\']$prop["\'][^>]*content=["\']([^"\']*)["\']',
    caseSensitive: false,
  ).firstMatch(html);
  return m == null ? '' : m.group(1)!.trim();
}
