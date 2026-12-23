import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/shop_options.dart';
import '../core/shopping.dart';
import 'task_store.dart';
import '../core/trash.dart';

/// The shopping list, kept in prefs `shopping` (items) and
/// `shopping_known` (Walmart links remembered by name). One per store.
class ShoppingList extends ChangeNotifier {
  ShoppingList(this._store) {
    _store.addListener(_reload);
    _reload();
  }

  static final _forStore = Expando<ShoppingList>();
  static ShoppingList of(TaskStore store) =>
      _forStore[store] ??= ShoppingList(store);

  final TaskStore _store;
  String? _raw;
  List<ShopItem> items = const [];
  Map<String, String> known = const {};

  /// Options (brand, size, prices, aisles) remembered by product name.
  Map<String, ShopProduct> products = const {};
  String? _rawProducts;

  void _reload() {
    final rp = _store.pref('shop_options');
    if (rp != _rawProducts) {
      _rawProducts = rp;
      products = parseProducts(rp);
      notifyListeners();
    }
    final raw = _store.pref('shopping');
    if (raw == _raw) return;
    _raw = raw;
    items = parseShopList(raw);
    known = parseKnown(_store.pref('shopping_known'));
    notifyListeners();
  }

  int get left => items.where((i) => !i.done).length;
  List<ShopItem> get toSend => [
    for (final i in items)
      if (!i.done && i.walmartId != null) i,
  ];

  Future<void> _save(List<ShopItem> next) async {
    items = next;
    _raw = encodeShopList(next);
    notifyListeners();
    await _store.setPref('shopping', _raw!);
  }

