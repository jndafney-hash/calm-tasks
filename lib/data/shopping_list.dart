import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/shop_options.dart';
import '../core/shop_stores.dart';

import 'dart:convert';

import '../core/models.dart';
import '../core/link_import.dart';
import '../core/shopping.dart';
import '../core/supplies.dart';
import '../core/tags.dart';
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
    if (raw != _raw) {
      _raw = raw;
      items = parseShopList(raw);
      known = parseKnown(_store.pref('shopping_known'));
      notifyListeners();
    }
    if (!_syncing) _syncTags();
  }

  // Sections -------------------------------------------------------------

  /// Sections you made (pref `shopping_sections`); Grocery to start.
  List<String> get mySections {
    final raw = _store.pref('shopping_sections');
    if (raw == null) return const ['Grocery'];
    try {
      final j = jsonDecode(raw);
      return [
        if (j is List)
          for (final x in j)
            if (x is String && x.trim().isNotEmpty) x,
      ];
    } catch (_) {
      return const ['Grocery'];
    }
  }

  /// Yours first, then ones that came from #shopping tags.
  List<String> get sections => [
    ...mySections,
    for (final s in {for (final i in items) i.section})
      if (s.isNotEmpty && !mySections.contains(s)) s,
  ];

  Future<void> _saveSections(List<String> l) =>
      _store.setPref('shopping_sections', jsonEncode(l));

  Future<void> addSection(String name) async {
    final n = name.trim();
    if (n.isEmpty || _match(n) != null) return;
    await _saveSections([...mySections, n]);
  }

  /// The section called [name] (any case), if there is one.
  String? _match(String name) => sections
      .where((s) => s.toLowerCase() == name.trim().toLowerCase())
      .firstOrNull;

  /// Removes a section; its items move to the top (no section).
  Future<void> removeSection(String name) async {
    await _saveSections([
      for (final s in mySections)
        if (s != name) s,
    ]);
    await _save([
      for (final i in items)
        if (i.section == name) i.copyWith(section: '') else i,
    ]);
  }

  Future<void> moveTo(String id, String section) => _save([
    for (final i in items)
      if (i.id == id) i.copyWith(section: section) else i,
  ]);

  /// Each section's look (pref `shopping_style`): {name: [icon, color]}
  /// as indexes into the shopping screen's icon and color sets.
  Map<String, (int, int)> get styles {
    try {
      final j = jsonDecode(_store.pref('shopping_style') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is List && (e.value as List).length == 2)
              '${e.key}': (
                ((e.value as List)[0] as num).toInt(),
                ((e.value as List)[1] as num).toInt(),
              ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> setStyle(String section, int icon, int color) => _store.setPref(
    'shopping_style',
    jsonEncode({
      for (final e in styles.entries) e.key: [e.value.$1, e.value.$2],
      section: [icon, color],
    }),
  );

  /// Folded sections (pref `shopping_folded`).
  Set<String> get folded => (_store.pref('shopping_folded') ?? '')
      .split('\n')
      .where((s) => s.isNotEmpty)
      .toSet();

  Future<void> toggleFold(String section) {
    final f = folded;
    if (!f.remove(section)) f.add(section);
    return _store.setQuietPref('shopping_folded', f.join('\n'));
  }

  // #shopping tags -------------------------------------------------------

  var _syncing = false;

  /// Where plain #shopping puts things: named after where it was typed
  /// ("Project › Clay Projects", "List › Errands", "Appointment › Vet").
  String sourceSection(TaskItem t) {
    final index = _store.index;
    if ('${t.listId}' == _store.pref('appt_list')) {
      final top = t.parentId == null ? t : index.task(t.parentId!) ?? t;
      return 'Appointment › ${_plain(top.title)}';
    }
    final path = index.listPath(t.listId);
    if (path.isEmpty) return 'Inbox';
    final kind = path.first.isProject ? 'Project' : 'List';
    return '$kind › ${path.map((l) => l.name).join(' › ')}';
  }

  static String _plain(String text) =>
      splitTags(text)
          .where((p) => p.$2 == null)
          .map((p) => p.$1)
          .join()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  /// Subtasks already added (pref `shopping_tagged`), so one you remove
  /// from the list doesn't come back.
  Set<int> get _tagged => {
    for (final x in (_store.pref('shopping_tagged') ?? '').split(','))
      ?int.tryParse(x),
  };

  /// Tasks tagged #shopping or #shopping-<section>: their open subtasks
  /// become items there, linked back to the task. A subtask ticked off
  /// ticks its item.
  Future<void> _syncTags() async {
    final index = _store.index;
    final tagged = _tagged;
    final added = <ShopItem>[];
    var next = items;
    var changed = false;
    for (final t in index.tasks) {
      if (t.isDone || !'${t.title}\n${t.note}'.contains('#shop')) continue;
      final tags = tagsIn('${t.title}\n${t.note}').where(isShoppingTag);
      if (tags.isEmpty) continue;
      final tag = tags.first;
      final named = sectionFromTag(tag);
      final section = named == null
          ? sourceSection(t)
          : (_match(named) ?? named);
      for (final k in index.childrenOf(t.id)) {
        if (k.isDone || tagged.contains(k.id)) continue;
        final name = _plain(k.title);
        tagged.add(k.id);
        if (name.isEmpty) continue;
        added.add(
          ShopItem(
            id: '${_id()}${k.id}',
            name: name,
            section: section,
            ref: 'task:${t.id}',
            fromTask: k.id,
          ),
        );
      }
    }
    // Ticked off where it came from: ticked here too.
    next = [
      for (final i in next)
        if (!i.done &&
            i.fromTask != null &&
            (index.task(i.fromTask!)?.isDone ?? false))
          i.copyWith(done: true)
        else
          i,
    ];
    changed =
        added.isNotEmpty ||
        !identical(next, items) &&
            next.indexed.any((e) => e.$2.done != items[e.$1].done);
    if (!changed) return;
    _syncing = true;
    try {
      if (added.isNotEmpty) {
        await _store.setQuietPref('shopping_tagged', tagged.join(','));
      }
      await _save([...added, ...next]);
    } finally {
      _syncing = false;
    }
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
  /// [asIs]: keep the text whole ("1 cup sour cream" from a recipe).
  Future<void> add(
    String text, {
    String section = '',
    String? ref,
    bool asIs = false,
  }) async {
    var name = text.trim();
    if (name.isEmpty) return;
    var qty = 1;
    final m = asIs
        ? null
        : RegExp(r'^(\d{1,2})\s*[x×]?\s+(.+)$').firstMatch(name);
    if (m != null) {
      qty = int.parse(m.group(1)!).clamp(1, 99);
      name = m.group(2)!.trim();
    }
    // A project's supplies stay their own items.
    final same = items.indexWhere(
      (i) =>
          parseSupplyRef(i.ref) == null && knownKey(i.name) == knownKey(name),
    );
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
        section: section,
        ref: ref,
      ),
      ...items,
    ]);
  }

  // ------------------------------------------------- project fields

  /// A project field's items (Materials, Tools…), open first.
  List<ShopItem> supplies(int listId, SupplyRole role) {
    final ref = supplyRef(listId, role);
    return [
      for (final i in items)
        if (i.ref == ref && !i.done) i,
      for (final i in items)
        if (i.ref == ref && i.done) i,
    ];
  }

  /// Adds something a project needs: in Shopping under the project's
  /// section ([section]) and the field's subsection ([label]).
  Future<ShopItem> addSupply(
    int listId,
    SupplyRole role, {
    required String name,
    required String section,
    required String label,
    String need = '',
    int qty = 1,
    Offer? offer,
  }) async {
    final item = ShopItem(
      id: _id(),
      name: name.trim(),
      qty: qty.clamp(1, 99),
      section: section,
      sub: label,
      ref: supplyRef(listId, role),
      need: need.trim(),
      offer: offer,
    );
    if (section.isNotEmpty && _match(section) == null) {
      await _saveSections([...mySections, section]);
    }
    await _save([item, ...items]);
    return item;
  }

  /// Changes one item (amount, listing, name).
  Future<void> update(String id, ShopItem Function(ShopItem) change) => _save([
    for (final i in items)
      if (i.id == id) change(i) else i,
  ]);

  /// A project or field was renamed: its items follow.
  Future<void> relabel(
    int listId,
    SupplyRole role, {
    String? section,
    String? label,
  }) async {
    final ref = supplyRef(listId, role);
    if (!items.any((i) => i.ref == ref)) return;
    await _save([
      for (final i in items)
        if (i.ref == ref) i.copyWith(section: section, sub: label) else i,
    ]);
  }

  /// Brands you prefer / skip for one topic (pref `shop_brands`).
  BrandPrefs brandsFor(String topic) {
    try {
      final j = jsonDecode(_store.pref('shop_brands') ?? '{}');
      return BrandPrefs.fromJson(j is Map ? j[topic] : null);
    } catch (_) {
      return const BrandPrefs();
    }
  }

  Future<void> setBrands(String topic, BrandPrefs b) async {
    Map<String, Object?> all;
    try {
      final j = jsonDecode(_store.pref('shop_brands') ?? '{}');
      all = j is Map ? j.cast<String, Object?>() : {};
    } catch (_) {
      all = {};
    }
    all = {...all};
    if (b.isEmpty) {
      all.remove(topic);
    } else {
      all[topic] = b.toJson();
    }
    await _store.setPref('shop_brands', jsonEncode(all));
  }

  /// Every topic with brand preferences, for the stores page.
  Map<String, BrandPrefs> get allBrands {
    try {
      final j = jsonDecode(_store.pref('shop_brands') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries) '${e.key}': BrandPrefs.fromJson(e.value),
      };
    } catch (_) {
      return {};
    }
  }

  // ---------------------------------------------------------- stores

  /// Your stores, in your order (pref `shop_stores`).
  List<StoreDef> get stores => parseStores(_store.pref('shop_stores'));

  Future<void> setStores(List<StoreDef> l) async {
    await _store.setPref('shop_stores', encodeStores(l));
    notifyListeners();
  }

  StoreDef? storeById(String id) =>
      stores.where((s) => s.id == id).firstOrNull ??
      storePresets.where((s) => s.id == id).firstOrNull;

  /// Where [i] opens at [s]: your saved product there, else a search for
  /// it (with the brand you picked).
  Uri linkFor(ShopItem i, StoreDef s) {
    final o = optionOf(i);
    final saved = o?.links[s.id];
    final u = saved == null ? null : Uri.tryParse(saved);
    if (u != null && u.hasScheme) return u;
    if (s.id == 'walmart' && (o?.walmartId ?? i.walmartId) != null) {
      return walmartProductUri((o?.walmartId ?? i.walmartId)!);
    }
    final words = [if (o != null && o.brand.isNotEmpty) o.brand, i.name];
    return s.searchUri(words.join(' '));
  }

  /// Saves [url] as [i]'s exact product at the store it's from (found by
  /// its website); returns that store, or null if no store of yours
  /// owns the link. Makes an option for it if none is picked.
  Future<StoreDef?> saveLink(ShopItem i, String url, {StoreDef? at}) async {
    final u = linkIn(url) ?? Uri.tryParse(url.trim());
    if (u == null || !u.hasScheme) return null;
    final s =
        at ?? [...stores, ...storePresets].where((s) => s.owns(u)).firstOrNull;
    if (s == null) return null;
    var o = optionOf(i);
    o ??= ShopOption(id: newOptionId());
    o = o.withLink(s.id, u.toString());
    await saveOption(i.name, o);
    if (i.optionId != o.id) await choose(i.id, o.id);
    return s;
  }

  Future<void> setPrice(ShopItem i, String storeId, double? price) async {
    var o = optionOf(i) ?? ShopOption(id: newOptionId());
    o = o.withPrice(storeId, price);
    await saveOption(i.name, o);
    if (i.optionId != o.id) await choose(i.id, o.id);
    if (price != null) {
      final m = _checked();
      m['$storeId:${knownKey(i.name)}'] = _store.now
          .toIso8601String()
          .substring(0, 10);
      await _store.setQuietPref('shop.checked', jsonEncode(m));
      notifyListeners();
    }
  }

  Map<String, Object?> _checked() {
    try {
      final j = jsonDecode(_store.pref('shop.checked') ?? '');
      if (j is Map<String, Object?>) return {...j};
    } catch (_) {}
    return {};
  }

  /// When you last typed in [i]'s price at [storeId] (null = never).
  DateTime? checkedAt(ShopItem i, String storeId) =>
      DateTime.tryParse('${_checked()['$storeId:${knownKey(i.name)}'] ?? ''}');

  // ---------------------------------------------------------- usuals

  /// What you buy (pref `shop_usuals`): name key → {n: name, d: [days
  /// ticked off], e: every N days you set, z: snoozed until day}.
  Map<String, Map<String, Object?>> get _usuals {
    try {
      final j = jsonDecode(_store.pref('shop_usuals') ?? '{}');
      return {
        if (j is Map)
          for (final e in j.entries)
            if (e.value is Map)
              '${e.key}': Map<String, Object?>.from(e.value as Map),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveUsuals(Map<String, Map<String, Object?>> u) async {
    await _store.setPref('shop_usuals', jsonEncode(u));
    notifyListeners();
  }

  int get _today => dayNumber(_store.now);

  static List<int> _days(Map<String, Object?> u) => [
    if (u['d'] is List)
      for (final d in u['d'] as List)
        if (d is num) d.toInt(),
  ];

  /// Notes that you bought [name] today (once a day).
  Future<void> bought(String name) async {
    final k = knownKey(name);
    final all = _usuals;
    final u = all[k] ?? {};
    final days = _days(u);
    if (!days.contains(_today)) days.add(_today);
    all[k] = {
      ...u,
      'n': name.trim(),
      'd': days.length > 20 ? days.sublist(days.length - 20) : days,
    }..remove('z');
    await _saveUsuals(all);
  }

  /// Things you buy, most often first: (name, times bought, every N days).
  List<({String name, int times, int? every, int? dueIn})> get usuals {
    final out = [
      for (final e in _usuals.entries)
        (
          name: '${e.value['n'] ?? e.key}',
          times: _days(e.value).length,
          every: buyEvery(
            _days(e.value),
            every: (e.value['e'] as num?)?.toInt(),
          ),
          dueIn: dueIn(
            _days(e.value),
            _today,
            every: (e.value['e'] as num?)?.toInt(),
          ),
        ),
    ]..sort((a, b) => b.times.compareTo(a.times));
    return out;
  }

  /// Usuals that are probably running low and aren't on the list.
  List<({String name, int times, int? every, int? dueIn})> get runningLow {
    final onList = {
      for (final i in items)
        if (!i.done) knownKey(i.name),
    };
    final u = _usuals;
    return [
      for (final x in usuals)
        if (x.dueIn != null &&
            x.dueIn! <= 0 &&
            !onList.contains(knownKey(x.name)) &&
            ((u[knownKey(x.name)]?['z'] as num?)?.toInt() ?? 0) <= _today)
          x,
    ];
  }

  /// "Not yet": hides it from Running low for a few days.
  Future<void> snooze(String name, {int days = 3}) async {
    final all = _usuals;
    final k = knownKey(name);
    all[k] = {...?all[k], 'n': name, 'z': _today + days};
    await _saveUsuals(all);
  }

  /// Sets how often you buy [name] (null: learn it from when you buy).
  Future<void> setEvery(String name, int? days) async {
    final all = _usuals;
    final k = knownKey(name);
    final u = {...?all[k], 'n': name};
    if (days == null || days <= 0) {
      u.remove('e');
    } else {
      u['e'] = days;
    }
    all[k] = u;
    await _saveUsuals(all);
  }

  /// Saves something as a usual without buying it.
  Future<void> addUsual(String name) async {
    final all = _usuals;
    final k = knownKey(name);
    if (name.trim().isEmpty) return;
    all[k] = {...?all[k], 'n': name.trim()};
    await _saveUsuals(all);
  }

  Future<void> forgetUsual(String name) async {
    final all = _usuals..remove(knownKey(name));
    await _saveUsuals(all);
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

  /// An imported product as an option: brand, size, picture, and each
  /// store's price and link. Stores you haven't added keep their name.
  ShopOption optionFrom(LinkProduct p, {String? id}) {
    final mine = stores;
    String idOf(String store) {
      final k = store.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      for (final s in mine) {
        final n = s.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        if (n == k || s.id == k) return s.id;
      }
      return switch (k) {
        'heb' => 'heb',
        'walmart' => 'walmart',
        _ => k.isEmpty ? 'store' : k,
      };
    }

    final prices = <String, double>{};
    final links = <String, String>{};
    final names = <String, String>{};
    double? heb, wal;
    for (final sp in p.prices) {
      final sid = idOf(sp.store);
      final link = sp.link.isNotEmpty ? sp.link : p.link;
      if (link.isNotEmpty) links[sid] = link;
      if (!mine.any((s) => s.id == sid) && sid != 'heb' && sid != 'walmart') {
        names[sid] = sp.store;
      }
      if (sp.price == null) continue;
      if (sid == 'heb') {
        heb = sp.price;
      } else if (sid == 'walmart') {
        wal = sp.price;
      } else {
        prices[sid] = sp.price!;
      }
    }
    return ShopOption(
      id: id ?? newOptionId(),
      brand: p.brand.isNotEmpty ? p.brand : p.name,
      size: p.size,
      hebPrice: heb,
      walmartPrice: wal,
      walmartId: walmartIdFrom(links['walmart'] ?? ''),
      links: links,
      prices: prices,
      image: p.image,
      names: names,
    );
  }

  /// Adds imported products to the list (each with its picture, best
  /// price and an option holding every store's price), or, with
  /// [project], to that project's supplies.
  Future<void> addImported(
    List<(LinkProduct, int)> picks, {
    String section = '',
    int? project,
    SupplyRole? role,
    String label = '',
  }) async {
    for (final (p, qty) in picks) {
      final ShopItem item;
      if (project != null && role != null) {
        item = await addSupply(
          project,
          role,
          name: p.name,
          section: section,
          label: label,
          qty: qty,
          offer: p.toOffer(),
        );
      } else {
        item = ShopItem(
          id: _id(),
          name: p.name,
          qty: qty.clamp(1, 99),
          section: section,
          offer: p.toOffer(),
        );
        await _save([...items, item]);
      }
      final o = await saveOption(item.name, optionFrom(p));
      await choose(item.id, o.id);
    }
  }

  /// Adds imported products as options of [item] (other brands / sizes /
  /// stores of the same thing).
  Future<void> importOptions(ShopItem item, List<LinkProduct> found) async {
    String? first;
    for (final p in found) {
      final o = await saveOption(item.name, optionFrom(p));
      first ??= o.id;
    }
    if (item.optionId == null && first != null) await choose(item.id, first);
  }

  /// Ticks an item; one from a #shopping task ticks that subtask too.
  Future<void> toggle(String id) async {
    final item = items.where((i) => i.id == id).firstOrNull;
    if (item != null && !item.done) await bought(item.name);
    await _save([
      for (final i in items)
        if (i.id == id) i.copyWith(done: !i.done) else i,
    ]);
    final k = item?.fromTask == null
        ? null
        : _store.index.task(item!.fromTask!);
    if (item != null && k != null && k.isDone == item.done) {
      await _store.toggleDone(k.id);
    }
  }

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
