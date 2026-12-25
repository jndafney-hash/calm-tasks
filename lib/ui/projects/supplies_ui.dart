import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/blocks.dart';
import '../../core/models.dart';
import '../../core/shop_options.dart' show money, parsePrice;
import '../../core/shopping.dart';
import '../../core/supplies.dart';
import '../../data/shopping_list.dart';
import '../../platform/links.dart';
import '../../platform/price_search.dart';
import '../settings/test_run_link.dart';
import '../store_scope.dart';
import '../tools/link_import_screen.dart';
import '../tools/shop_extras.dart' show StoresScreen;

IconData roleIcon(SupplyRole r) => switch (r) {
  SupplyRole.materials => Icons.category_outlined,
  SupplyRole.tools => Icons.handyman_outlined,
  SupplyRole.furniture => Icons.chair_outlined,
  SupplyRole.equipment => Icons.precision_manufacturing_outlined,
};

/// The project's section in Shopping, named like #shopping does it.
String projectSection(TaskList p) => 'Project › ${p.name}';

/// The field's name: yours, else Materials / Tools / Furniture / Equipment.
String supplyTitle(ProjectBlock b) => b.label.trim().isNotEmpty
    ? b.label.trim()
    : roleLabel(b.role ?? SupplyRole.materials);

/// Asks which field to add (ones not there yet) and what to call it.
Future<ProjectBlock?> pickSupplyBlock(
  BuildContext context,
  TaskList project,
  List<ProjectBlock> blocks,
) async {
  final have = {
    for (final b in blocks)
      if (b.kind == BlockKind.supplies) b.role,
  };
  final role = await showModalBottomSheet<SupplyRole>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in SupplyRole.values)
            ListTile(
              key: ValueKey('supply-role-${r.name}'),
              leading: Icon(roleIcon(r)),
              title: Text(roleLabel(r)),
              subtitle: Text(switch (r) {
                SupplyRole.materials => 'What it’s made of (clay, filament…)',
                SupplyRole.tools => 'Hand tools and gadgets',
                SupplyRole.furniture => 'Tables, shelves, chairs',
                SupplyRole.equipment => 'Big machines (kiln, printer…)',
              }),
              enabled: !have.contains(r),
              onTap: () => Navigator.pop(c, r),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
  if (role == null || !context.mounted) return null;
  final label = await askSupplyLabel(context, project.name, role);
  if (label == null) return null;
  return ProjectBlock(BlockKind.supplies, role: role, label: label);
}