  static String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(999)}';

  /// Adds [name] ("2 milk" = two), linked if it was linked before. An
  /// item already on the list just comes back / gets one more.
  Future<void> add(String text) async {
    var name = text.trim();
    if (name.isEmpty) return;
    var qty = 1;
    final m = RegExp(r'^(\d{1,2})\s*[x×]?\s+(.+)$').firstMatch(name);
    if (m != null) {
      qty = int.parse(m.group(1)!).clamp(1, 99);
      name = m.group(2)!.trim();
    }
    final same = items.indexWhere((i) => knownKey(i.name) == knownKey(name));
    if (same >= 0) {
      final i = items[same];
      final next = [...items]
        ..[same] = i.done
            ? i.copyWith(done: false, qty: qty, clearSent: true)
            : i.copyWith(qty: (i.qty + qty).clamp(1, 99));
      return _save(next);
    }
    final product = products[knownKey(name)];
    final opt = product?.option(product.last);
    await _save([
      ShopItem(
        id: _id(),
        name: name,
        qty: qty,
        walmartId: opt?.walmartId ?? known[knownKey(name)],
        optionId: opt?.id,
      ),
      ...items,
    ]);
  }

  ShopProduct productOf(ShopItem i) =>
      products[knownKey(i.name)] ?? const ShopProduct();

  /// The option picked for [i], if any.
  ShopOption? optionOf(ShopItem i) => productOf(i).option(i.optionId);

  Future<void> _saveProducts(Map<String, ShopProduct> p) async {
    products = p;
    _rawProducts = encodeProducts(p);
    notifyListeners();
    await _store.setPref('shop_options', _rawProducts!);
  }

  /// Adds or replaces (same id) an option of [name]'s product.
  Future<ShopOption> saveOption(String name, ShopOption o) async {
    final k = knownKey(name);
    final p = products[k] ?? const ShopProduct();
    final opts = [...p.options];
    final i = opts.indexWhere((x) => x.id == o.id);
    if (i >= 0) {
      opts[i] = o;
    } else {
      opts.add(o);
    }
    await _saveProducts({
      ...products,
      k: ShopProduct(options: opts, last: p.last),
    });
    return o;
  }

  Future<void> deleteOption(String name, String optionId) async {
    final k = knownKey(name);
    final p = products[k] ?? const ShopProduct();
    await _saveProducts({
      ...products,
      k: ShopProduct(
        options: [
          for (final o in p.options)
            if (o.id != optionId) o,
        ],
        last: p.last == optionId ? null : p.last,
      ),
    });
    await _save([
      for (final i in items)
        if (i.optionId == optionId) i.copyWith(clearOption: true) else i,
    ]);
  }

  /// Picks [optionId] for the item (null = none); remembered for next
  /// time. An option with a Walmart product links the item to it.
  Future<void> choose(String itemId, String? optionId) async {
    final item = items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return;
    final k = knownKey(item.name);
    final p = products[k] ?? const ShopProduct();
    final o = p.option(optionId);
    await _saveProducts({
      ...products,
      k: ShopProduct(options: p.options, last: optionId),
    });
    await _save([
      for (final i in items)
        if (i.id == itemId)
          i.copyWith(
            optionId: optionId,
            clearOption: optionId == null,
            walmartId: o?.walmartId,
          )
        else
          i,
    ]);
  }

  static String newOptionId() => _id();

  Future<void> toggle(String id) => _save([
    for (final i in items)
      if (i.id == id) i.copyWith(done: !i.done) else i,
  ]);

  Future<void> setQty(String id, int qty) => _save([
    for (final i in items)
      if (i.id == id) i.copyWith(qty: qty.clamp(1, 99)) else i,
  ]);

  Future<void> rename(String id, String name) async {
    if (name.trim().isEmpty) return;
    await _save([
      for (final i in items)
        if (i.id == id) i.copyWith(name: name.trim()) else i,
    ]);
  }

  /// Removes an item; a copy goes to the Trash can.
  Future<void> remove(String id) async {
    final i = items.where((x) => x.id == id).firstOrNull;
    if (i != null) {
      await _store.putInTrash(
        TrashItem(
          key: 'shop:$id',
          kind: 'shop',
          section: TrashSection.shopping,
          title: i.name,
          at: _store.now,
          data: {'item': i.toJson()},
        ),
      );
    }
    await _save([
      for (final i in items)
        if (i.id != id) i,
    ]);
  }

  Future<void> restore(ShopItem item, int at) async {
    await _store.dropTrash('shop:${item.id}');
    await _save([...items]..insert(at.clamp(0, items.length), item));
  }

  /// Back from the Trash can, at the end of the list.
  Future<void> restoreFromTrash(TrashItem t) async {
    final i = ShopItem.fromJson(t.data['item']);
    if (i != null) await _save([...items.where((x) => x.id != i.id), i]);
    await _store.dropTrash(t.key);
  }

  Future<void> clearDone() => _save([
    for (final i in items)
      if (!i.done) i,
  ]);

  /// Links (or with null unlinks) a Walmart product; remembered by name.
  Future<void> link(String id, String? walmartId) async {
    final item = items.where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    final k = {...known};
    if (walmartId == null) {
      k.remove(knownKey(item.name));
    } else {
      k[knownKey(item.name)] = walmartId;
    }
    known = k;
    await _store.setPref('shopping_known', _encodeKnown(k));
    await _save([
      for (final i in items)
        if (i.id == id)
          i.copyWith(walmartId: walmartId, clearWalmart: walmartId == null)
        else
          i,
    ]);
  }

  static String _encodeKnown(Map<String, String> k) {
    // Keep it small: the last 300 names.
    final e = k.entries.toList();
    final keep = e.length > 300 ? e.sublist(e.length - 300) : e;
    return '{${keep.map((x) => '"${_esc(x.key)}":"${x.value}"').join(',')}}';
  }

  static String _esc(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', ' ');

  /// Marks what was just sent to the Walmart cart.
  Future<void> markSent(Iterable<ShopItem> sent, DateTime now) {
    final ids = {for (final s in sent) s.id};
    return _save([
      for (final i in items)
        if (ids.contains(i.id)) i.copyWith(sentAt: now) else i,
    ]);
  }

  @override
  void dispose() {
    _store.removeListener(_reload);
    super.dispose();
  }
}
