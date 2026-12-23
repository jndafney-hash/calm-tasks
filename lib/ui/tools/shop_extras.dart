import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/shop_options.dart';
import '../../core/shop_stores.dart';
import '../../core/shopping.dart';
import '../../data/nutrition_store.dart';
import '../../data/shopping_list.dart';
import '../../platform/links.dart';
import '../../platform/recipe_fetch.dart';
import '../store_scope.dart';

/// A store's round badge: its color with its first letter.
class StoreBadge extends StatelessWidget {
  const StoreBadge(this.store, {super.key, this.size = 22});
  final StoreDef store;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Color(store.color),
      shape: BoxShape.circle,
    ),
    child: Text(
      store.name.characters.first.toUpperCase(),
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: size * 0.5,
      ),
    ),
  );
}

// ------------------------------------------------------------ stores

/// Your stores: reorder, remove, add one of ours or your own.
class StoresScreen extends StatelessWidget {
  const StoresScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const StoresScreen());

  @override
  Widget build(BuildContext context) {
    final list = ShoppingList.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        final mine = list.stores;
        return Scaffold(
          appBar: AppBar(title: const Text('My stores')),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('store-add'),
            shape: const StadiumBorder(),
            onPressed: () => addStore(context, list),
            icon: const Icon(Icons.add_business_rounded),
            label: const Text('Add a store'),
          ),
          body: ReorderableListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
            footer: TestRunLink(page: 'Shopping · Stores'),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(
                'Items open at these stores: your saved product if you '
                'have one, else a search. Drag to reorder.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            onReorderItem: (a, b) {
              final l = [...mine];
              final s = l.removeAt(a);
              l.insert(b, s);
              list.setStores(l);
            },
            children: [
              for (final s in mine)
                ListTile(
                  key: ValueKey('store-${s.id}'),
                  leading: StoreBadge(s, size: 34),
                  title: Text(s.name),
                  subtitle: Text(
                    [
                      s.kind == 'grocery' ? 'Groceries' : 'Retail',
                      if (s.site.isNotEmpty) s.site,
                    ].join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (s.custom)
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => addStore(context, list, editing: s),
                        ),
                      IconButton(
                        key: ValueKey('store-remove-${s.id}'),
                        tooltip: 'Remove',
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: () => list.setStores([
                          for (final x in mine)
                            if (x.id != s.id) x,
                        ]),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

const _storeColors = [
  0xFF0071DC,
  0xFFDC291E,
  0xFF3DA35D,
  0xFFE0A526,
  0xFF8A6BBE,
  0xFFC0607A,
  0xFF2F8FBF,
  0xFFF96302,
  0xFF5E7C8C,
];

/// Add a store: one we know (one tap) or your own (name, website).
Future<void> addStore(
  BuildContext context,
  ShoppingList list, {
  StoreDef? editing,
}) async {
  final mine = list.stores;
  final name = TextEditingController(text: editing?.name ?? '');
  final site = TextEditingController(text: editing?.site ?? '');
  final search = TextEditingController(text: editing?.search ?? '');
  var color = editing?.color ?? _storeColors.first;
  var kind = editing?.kind ?? 'retail';
  final known = [
    for (final p in storePresets)
      if (!mine.any((m) => m.id == p.id)) p,
  ];
  final made = await showModalBottomSheet<StoreDef>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(c).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (editing == null && known.isNotEmpty) ...[
                Text('Stores we know', style: Theme.of(c).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in known)
                      ActionChip(
                        key: ValueKey('store-preset-${p.id}'),
                        shape: const StadiumBorder(),
                        avatar: StoreBadge(p),
                        label: Text(p.name),
                        onPressed: () => Navigator.pop(c, p),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
              Text(
                editing == null ? 'Or your own' : 'Edit store',
                style: Theme.of(c).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('store-name'),
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Joe’s Hardware',
                ),
              ),
              TextField(
                key: const ValueKey('store-site'),
                controller: site,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Website (optional)',
                  hintText: 'joeshardware.com',
                  helperText: 'Lets items search it and spots its links',
                ),
              ),
              TextField(
                controller: search,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Search link (optional)',
                  hintText: 'https://joeshardware.com/search?q={q}',
                  helperText: '{q} is where the item goes',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    shape: const StadiumBorder(),
                    label: const Text('Groceries'),
                    selected: kind == 'grocery',
                    onSelected: (_) => set(() => kind = 'grocery'),
                  ),
                  ChoiceChip(
                    shape: const StadiumBorder(),
                    label: const Text('Retail'),
                    selected: kind == 'retail',
                    onSelected: (_) => set(() => kind = 'retail'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  for (final col in _storeColors)
                    GestureDetector(
                      onTap: () => set(() => color = col),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(col),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: col == color
                                ? Theme.of(c).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('store-save'),
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: () {
                    final n = name.text.trim();
                    if (n.isEmpty) return;
                    Navigator.pop(
                      c,
                      StoreDef(
                        id:
                            editing?.id ??
                            'my-${DateTime.now().microsecondsSinceEpoch}',
                        name: n,
                        site: siteOf(site.text),
                        search: search.text.trim(),
                        color: color,
                        kind: kind,
                      ),
                    );
                  },
                  child: Text(editing == null ? 'Add store' : 'Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (made == null) return;
  await list.setStores([
    for (final s in mine)
      if (s.id == made.id) made else s,
    if (!mine.any((s) => s.id == made.id)) made,
  ]);
}

// ------------------------------------------------------------ where to buy

/// In an item's sheet: a chip per store. Tap opens your saved product
/// there (★) or searches for it; ⋮ saves a link or a price.
class WhereToBuy extends StatelessWidget {
  const WhereToBuy({super.key, required this.list, required this.item});
  final ShoppingList list;
  final ShopItem item;

  @override
  Widget build(BuildContext context) {
    final o = list.optionOf(item);
    final stores = list.stores;
    final best = o?.cheapest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Where to buy',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('item-paste-link'),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Save a link'),
              onPressed: () => _paste(context),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final s in stores)
              _StoreChip(
                store: s,
                saved: o?.links[s.id] != null,
                price: o?.priceAt(s.id),
                best: best != null && best.$1 == s.id && _priced(o!) > 1,
                onOpen: () => Links.open(list.linkFor(item, s)),
                onMore: () => _more(context, s),
              ),
            ActionChip(
              shape: const StadiumBorder(),
              avatar: const Icon(Icons.add_business_outlined, size: 18),
              label: const Text('Stores'),
              onPressed: () => Navigator.of(context).push(StoresScreen.route()),
            ),
          ],
        ),
      ],
    );
  }

  static int _priced(ShopOption o) => [
    o.hebPrice,
    o.walmartPrice,
    ...o.prices.values,
  ].whereType<double>().length;

  Future<void> _paste(BuildContext context, [StoreDef? at]) async {
    final messenger = ScaffoldMessenger.of(context);
    final clip = (await Clipboard.getData('text/plain'))?.text ?? '';
    if (!context.mounted) return;
    final text = await _askLink(context, at, linkIn(clip)?.toString()) ?? '';
    if (text.isEmpty) return;
    final s = await list.saveLink(item, text, at: at);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          s == null
              ? 'That link isn’t from one of your stores. Add the store '
                    'first (with its website).'
              : 'Saved: ${item.name} now opens your product at ${s.name}.',
        ),
      ),
    );
  }

  Future<String?> _askLink(BuildContext context, StoreDef? at, String? got) {
    final c = TextEditingController(text: got ?? '');
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(at == null ? 'Product link' : 'Link at ${at.name}'),
        content: TextField(
          key: const ValueKey('item-link-text'),
          controller: c,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: 'Share or copy it from the store’s app',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('item-link-save'),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _more(BuildContext context, StoreDef s) async {
    final o = list.optionOf(item);
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: StoreBadge(s, size: 30),
              title: Text('${item.name} at ${s.name}'),
            ),
            ListTile(
              key: const ValueKey('store-more-link'),
              leading: const Icon(Icons.link_rounded),
              title: const Text('Save my product link'),
              subtitle: const Text('Copy it in the store’s app first'),
              onTap: () => Navigator.pop(c, 'link'),
            ),
            ListTile(
              key: const ValueKey('store-more-price'),
              leading: const Icon(Icons.sell_outlined),
              title: Text(
                o?.priceAt(s.id) == null
                    ? 'What it costs there'
                    : 'Price: ${money(o!.priceAt(s.id))}',
              ),
              onTap: () => Navigator.pop(c, 'price'),
            ),
            if (o?.links[s.id] != null)
              ListTile(
                leading: const Icon(Icons.link_off_rounded),
                title: const Text('Forget my product link'),
                onTap: () => Navigator.pop(c, 'unlink'),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (v) {
      case 'link':
        await _paste(context, s);
      case 'unlink':
        final o = list.optionOf(item);
        if (o != null) await list.saveOption(item.name, o.withLink(s.id, null));
      case 'price':
        final c = TextEditingController(
          text: o?.priceAt(s.id)?.toStringAsFixed(2) ?? '',
        );
        final p = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text('Price at ${s.name}'),
            content: TextField(
              key: const ValueKey('store-price'),
              controller: c,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(prefixText: '\$'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const ValueKey('store-price-save'),
                onPressed: () => Navigator.pop(d, c.text),
                child: const Text('Save'),
              ),
            ],
          ),
        );
        if (p != null) await list.setPrice(item, s.id, parsePrice(p));
    }
  }
}