/// What to call the field: suggestions for the project, or your own.
Future<String?> askSupplyLabel(
  BuildContext context,
  String project,
  SupplyRole role, {
  String initial = '',
}) async {
  final c = TextEditingController(
    text: initial.isNotEmpty ? initial : (suggestLabel(project, role) ?? ''),
  );
  final v = await showDialog<String>(
    context: context,
    builder: (x) => StatefulBuilder(
      builder: (x, set) => AlertDialog(
        title: Text('Name the ${roleLabel(role).toLowerCase()}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('supply-label'),
              controller: c,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: roleLabel(role),
                helperText: 'Also its subsection in Shopping',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final s in {roleLabel(role), ?suggestLabel(project, role)})
                  ActionChip(
                    label: Text(s),
                    onPressed: () => set(() => c.text = s),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(x),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('supply-label-save'),
            onPressed: () => Navigator.pop(x, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  if (v == null) return null;
  return v.isEmpty ? roleLabel(role) : v;
}

/// A project's field: what's needed, how much, the listing you picked
/// (picture, store, price) and the total. Find and compare adds more.
class SuppliesSliver extends StatelessWidget {
  const SuppliesSliver({super.key, required this.project, required this.block});
  final TaskList project;
  final ProjectBlock block;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final list = ShoppingList.of(store);
    final role = block.role ?? SupplyRole.materials;
    final label = supplyTitle(block);
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        final items = list.supplies(project.id, role);
        // The project or the field got a new name: its items follow.
        if (items.any(
          (i) => i.section != projectSection(project) || i.sub != label,
        )) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => list.relabel(
              project.id,
              role,
              section: projectSection(project),
              label: label,
            ),
          );
        }
        final scheme = Theme.of(context).colorScheme;
        final color = Color(project.color);
        var total = 0.0;
        var priced = 0;
        for (final i in items.where((i) => !i.done)) {
          final p = i.offer?.price;
          if (p != null) {
            total += p * i.qty;
            priced++;
          }
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          sliver: SliverList.list(
            children: [
              for (final i in items) SupplyRow(item: i, color: color),
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: TextField(
                        key: ValueKey('supply-add-${role.name}'),
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Add to ${label.toLowerCase()}',
                          prefixIcon: Icon(Icons.add_rounded, color: color),
                        ),
                        onSubmitted: (t) {
                          if (t.trim().isEmpty) return;
                          list.addSupply(
                            project.id,
                            role,
                            name: t,
                            section: projectSection(project),
                            label: label,
                          );
                        },
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: ValueKey('supply-find-${role.name}'),
                    onPressed: () =>
                        Navigator.of(context)
                            .push(SupplySearchScreen.route(project, block)),
                    icon: const Icon(Icons.travel_explore_rounded, size: 18),
                    label: const Text('Find & compare'),
                  ),
                  IconButton(
                    key: ValueKey('supply-import-${role.name}'),
                    tooltip: 'Import from a link',
                    color: color,
                    icon: const Icon(Icons.add_link_rounded),
                    onPressed: () async {
                      final picks = await LinkImportScreen.open(
                        context,
                        where: label,
                      );
                      if (picks == null || picks.isEmpty) return;
                      await list.addImported(
                        picks,
                        project: project.id,
                        role: role,
                        section: projectSection(project),
                        label: label,
                      );
                    },
                  ),
                ],
              ),
              if (priced > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                  child: Text(
                    'About ${money(total)} for $priced '
                    '${priced == 1 ? 'thing' : 'things'} still to buy',
                    key: ValueKey('supply-total-${role.name}'),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// One thing a project needs: tick it when you have it.
class SupplyRow extends StatelessWidget {
  const SupplyRow({super.key, required this.item, required this.color});
  final ShopItem item;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final list = ShoppingList.of(StoreScope.of(context));
    final scheme = Theme.of(context).colorScheme;
    final o = item.offer;
    return InkWell(
      key: ValueKey('supply-${item.id}'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => editSupply(context, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Checkbox(value: item.done, onChanged: (_) => list.toggle(item.id)),
            if (o != null && o.image.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: OfferImage(o.image, size: 40),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      decoration: item.done ? TextDecoration.lineThrough : null,
                      color: item.done ? scheme.onSurfaceVariant : null,
                    ),
                  ),
                  if (item.need.isNotEmpty || item.qty > 1 || o != null)
                    Text(
                      [
                        if (item.need.isNotEmpty) 'Need ${item.need}',
                        if (item.qty > 1) '×${item.qty}',
                        if (o != null && o.store.isNotEmpty) o.store,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (o?.price != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Text(
                  money(o!.price! * item.qty),
                  style: TextStyle(fontWeight: FontWeight.w700, color: color),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A listing's picture from the web (a box if it won't load).
class OfferImage extends StatelessWidget {
  const OfferImage(this.url, {super.key, this.size = 56});
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      width: size,
      height: size,
      child:
          url.startsWith('https://') &&
              !Platform.environment.containsKey('FLUTTER_TEST')
          ? Image.network(
              url,
              fit: BoxFit.cover,
              cacheWidth: (size * 3).round(),
              errorBuilder: (c, e, s) => _box(c),
            )
          : _box(context),
    ),
  );

  Widget _box(BuildContext context) => Container(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: const Icon(Icons.image_outlined, size: 18),
  );
}

/// Change how much you need, the price, or open / remove it.
Future<void> editSupply(BuildContext context, ShopItem item) async {
  final list = ShoppingList.of(StoreScope.read(context));
  final need = TextEditingController(text: item.need);
  final price = TextEditingController(
    text: item.offer?.price?.toStringAsFixed(2) ?? '',
  );
  var qty = item.qty;
  final o = item.offer;
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(c).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (o != null && o.image.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: OfferImage(o.image, size: 64),
                  ),
                Expanded(
                  child: Text(
                    item.name,
                    style: Theme.of(c).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('supply-need'),
              controller: need,
              decoration: const InputDecoration(
                labelText: 'How much is needed',
                hintText: '2 lb, 4 blocks, 1 spool…',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('How many to buy'),
                const Spacer(),
                IconButton(
                  onPressed: qty > 1 ? () => set(() => qty--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Text('$qty', key: const ValueKey('supply-qty')),
                IconButton(
                  key: const ValueKey('supply-qty-up'),
                  onPressed: qty < 99 ? () => set(() => qty++) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            TextField(
              key: const ValueKey('supply-price'),
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Price each',
                prefixText: '\$',
                helperText: o != null && o.store.isNotEmpty
                    ? 'At ${o.store}'
                    : null,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (o != null && o.link.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(c, 'open'),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Open listing'),
                  ),
                TextButton.icon(
                  key: const ValueKey('supply-remove'),
                  onPressed: () => Navigator.pop(c, 'remove'),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Remove'),
                ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('supply-save'),
                  onPressed: () => Navigator.pop(c, 'save'),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  final n = need.text, p = parsePrice(price.text);
  Future<void>.delayed(const Duration(seconds: 1), () {
    need.dispose();
    price.dispose();
  });
  switch (action) {
    case 'open':
      await Links.open(Uri.parse(o!.link));
    case 'remove':
      await list.remove(item.id);
    case 'save':
      await list.update(
        item.id,
        (i) => i.copyWith(
          need: n.trim(),
          qty: qty,
          offer: Offer(
            title: o?.title ?? i.name,
            store: o?.store ?? '',
            price: p,
            link: o?.link ?? '',
            image: o?.image ?? '',
            rating: o?.rating,
          ),
          clearOffer: o == null && p == null,
        ),
      );
  }
}

/// Search for something the project needs: prices from many stores (with
/// a Google Shopping key), your brands first and skipped brands gone,
/// your stores marked; or open your stores' own searches side by side.
class SupplySearchScreen extends StatefulWidget {
  const SupplySearchScreen({
    super.key,
    required this.project,
    required this.block,
    this.query,
  });
  final TaskList project;
  final ProjectBlock block;

  /// Search for this right away (e.g. a Clay Library color).
  final String? query;

  static Route<void> route(TaskList p, ProjectBlock b, {String? query}) =>
      MaterialPageRoute(
        builder: (_) => SupplySearchScreen(project: p, block: b, query: query),
      );

  @override
  State<SupplySearchScreen> createState() => _SupplySearchScreenState();
}

class _SupplySearchScreenState extends State<SupplySearchScreen> {
  late final _q = TextEditingController(
    text: widget.query ?? supplyTitle(widget.block),
  );

  @override
  void initState() {
    super.initState();
    if (widget.query != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search();
      });
    }
  }

  List<Offer>? _results;
  String? _error;
  bool _busy = false;
  bool _onlyMine = false;

  String get _label => supplyTitle(widget.block);
  SupplyRole get _role => widget.block.role ?? SupplyRole.materials;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final ps = PriceSearch.of(StoreScope.read(context));
    if (!ps.hasKey || _q.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await ps.search(_q.text);
      if (mounted) setState(() => _results = r);
    } on HttpException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.message == '401'
              ? 'The Google Shopping key wasn’t accepted.'
              : e.message == '429'
              ? ps.keyOf(PriceService.serper) == null
                    ? 'This month’s free searches are used up. Add a backup '
                          'key (the key button) to keep searching.'
                    : 'This month’s free searches are used up on both.'
              : 'Couldn’t search (${e.message}).',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn’t search: offline?');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(Offer? o) async {
    final list = ShoppingList.of(StoreScope.read(context));
    final need = TextEditingController();
    var qty = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(
        builder: (x, set) => AlertDialog(
          title: Text('Add to ${_label.toLowerCase()}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(o?.title ?? _q.text.trim()),
              TextField(
                key: const ValueKey('offer-need'),
                controller: need,
                decoration: const InputDecoration(
                  labelText: 'How much is needed (optional)',
                  hintText: '2 lb, 4 blocks…',
                ),
              ),
              Row(
                children: [
                  const Text('How many'),
                  const Spacer(),
                  IconButton(
                    onPressed: qty > 1 ? () => set(() => qty--) : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Text('$qty'),
                  IconButton(
                    onPressed: () => set(() => qty++),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(x, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('offer-add-save'),
              onPressed: () => Navigator.pop(x, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    final n = need.text;
    Future<void>.delayed(const Duration(seconds: 1), need.dispose);
    if (ok != true || !mounted) return;
    await list.addSupply(
      widget.project.id,
      _role,
      name: o?.title ?? _q.text.trim(),
      section: projectSection(widget.project),
      label: _label,
      need: n,
      qty: qty,
      offer: o,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added to ${widget.project.name} › $_label (and Shopping)',
        ),
      ),
    );
  }

  Future<void> _keyDialog() async {
    final ps = PriceSearch.of(StoreScope.read(context));
    final c = TextEditingController(text: ps.keyOf(PriceService.serpApi) ?? '');
    final b = TextEditingController(text: ps.keyOf(PriceService.serper) ?? '');
    String used(PriceService s) =>
        '${s.label}: ${ps.usedThisMonth(s)} this month'
        '${ps.isOut(s) ? ' (used up)' : ''}';
    final v = await showDialog<(String, String)>(
      context: context,
      builder: (x) => AlertDialog(
        title: const Text('Live prices'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Prices, pictures and stores come from Google Shopping '
                'through SerpApi. Make a free account at serpapi.com (it has '
                'a free number of searches a month) and paste your API key. '
                'Only what you search is sent; the keys stay on this phone.',
              ),
              TextField(
                key: const ValueKey('serp-key'),
                controller: c,
                decoration: const InputDecoration(labelText: 'SerpApi key'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Backup (optional): a free serper.dev key. It’s used only '
                'when SerpApi’s searches for the month run out.',
              ),
              TextField(
                key: const ValueKey('serper-key'),
                controller: b,
                decoration: const InputDecoration(
                  labelText: 'Serper key (backup)',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${used(PriceService.serpApi)} · ${used(PriceService.serper)}\n'
                'Searches you’ve made before are remembered for 7 days and '
                'don’t count again.',
                key: const ValueKey('price-usage'),
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(x).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Links.open(Uri.parse('https://serpapi.com')),
            child: const Text('serpapi.com'),
          ),
          TextButton(
            onPressed: () => Links.open(Uri.parse('https://serper.dev')),
            child: const Text('serper.dev'),
          ),
          FilledButton(
            key: const ValueKey('serp-key-save'),
            onPressed: () => Navigator.pop(x, (c.text, b.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), () {
      c.dispose();
      b.dispose();
    });
    if (v == null) return;
    if (v.$1.trim() != (ps.keyOf(PriceService.serpApi) ?? '')) {
      await ps.setKeyOf(PriceService.serpApi, v.$1);
    }
    if (v.$2.trim() != (ps.keyOf(PriceService.serper) ?? '')) {
      await ps.setKeyOf(PriceService.serper, v.$2);
    }
    if (mounted) setState(() {});
    await _search();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final list = ShoppingList.of(store);
    final ps = PriceSearch.of(store);
    final scheme = Theme.of(context).colorScheme;
    final topic = brandTopic(_q.text, label: _label);
    final prefs = list.brandsFor(topic);
    final myStores = list.stores;
    final brands = {
      ...prefs.prefer,
      ...topBrands(_q.text, label: _label),
      ...prefs.avoid,
    }.toList();
    final ranked = rankOffers(
      _results ?? const [],
      brands: prefs,
      myStores: [for (final s in myStores) s.name],
      onlyMine: _onlyMine,
    );
    final best = bestPrice(ranked);
    // With a brand you prefer, your stores' searches include it.
    final storeQuery = [
      if (prefs.prefer.isNotEmpty) prefs.prefer.first,
      _q.text.trim(),
    ].join(' ');
    return Scaffold(
      appBar: AppBar(
        title: Text('Find $_label'),
        actions: [
          IconButton(
            tooltip: 'My stores',
            icon: const Icon(Icons.storefront_rounded),
            onPressed: () => Navigator.of(context).push(StoresScreen.route()),
          ),
          IconButton(
            key: const ValueKey('serp-key-button'),
            tooltip: 'Live prices',
            icon: Icon(ps.hasKey ? Icons.key_rounded : Icons.key_off_outlined),
            onPressed: _keyDialog,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          TextField(
            key: const ValueKey('supply-search'),
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search (e.g. polymer clay white)',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: _search,
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _search(),
          ),
          if (brands.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Brands · tap: prefer ★, again: skip, again: either',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final b in brands)
                  FilterChip(
                    key: ValueKey('brand-$b'),
                    avatar: prefs.prefer.contains(b)
                        ? const Icon(Icons.star_rounded, size: 18)
                        : prefs.avoid.contains(b)
                        ? const Icon(Icons.block_rounded, size: 18)
                        : null,
                    showCheckmark: false,
                    selected: prefs.prefer.contains(b),
                    label: Text(
                      b,
                      style: prefs.avoid.contains(b)
                          ? const TextStyle(
                              decoration: TextDecoration.lineThrough,
                            )
                          : null,
                    ),
                    onSelected: (_) => list.setBrands(topic, prefs.cycle(b)),
                  ),
                ActionChip(
                  key: const ValueKey('brand-add'),
                  avatar: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Brand'),
                  onPressed: () async {
                    final c = TextEditingController();
                    final v = await showDialog<String>(
                      context: context,
                      builder: (x) => AlertDialog(
                        title: const Text('A brand you like'),
                        content: TextField(
                          key: const ValueKey('brand-name'),
                          controller: c,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                        ),
                        actions: [
                          FilledButton(
                            key: const ValueKey('brand-name-save'),
                            onPressed: () => Navigator.pop(x, c.text.trim()),
                            child: const Text('Prefer it'),
                          ),
                        ],
                      ),
                    );
                    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
                    if (v != null && v.isNotEmpty) {
                      await list.setBrands(
                        topic,
                        BrandPrefs(
                          prefer: [...prefs.prefer.where((x) => x != v), v],
                          avoid: [...prefs.avoid.where((x) => x != v)],
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          // Your stores, side by side: each opens its own search.
          Text(
            'Compare at your stores',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in myStores)
                ActionChip(
                  key: ValueKey('store-search-${s.id}'),
                  avatar: Icon(
                    Icons.storefront_rounded,
                    size: 18,
                    color: Color(s.color),
                  ),
                  label: Text(s.name),
                  onPressed: () => Links.open(s.searchUri(storeQuery)),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_business_outlined, size: 18),
                label: const Text('Stores'),
                onPressed: () =>
                    Navigator.of(context).push(StoresScreen.route()),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('supply-add-plain'),
              onPressed: _q.text.trim().isEmpty ? null : () => _add(null),
              icon: const Icon(Icons.playlist_add_rounded),
              label: Text(
                'Add “${_q.text.trim()}” and price it later',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const Divider(height: 24),
          if (!ps.hasKey)
            Card(
              child: ListTile(
                key: const ValueKey('serp-banner'),
                leading: const Icon(Icons.price_check_rounded),
                title: const Text('See prices from many stores here'),
                subtitle: const Text(
                  'Add a free Google Shopping key (SerpApi): pictures, '
                  'prices and stores, cheapest first.',
                ),
                onTap: _keyDialog,
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    _results == null
                        ? 'Search to compare prices'
                        : '${ranked.length} listings',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                FilterChip(
                  key: const ValueKey('only-my-stores'),
                  label: const Text('My stores only'),
                  selected: _onlyMine,
                  onSelected: (v) => setState(() => _onlyMine = v),
                ),
              ],
            ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_error!, style: TextStyle(color: scheme.error)),
              ),
            if (_results != null && _results!.isNotEmpty)
              if (ps.savedAt(_q.text) case final at?
                  when store.now.difference(at).inHours >= 24)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '~ Saved prices from ${store.now.difference(at).inDays < 1 ? 'yesterday' : '${store.now.difference(at).inDays} days ago'}: '
                    'they may have changed. Search again in a few days for '
                    'fresh ones.',
                    key: const ValueKey('prices-saved-note'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF8A6200),
                    ),
                  ),
                ),
            for (final o in ranked)
              _OfferTile(
                offer: o,
                best: o.price != null && o.price == best,
                yours: brandIn(o.title, prefs.prefer) != null,
                myStore: myStores.any(
                  (s) => o.store.toLowerCase().contains(s.name.toLowerCase()),
                ),
                onAdd: () => _add(o),
              ),
          ],
          TestRunLink(page: 'Find supplies'),
        ],
      ),
    );
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({
    required this.offer,
    required this.best,
    required this.yours,
    required this.myStore,
    required this.onAdd,
  });
  final Offer offer;
  final bool best;
  final bool yours;
  final bool myStore;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tag(String t, Color c) => Container(
      margin: const EdgeInsets.only(right: 4, top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        t,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700),
      ),
    );
    return InkWell(
      key: ValueKey('offer-${offer.title}'),
      borderRadius: BorderRadius.circular(14),
      onTap: offer.link.isEmpty
          ? null
          : () => Links.open(Uri.parse(offer.link)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OfferImage(offer.image),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    offer.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      offer.store,
                      if (offer.rating != null) '★ ${offer.rating}',
                    ].where((s) => s.isNotEmpty).join(' · '),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Wrap(
                    children: [
                      if (best) tag('Best price', const Color(0xFF2E9E5B)),
                      if (yours) tag('Your brand', const Color(0xFFE0A526)),
                      if (myStore) tag('Your store', scheme.primary),
                    ],
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  offer.price == null ? 'No price' : money(offer.price),
                  style: offer.price == null
                      ? TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        )
                      : const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                ),
                if (perOunce(offer) case final per when per.isNotEmpty)
                  Text(
                    per,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                IconButton.filledTonal(
                  key: ValueKey('offer-add-${offer.title}'),
                  tooltip: 'Add',
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
