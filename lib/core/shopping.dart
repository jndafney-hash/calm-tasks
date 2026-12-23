import 'dart:convert';

import 'supplies.dart';

/// One thing on the shopping list. [walmartId] links it to a Walmart
/// product so "Send to Walmart cart" can add it.
class ShopItem {
  const ShopItem({
    required this.id,
    required this.name,
    this.qty = 1,
    this.done = false,
    this.walmartId,
    this.sentAt,
    this.optionId,
    this.section = '',
    this.ref,
    this.fromTask,
    this.sub = '',
    this.need = '',
    this.offer,
  });

  /// The subsection inside its section (a project's "Clay", "Tools").
  final String sub;

  /// How much is needed ("2 lb", "4 blocks").
  final String need;

  /// The listing you picked: store, price, picture, link.
  final Offer? offer;

  /// The section it sits in ('' = none, at the top).
  final String section;

  /// What made it (`task:<id>`), to open it from the item.
  final String? ref;

  /// The subtask it mirrors, when it came from a #shopping tag.
  final int? fromTask;

  /// Which of the product's options (brand / size) is wanted.
  final String? optionId;

  final String id;
  final String name;
  final int qty;

  /// Got it (ticked off).
  final bool done;
  final String? walmartId;

  /// Last time it was sent to the Walmart cart.
  final DateTime? sentAt;

  ShopItem copyWith({
    String? name,
    int? qty,
    bool? done,
    String? walmartId,
    bool clearWalmart = false,
    DateTime? sentAt,
    bool clearSent = false,
    String? optionId,
    bool clearOption = false,
    String? section,
    String? sub,
    String? need,
    Offer? offer,
    bool clearOffer = false,
  }) => ShopItem(
    id: id,
    name: name ?? this.name,
    qty: qty ?? this.qty,
    done: done ?? this.done,
    walmartId: clearWalmart ? null : walmartId ?? this.walmartId,
    sentAt: clearSent ? null : sentAt ?? this.sentAt,
    optionId: clearOption ? null : optionId ?? this.optionId,
    section: section ?? this.section,
    ref: ref,
    fromTask: fromTask,
    sub: sub ?? this.sub,
    need: need ?? this.need,
    offer: clearOffer ? null : offer ?? this.offer,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'qty': qty,
    if (done) 'done': true,
    'walmart': ?walmartId,
    if (sentAt != null) 'sent': sentAt!.millisecondsSinceEpoch,
    'opt': ?optionId,
    if (section.isNotEmpty) 'sec': section,
    'ref': ?ref,
    'ft': ?fromTask,
    if (sub.isNotEmpty) 'sub': sub,
    if (need.isNotEmpty) 'need': need,
    if (offer != null) 'of': offer!.toJson(),
  };

  static ShopItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'];
    if (id is! String || name is! String) return null;
    final w = j['walmart'];
    final sent = j['sent'];
    return ShopItem(
      id: id,
      name: name,
      qty: (j['qty'] as num?)?.toInt().clamp(1, 99) ?? 1,
      done: j['done'] == true,
      walmartId: w is String && isWalmartId(w) ? w : null,
      sentAt: sent is int ? DateTime.fromMillisecondsSinceEpoch(sent) : null,
      optionId: j['opt'] is String ? j['opt'] as String : null,
      section: j['sec'] is String ? j['sec'] as String : '',
      ref: j['ref'] is String ? j['ref'] as String : null,
      fromTask: (j['ft'] as num?)?.toInt(),
      sub: j['sub'] is String ? j['sub'] as String : '',
      need: j['need'] is String ? j['need'] as String : '',
      offer: Offer.fromJson(j['of']),
    );
  }
}

List<ShopItem> parseShopList(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final j = jsonDecode(raw);
    if (j is! List) return [];
    return [for (final e in j) ?ShopItem.fromJson(e)];
  } on FormatException {
    return [];
  }
}

String encodeShopList(List<ShopItem> items) =>
    jsonEncode([for (final i in items) i.toJson()]);

bool isWalmartId(String s) => RegExp(r'^\d{5,15}$').hasMatch(s);

/// The Walmart item id in a pasted product link (walmart.com/ip/…/123,
/// a shared "…/ip/123?…" link) or a bare id. Null if none.
String? walmartIdFrom(String text) {
  final t = text.trim();
  if (isWalmartId(t)) return t;
  final m = RegExp(
    r'walmart\.com/(?:[a-z-]+/)?ip/(?:[^/?#\s]+/)?(\d{5,15})',
    caseSensitive: false,
  ).firstMatch(t);
  return m?.group(1);
}

/// Opens Walmart with these items put in the cart (Walmart's public
/// add-to-cart link; the app can't read or change the cart itself).
Uri walmartCartUri(Iterable<ShopItem> items) {
  final parts = [
    for (final i in items)
      if (i.walmartId != null) '${i.walmartId}|${i.qty}',
  ];
  return Uri.parse(
    'https://affil.walmart.com/cart/addToCart?items=${parts.join(',')}',
  );
}

Uri walmartSearchUri(String q) =>
    Uri.https('www.walmart.com', '/search', {'q': q});

Uri hebSearchUri(String q) => Uri.https('www.heb.com', '/search/', {'q': q});

Uri walmartProductUri(String id) => Uri.https('www.walmart.com', '/ip/$id');

/// Product links remembered by name, so "milk" next week is linked
/// already.
Map<String, String> parseKnown(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return {};
    return {
      for (final e in j.entries)
        if (e.key is String && e.value is String && isWalmartId(e.value))
          e.key as String: e.value as String,
    };
  } on FormatException {
    return {};
  }
}

String knownKey(String name) => name.trim().toLowerCase();

/// The shopping section a `#shopping-<name>` tag names ("Grocery",
/// "Home Depot"), or null for plain `#shopping` / other tags.
String? sectionFromTag(String tag) {
  if (!tag.startsWith('shopping-')) return null;
  final words = tag
      .substring('shopping-'.length)
      .split(RegExp(r'[-_]+'))
      .where((w) => w.isNotEmpty);
  if (words.isEmpty) return null;
  return words.map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
}

/// Whether [tag] sends things to the shopping list.
bool isShoppingTag(String tag) =>
    tag == 'shopping' || sectionFromTag(tag) != null;