class _StoreChip extends StatelessWidget {
  const _StoreChip({
    required this.store,
    required this.saved,
    required this.price,
    required this.best,
    required this.onOpen,
    required this.onMore,
  });
  final StoreDef store;
  final bool saved;
  final double? price;
  final bool best;
  final VoidCallback onOpen;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final c = Color(store.color);
    return Material(
      color: c.withValues(alpha: best ? 0.22 : 0.1),
      shape: StadiumBorder(
        side: BorderSide(color: c.withValues(alpha: best ? 0.9 : 0.35)),
      ),
      child: InkWell(
        key: ValueKey('buy-at-${store.id}'),
        customBorder: const StadiumBorder(),
        onTap: onOpen,
        onLongPress: onMore,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 4, 2, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StoreBadge(store),
              const SizedBox(width: 6),
              Text(
                store.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (saved) ...[
                const SizedBox(width: 3),
                Icon(Icons.star_rounded, size: 15, color: c),
              ],
              if (price != null) ...[
                const SizedBox(width: 5),
                Text(
                  money(price),
                  style: TextStyle(
                    fontWeight: best ? FontWeight.w800 : FontWeight.w500,
                    color: best ? c : null,
                  ),
                ),
              ],
              SizedBox(
                width: 28,
                height: 28,
                child: IconButton(
                  key: ValueKey('buy-more-${store.id}'),
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  tooltip: 'Link or price',
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: onMore,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ running low

/// At the top of the list: things you buy that are probably running low.
/// + adds one, × hides it for a few days.
class RunningLow extends StatelessWidget {
  const RunningLow({super.key, required this.list});
  final ShoppingList list;

  @override
  Widget build(BuildContext context) {
    final low = list.runningLow;
    if (low.isEmpty) return const SizedBox.shrink();
    const amber = Color(0xFFE0A526);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        elevation: 0,
        color: amber.withValues(alpha: 0.13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.inventory_2_outlined, color: amber, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Running low?',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final x in low.take(12))
                    InputChip(
                      key: ValueKey('low-${x.name}'),
                      shape: const StadiumBorder(),
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: Text('${x.name} · ${_every(x.every)}'),
                      onPressed: () =>
                          list.add(x.name, section: _sectionFor(list, x.name)),
                      deleteIcon: const Icon(Icons.close_rounded, size: 16),
                      deleteButtonTooltipMessage: 'Not yet',
                      onDeleted: () => list.snooze(x.name),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The section an item was in last time it was on the list (Trash and
/// done items count), else none.
String _sectionFor(ShoppingList list, String name) =>
    list.items
        .where((i) => knownKey(i.name) == knownKey(name))
        .firstOrNull
        ?.section ??
    '';

String _every(int? days) {
  if (days == null) return 'sometimes';
  if (days < 14) return 'every ~$days days';
  if (days < 60) return 'every ~${(days / 7).round()} wk';
  return 'every ~${(days / 30).round()} mo';
}

// ------------------------------------------------------------ usuals

/// Things you buy: tick the ones you need, Add. Also saves new usuals and
/// how often you buy each.
Future<void> showUsuals(BuildContext context, ShoppingList list) async {
  final picked = <String>{};
  final add = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final all = list.usuals;
        return SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.8,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Row(
                    children: [
                      Text(
                        'My usuals',
                        style: Theme.of(c).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      FilledButton(
                        key: const ValueKey('usuals-add'),
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                        ),
                        onPressed: picked.isEmpty
                            ? null
                            : () async {
                                for (final n in picked) {
                                  await list.add(
                                    n,
                                    section: _sectionFor(list, n),
                                  );
                                }
                                if (c.mounted) Navigator.pop(c);
                              },
                        child: Text(
                          picked.isEmpty ? 'Add' : 'Add ${picked.length}',
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'What you need from the things you buy. They learn how '
                    'often you buy them, and show under Running low when '
                    'it’s about time.',
                    style: TextStyle(
                      color: Theme.of(c).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    key: const ValueKey('usual-new'),
                    controller: add,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Save a usual (towels, detergent…)',
                      suffixIcon: IconButton(
                        key: const ValueKey('usual-new-save'),
                        icon: const Icon(Icons.bookmark_add_outlined),
                        onPressed: () async {
                          await list.addUsual(add.text);
                          add.clear();
                          set(() {});
                        },
                      ),
                    ),
                    onSubmitted: (v) async {
                      await list.addUsual(v);
                      add.clear();
                      set(() {});
                    },
                  ),
                ),
                Expanded(
                  child: all.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Tick things off as you buy them and they '
                              'show up here.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView(
                          children: [
                            for (final x in all)
                              CheckboxListTile(
                                key: ValueKey('usual-${x.name}'),
                                value: picked.contains(x.name),
                                onChanged: (v) => set(
                                  () => v == true
                                      ? picked.add(x.name)
                                      : picked.remove(x.name),
                                ),
                                title: Text(x.name),
                                subtitle: Text(
                                  [
                                    if (x.times > 0) 'bought ${x.times}×',
                                    _every(x.every),
                                    if (x.dueIn != null)
                                      x.dueIn! <= 0
                                          ? 'probably due'
                                          : 'due in ${x.dueIn} d',
                                  ].join(' · '),
                                ),
                                secondary: PopupMenuButton<int>(
                                  tooltip: 'How often',
                                  icon: const Icon(Icons.schedule_rounded),
                                  onSelected: (d) async {
                                    if (d == -1) {
                                      await list.forgetUsual(x.name);
                                    } else {
                                      await list.setEvery(
                                        x.name,
                                        d == 0 ? null : d,
                                      );
                                    }
                                    set(() {});
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 0,
                                      child: Text('Learn it from me'),
                                    ),
                                    PopupMenuItem(
                                      value: 7,
                                      child: Text('Every week'),
                                    ),
                                    PopupMenuItem(
                                      value: 14,
                                      child: Text('Every 2 weeks'),
                                    ),
                                    PopupMenuItem(
                                      value: 30,
                                      child: Text('Every month'),
                                    ),
                                    PopupMenuItem(
                                      value: 60,
                                      child: Text('Every 2 months'),
                                    ),
                                    PopupMenuItem(
                                      value: 90,
                                      child: Text('Every 3 months'),
                                    ),
                                    PopupMenuItem(
                                      value: -1,
                                      child: Text('Forget it'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  add.dispose();
}

// ------------------------------------------------------------ recipes

/// Add a recipe's ingredients: one of your Food recipes, or a recipe
/// page's link. Untick what you have, Add.
Future<void> showRecipeAdd(BuildContext context, ShoppingList list) async {
  final store = StoreScope.read(context);
  final food = NutritionStore.of(store);
  final link = TextEditingController();
  String? name;
  var ings = <String>[];
  final picked = <String>{};
  var busy = false;
  String? error;
  var section = list.sections.contains('Grocery') ? 'Grocery' : '';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        void use(String n, List<String> l) => set(() {
          name = n;
          ings = l;
          picked
            ..clear()
            ..addAll(l);
          error = null;
        });
        Future<void> fetch() async {
          final u = linkIn(link.text) ?? Uri.tryParse(link.text.trim());
          if (u == null || !u.hasScheme) {
            set(() => error = 'Paste the recipe page’s link.');
            return;
          }
          set(() => busy = true);
          try {
            final r = await fetchRecipe(u);
            if (r == null || r.ingredients.isEmpty) {
              set(() => error = 'Couldn’t find ingredients on that page.');
            } else {
              use(r.name, r.ingredients);
            }
          } catch (_) {
            set(() => error = 'Couldn’t open that page. Are you online?');
          } finally {
            if (c.mounted) set(() => busy = false);
          }
        }

        final recipes = food.recipes;
        return SizedBox(
          height: MediaQuery.sizeOf(c).height * 0.85,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
                Text(
                  name == null ? 'Shop for a recipe' : name!,
                  style: Theme.of(c).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (name == null) ...[
                  TextField(
                    key: const ValueKey('recipe-link'),
                    controller: link,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: 'Recipe link',
                      hintText: 'Paste a recipe page (most sites work)',
                      errorText: error,
                      suffixIcon: busy
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              key: const ValueKey('recipe-get'),
                              icon: const Icon(Icons.arrow_forward_rounded),
                              onPressed: fetch,
                            ),
                    ),
                    onSubmitted: (_) => fetch(),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Paste'),
                      onPressed: () async {
                        final t =
                            (await Clipboard.getData('text/plain'))?.text ?? '';
                        link.text = t;
                        await fetch();
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Your recipes', style: Theme.of(c).textTheme.titleSmall),
                  if (recipes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Recipes you save in the Food journal show here.',
                        style: TextStyle(
                          color: Theme.of(c).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  for (final r in recipes)
                    ListTile(
                      key: ValueKey('recipe-mine-${r.name}'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.menu_book_rounded),
                      title: Text(r.name),
                      onTap: () => use(r.name, [
                        for (final i in food.itemsOf(r.id)) i.food.name,
                      ]),
                    ),
                ] else ...[
                  Text(
                    'Untick what you already have.',
                    style: TextStyle(
                      color: Theme.of(c).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  for (final i in ings)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: picked.contains(i),
                      onChanged: (v) => set(
                        () => v == true ? picked.add(i) : picked.remove(i),
                      ),
                      title: Text(i),
                    ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: section,
                    decoration: const InputDecoration(labelText: 'Section'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('No section'),
                      ),
                      for (final s in list.sections)
                        DropdownMenuItem(value: s, child: Text(s)),
                    ],
                    onChanged: (v) => section = v ?? '',
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => set(() => name = null),
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('recipe-add'),
                          style: FilledButton.styleFrom(
                            shape: const StadiumBorder(),
                          ),
                          onPressed: picked.isEmpty
                              ? null
                              : () async {
                                  for (final i in ings) {
                                    if (!picked.contains(i)) continue;
                                    await list.add(
                                      i,
                                      section: section,
                                      ref: 'recipe:$name',
                                      asIs: true,
                                    );
                                  }
                                  if (c.mounted) Navigator.pop(c);
                                },
                          child: Text(
                            'Add ${picked.length} to the list',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
  link.dispose();
}
