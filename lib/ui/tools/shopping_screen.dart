import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../projects/supplies_ui.dart' show OfferImage, roleIcon;
import '../../core/related.dart';
import '../../core/supplies.dart';
import '../related/related_card.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/shop_options.dart';
import '../../core/models.dart';
import '../../core/shopping.dart';
import '../../data/shopping_list.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import 'link_import_screen.dart';
import 'heb_check.dart';
import 'shop_extras.dart';
import 'shop_tabs.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../widgets/bubble_card.dart';
import '../widgets/check_circle.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';
import '../widgets/task_tile.dart' show swipeThreshold;
import '../voice.dart';

const walmartBlue = Color(0xFF0071DC);
const walmartYellow = Color(0xFFFFC220);

/// The shopping list. Items linked to a Walmart product go into the
/// Walmart cart with one button (Walmart's add-to-cart link).
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key, this.tabs});

  /// List | Packages (from [ShopTabs]).
  final PreferredSizeWidget? tabs;

  /// Opens Shopping on the list tab.
  static Route<void> route() => ShopTabs.route(0);

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final _add = TagTextController();
  final _focus = FocusNode();

  late final List<Draft> _drafts = [Draft.of(context, 'shopping.add', _add)];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts; // brings back unsent text
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _add.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(ShoppingList list) async {
    final t = _add.text;
    for (final d in _drafts) {
      d.sent();
    }
    _add.clear();
    await list.add(t);
    _focus.requestFocus();
  }

  Future<void> _send(ShoppingList list) async {
    final items = list.toSend;
    if (items.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final now = StoreScope.read(context).now;
    final ok = await Links.open(walmartCartUri(items));
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn’t open Walmart')),
      );
      return;
    }
    await list.markSent(items, now);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Sent ${items.length} item${items.length == 1 ? '' : 's'} to your '
          'Walmart cart. Tick them off as you get them.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ShoppingList.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final store = StoreScope.of(context);
        final mode = switch (store.pref('shop_store')) {
          'heb' => ShopStore.heb,
          'walmart' => ShopStore.walmart,
          _ => null,
        };
        final open = [
          for (final i in list.items)
            if (!i.done) i,
        ];
        // At a store: in aisle order, so you can walk it.
        if (mode != null) {
          String aisleOf(ShopItem i) => list.optionOf(i)?.aisle(mode) ?? '';
          open.sort(
            (a, b) => compareWalk(aisleOf(a), a.name, aisleOf(b), b.name),
          );
        }
        final priced = [for (final i in open) (list.optionOf(i), i.qty)];
        final heb = storeTotal(priced, ShopStore.heb);
        final wal = storeTotal(priced, ShopStore.walmart);
        final got = [
          for (final i in list.items)
            if (i.done) i,
        ];
        final unlinked = open.where((i) => i.walmartId == null).length;
        final send = list.toSend;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Shopping list'),
            bottom: widget.tabs,
            actions: [
              IconButton(
                key: const ValueKey('shop-import'),
                tooltip: 'Import from a link',
                icon: const Icon(Icons.add_link_rounded),
                onPressed: () async {
                  final picks = await LinkImportScreen.open(
                    context,
                    where: 'Shopping',
                  );
                  if (picks == null || picks.isEmpty) return;
                  await list.addImported(picks);
                },
              ),
              IconButton(
                key: const ValueKey('shop-stores'),
                tooltip: 'My stores',
                icon: const Icon(Icons.storefront_rounded),
                onPressed: () =>
                    Navigator.of(context).push(StoresScreen.route()),
              ),
              const TrashButton(section: TrashSection.shopping),
              if (got.isNotEmpty)
                TextButton(
                  onPressed: list.clearDone,
                  child: const Text('Clear checked'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              BubbleCard(
                tint: walmartBlue,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: Column(
                    children: [
                      TextField(
                        controller: _add,
                        focusNode: _focus,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(list),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: 'Add an item  (“2 milk”)',
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ?micSuffix(context, _add),
                              IconButton(
                                tooltip: 'Add',
                                icon: Icon(
                                  Icons.add_circle_rounded,
                                  color: walmartBlue,
                                ),
                                onPressed: () => _submit(list),
                              ),
                            ],
                          ),
                        ),
                      ),
                      TagSuggestions(controller: _add),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('shop-usuals'),
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => showUsuals(context, list),
                      icon: const Icon(Icons.bookmarks_outlined, size: 18),
                      label: const Text('My usuals'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('shop-recipe'),
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => showRecipeAdd(context, list),
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text('From a recipe'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              RunningLow(list: list),
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'both', label: Text('Compare')),
                        ButtonSegment(value: 'heb', label: Text('At H-E-B')),
                        ButtonSegment(
                          value: 'walmart',
                          label: Text('At Walmart'),
                        ),
                      ],
                      selected: {mode?.name ?? 'both'},
                      onSelectionChanged: (v) =>
                          store.setPref('shop_store', v.first),
                    ),
                  ),
                ],
              ),
              if (heb.priced > 0 || wal.priced > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: _Totals(heb: heb, walmart: wal, mode: mode),
                ),
              const SizedBox(height: 14),
              if (list.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Column(
                    children: [
                      const BubbleIcon(
                        icon: Icons.shopping_basket_outlined,
                        color: walmartBlue,
                        size: 84,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Nothing on the list',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Add what you need. Link items to Walmart products '
                        'once, then send the whole list to your cart.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              // No section first, then each section (folds with ▾).
              for (final i in open)
                if (i.section.isEmpty) _Row(item: i, list: list, mode: mode),
              for (final sec in list.sections) ...[
                _SectionHeader(
                  list: list,
                  name: sec,
                  count: open.where((i) => i.section == sec).length,
                  folded: list.folded.contains(sec),
                  mine: list.mySections.contains(sec),
                ),
                if (!list.folded.contains(sec)) ...[
                  for (final i in open)
                    if (i.section == sec && i.sub.isEmpty)
                      _Row(item: i, list: list, mode: mode),
                  // Subsections (a project's Clay, Tools…).
                  for (final sub in {
                    for (final i in open)
                      if (i.section == sec && i.sub.isNotEmpty) i.sub,
                  }) ...[
                    _SubHeader(
                      name: sub,
                      items: [
                        for (final i in open)
                          if (i.section == sec && i.sub == sub) i,
                      ],
                    ),
                    for (final i in open)
                      if (i.section == sec && i.sub == sub)
                        _Row(item: i, list: list, mode: mode),
                  ],
                ],
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('shop-add-section'),
                  onPressed: () async {
                    final n = await _askText(
                      context,
                      title: 'New section',
                      hint: 'Hardware store',
                    );
                    if (n != null) await list.addSection(n);
                  },
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('Add a section'),
                ),
              ),
              if (unlinked > 0 && open.length > unlinked)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Text(
                    '$unlinked not linked to Walmart yet: tap one to link it.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (got.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                  child: Text(
                    'Got it · ${got.length}',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                for (final i in got) _Row(item: i, list: list, mode: mode),
              ],
              TestRunLink(page: 'Shopping'),
            ],
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: send.isEmpty
              ? null
              : FloatingActionButton.extended(
                  backgroundColor: walmartBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  onPressed: () => _send(list),
                  icon: const Icon(Icons.shopping_cart_checkout_rounded),
                  label: Text('Send ${send.length} to Walmart cart'),
                ),
        );
      },
    );
  }
}

const hebRed = Color(0xFFDC2F2F);

Future<String?> _askText(
  BuildContext context, {
  required String title,
  String hint = '',
}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const ValueKey('shop-ask'),
        controller: c,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('shop-ask-ok'),
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Add'),
        ),
      ],
    ),
  ).then((v) => v == null || v.trim().isEmpty ? null : v.trim());
}

/// Icons and colors a section can wear.
const shopIcons = <IconData>[
  Icons.shopping_basket_rounded,
  Icons.local_grocery_store_rounded,
  Icons.eco_rounded,
  Icons.bakery_dining_rounded,
  Icons.egg_alt_rounded,
  Icons.set_meal_rounded,
  Icons.icecream_rounded,
  Icons.local_drink_rounded,
  Icons.cleaning_services_rounded,
  Icons.pets_rounded,
  Icons.medication_rounded,
  Icons.child_care_rounded,
  Icons.handyman_rounded,
  Icons.yard_rounded,
  Icons.checkroom_rounded,
  Icons.card_giftcard_rounded,
  Icons.palette_rounded,
  Icons.work_outline_rounded,
  Icons.event_rounded,
  Icons.checklist_rounded,
  Icons.inbox_rounded,
  Icons.star_rounded,
];
const shopColors = <Color>[
  Color(0xFF3DA35D), // green
  Color(0xFF0071DC), // Walmart blue
  Color(0xFFE07B5F), // coral
  Color(0xFFE0A526), // amber
  Color(0xFF8A6BBE), // purple
  Color(0xFFC0607A), // rose
  Color(0xFF2F8FBF), // teal blue
  Color(0xFF5E7C8C), // slate
  Color(0xFF9C6B3F), // brown
];

/// A section's look: yours if you picked one, else a sensible default
/// (Grocery green with a basket; project / list / appointment sections
/// by where they came from).
(IconData, Color) sectionLook(ShoppingList list, String name) {
  final s = list.styles[name];
  if (s != null) {
    return (
      shopIcons[s.$1.clamp(0, shopIcons.length - 1)],
      shopColors[s.$2.clamp(0, shopColors.length - 1)],
    );
  }
  final n = name.toLowerCase();
  if (n.startsWith('grocer')) return (shopIcons[0], shopColors[0]);
  if (n.startsWith('project ›')) {
    return (Icons.work_outline_rounded, shopColors[4]);
  }
  if (n.startsWith('appointment ›')) {
    return (Icons.event_rounded, shopColors[2]);
  }
  if (n.startsWith('list ›')) return (Icons.checklist_rounded, shopColors[6]);
  return (Icons.label_rounded, shopColors[1]);
}

/// Pick a section's icon and color.
Future<void> _styleSection(
  BuildContext context,
  ShoppingList list,
  String name,
) async {
  final (icon0, color0) = sectionLook(list, name);
  var icon = shopIcons.indexOf(icon0).clamp(0, shopIcons.length - 1);
  var color = shopColors.indexOf(color0).clamp(0, shopColors.length - 1);
  final ok = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, col) in shopColors.indexed)
                    GestureDetector(
                      key: ValueKey('shop-color-$i'),
                      onTap: () => set(() => color = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i == color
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, ic) in shopIcons.indexed)
                    InkWell(
                      key: ValueKey('shop-icon-$i'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => set(() => icon = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: i == icon
                              ? shopColors[color]
                              : shopColors[color].withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          ic,
                          color: i == icon ? Colors.white : shopColors[color],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('shop-style-save'),
                  style: FilledButton.styleFrom(
                    backgroundColor: shopColors[color],
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (ok == true) await list.setStyle(name, icon, color);
}

/// A section's title: ▾ folds it, + adds an item to it.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.list,
    required this.name,
    required this.count,
    required this.folded,
    required this.mine,
  });
  final ShoppingList list;
  final String name;
  final int count;
  final bool folded;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parts = name.split(' › ');
    final (icon, color) = sectionLook(list, name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
      child: Material(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: ValueKey('shop-section-$name'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => list.toggleFold(name),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
            child: Row(
              children: [
                // One bounce in when the list opens, then still.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.6, end: 1),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: Colors.white, size: 20),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        for (final (i, p) in parts.indexed) ...[
                          if (i > 0)
                            TextSpan(
                              text: '  ›  ',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          TextSpan(
                            text: p,
                            style: TextStyle(
                              fontSize: i == parts.length - 1 ? 16 : 13,
                              fontWeight: i == parts.length - 1
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: i == parts.length - 1
                                  ? null
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: folded ? -0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more_rounded, color: color),
                ),
                IconButton(
                  key: ValueKey('shop-section-add-$name'),
                  tooltip: 'Add to $name',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.add_rounded, size: 20, color: color),
                  onPressed: () async {
                    final t = await _askText(
                      context,
                      title: 'Add to $name',
                      hint: '2 milk',
                    );
                    if (t != null) await list.add(t, section: name);
                  },
                ),
                PopupMenuButton<String>(
                  key: ValueKey('shop-section-menu-$name'),
                  tooltip: 'More',
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: (v) => v == 'style'
                      ? _styleSection(context, list, name)
                      : list.removeSection(name),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'style',
                      child: Text('Icon & color'),
                    ),
                    if (mine || count == 0)
                      const PopupMenuItem(
                        value: 'remove',
                        child: Text('Remove section (items stay)'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.heb, required this.walmart, this.mode});
  final ({double total, int priced}) heb;
  final ({double total, int priced}) walmart;
  final ShopStore? mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget one(ShopStore s, ({double total, int priced}) t, bool best) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                storeName(s),
                style: TextStyle(
                  fontSize: 12.5,
                  color: s == ShopStore.heb ? hebRed : walmartBlue,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                t.priced == 0 ? '—' : money(t.total),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: best ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
              Text(
                '${t.priced} priced${best ? ' · cheaper' : ''}',
                style: TextStyle(
                  fontSize: 12,
                  color: best ? Colors.green.shade600 : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
    final both = heb.priced == walmart.priced && heb.priced > 0;
    final hebBest = both && heb.total < walmart.total;
    final walBest = both && walmart.total < heb.total;
    return Row(
      children: [
        if (mode != ShopStore.walmart) one(ShopStore.heb, heb, hebBest),
        if (mode != ShopStore.heb) one(ShopStore.walmart, walmart, walBest),
      ],
    );
  }
}

/// "H-E-B $3.48 · aisle 12" for one store, cheaper one in bold green.
class _StorePrice extends StatelessWidget {
  const _StorePrice({
    required this.option,
    required this.store,
    required this.qty,
    this.checked,
  });
  final DateTime? checked;
  final ShopOption option;
  final ShopStore store;
  final int qty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = option.price(store);
    final a = option.aisle(store);
    if (p == null && a.isEmpty) return const SizedBox.shrink();
    final best = option.cheaper == store;
    final total = p == null ? '' : money(p * qty);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${store == ShopStore.heb ? 'H-E-B' : 'Walmart'} ',
            style: TextStyle(
              color: store == ShopStore.heb ? hebRed : walmartBlue,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (total.isNotEmpty)
            TextSpan(
              text: total,
              style: TextStyle(
                fontWeight: best ? FontWeight.w800 : FontWeight.w500,
                color: best ? Colors.green.shade600 : null,
              ),
            ),
          if (a.isNotEmpty)
            TextSpan(
              text: '${total.isEmpty ? '' : ' · '}aisle $a',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          if (checked != null && p != null)
            TextSpan(
              text: ' · ${checkedLabel(checked!, DateTime.now())}',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
      style: const TextStyle(fontSize: 12.5),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.list, this.mode});

  final ShopItem item;
  final ShoppingList list;
  final ShopStore? mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linked = item.walmartId != null;
    final option = list.optionOf(item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey(item.id),
        direction: DismissDirection.endToStart,
        dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.delete_outline_rounded, color: scheme.error),
        ),
        onDismissed: (_) {
          final at = list.items.indexOf(item);
          list.remove(item.id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 10),
              content: Text('Removed ${item.name}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => list.restore(item, at),
              ),
            ),
          );
        },
        child: BubbleCard(
          tint: item.done ? scheme.outline : walmartBlue,
          strength: item.done ? 0.3 : 0.6,
          radius: 20,
          child: InkWell(
            onTap: () => showShopItem(context, item.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 8, 2),
              child: Row(
                children: [
                  CheckCircle(
                    done: item.done,
                    color: walmartBlue,
                    onTap: () => list.toggle(item.id),
                  ),
                  if (item.offer?.image.isNotEmpty ?? false)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: OfferImage(item.offer!.image, size: 40),
                    ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TagText(
                            item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              decoration: item.done
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: item.done ? scheme.onSurfaceVariant : null,
                            ),
                          ),
                          if (item.offer != null || item.need.isNotEmpty)
                            Text(
                              [
                                if (item.need.isNotEmpty) 'Need ${item.need}',
                                if (item.offer?.store.isNotEmpty ?? false)
                                  item.offer!.store,
                                if (item.offer?.price != null)
                                  money(item.offer!.price! * item.qty),
                              ].join(' · '),
                              key: ValueKey('shop-offer-${item.id}'),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          if (!item.done &&
                              (option == null ||
                                  ShopStore.values.every(
                                    (st) => option.aisle(st).isEmpty,
                                  )) &&
                              storeSectionOf(item.name).isNotEmpty)
                            Text(
                              storeSectionOf(item.name),
                              key: ValueKey('shop-section-${item.id}'),
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          if (option != null && !item.done) ...[
                            if (option.brand.isNotEmpty ||
                                option.size.isNotEmpty)
                              Text(
                                option.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            for (final st in ShopStore.values)
                              if (mode == null || mode == st)
                                _StorePrice(
                                  option: option,
                                  store: st,
                                  qty: item.qty,
                                  checked: list.checkedAt(item, st.name),
                                ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (item.qty > 1)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: walmartBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '×${item.qty}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: walmartBlue,
                        ),
                      ),
                    ),
                  if (!item.done && mode != ShopStore.walmart) ...[
                    const SizedBox(width: 6),
                    HebCheckButton(list: list, item: item),
                  ],
                  const SizedBox(width: 6),
                  Icon(
                    item.sentAt != null && !item.done
                        ? Icons.shopping_cart_rounded
                        : linked
                        ? Icons.link_rounded
                        : Icons.add_link_rounded,
                    size: 20,
                    color: linked
                        ? walmartBlue
                        : scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    semanticLabel: item.sentAt != null
                        ? 'In Walmart cart'
                        : linked
                        ? 'Linked to Walmart'
                        : 'Not linked',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edit one item: name, how many, its Walmart product.
Future<void> showShopItem(BuildContext context, String id) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(id: id),
    );

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.id});
  final String id;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final ShoppingList _list = ShoppingList.of(StoreScope.read(context));
  late final _name = TagTextController(text: _item?.name ?? '');
  final _link = TextEditingController();
  String? _linkError;

  ShopItem? get _item =>
      _list.items.where((i) => i.id == widget.id).firstOrNull;

  /// The task that put [i] here (its #shopping task).
  TaskItem? _fromTask(ShopItem i) {
    final r = i.ref;
    if (r == null || !r.startsWith('task:')) return null;
    final id = int.tryParse(r.substring(5));
    return id == null ? null : StoreScope.read(context).index.task(id);
  }

  @override
  void dispose() {
    _name.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final c = await Clipboard.getData(Clipboard.kTextPlain);
    if (c?.text != null) {
      _link.text = c!.text!;
      await _useLink();
    }
  }

  Future<void> _useLink() async {
    final id = walmartIdFrom(_link.text);
    if (id == null) {
      setState(() => _linkError = 'That isn’t a Walmart product link');
      return;
    }
    setState(() => _linkError = null);
    _link.clear();
    await _list.link(widget.id, id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _list,
      builder: (context, _) {
        final item = _item;
        if (item == null) return const SizedBox(height: 80);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(border: InputBorder.none),
                onSubmitted: (v) => _list.rename(item.id, v),
                onTapOutside: (_) => _list.rename(item.id, _name.text),
              ),
              TagSuggestions(controller: _name),
              TagsSection(
                controller: _name,
                onChanged: () => _list.rename(item.id, _name.text),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),

              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  // Its section: tap to move it.
                  PopupMenuButton<String>(
                    key: const ValueKey('item-section'),
                    tooltip: 'Section',
                    position: PopupMenuPosition.under,
                    onSelected: (v) => _list.moveTo(item.id, v),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: '', child: Text('No section')),
                      for (final sec in _list.sections)
                        PopupMenuItem(value: sec, child: Text(sec)),
                    ],
                    child: Chip(
                      shape: const StadiumBorder(),
                      avatar: Icon(
                        item.section.isEmpty
                            ? Icons.folder_outlined
                            : sectionLook(_list, item.section).$1,
                        size: 16,
                        color: item.section.isEmpty
                            ? null
                            : sectionLook(_list, item.section).$2,
                      ),
                      label: Text(
                        item.section.isEmpty
                            ? 'No section ▾'
                            : '${item.section} ▾',
                      ),
                    ),
                  ),
                  // Where it came from: open it.
                  if (item.ref?.startsWith('recipe:') ?? false)
                    Chip(
                      shape: const StadiumBorder(),
                      avatar: const Icon(Icons.menu_book_rounded, size: 16),
                      label: Text('For: ${item.ref!.substring(7)}'),
                    ),
                  if (_fromTask(item) case final t?)
                    ActionChip(
                      key: const ValueKey('item-from'),
                      shape: const StadiumBorder(),
                      avatar: const Icon(Icons.north_east_rounded, size: 16),
                      label: Text('From: ${t.title}'),
                      onPressed: () =>
                          Navigator.of(context)
                              .push(TaskDetailScreen.route(t.id)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              WhereToBuy(list: _list, item: item),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('How many'),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Fewer',
                    onPressed: item.qty > 1
                        ? () => _list.setQty(item.id, item.qty - 1)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${item.qty}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'More',
                    onPressed: () => _list.setQty(item.id, item.qty + 1),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const Divider(height: 28),
              _Options(list: _list, item: item),
              const Divider(height: 28),
              Row(
                children: [
                  const BubbleIcon(
                    icon: Icons.storefront_rounded,
                    color: walmartBlue,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.walmartId == null
                          ? 'Not linked to Walmart'
                          : 'Linked to Walmart item ${item.walmartId}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (item.walmartId == null) ...[
                Text(
                  '1. Find it on Walmart and tap Share → Copy link.\n'
                  '2. Come back and paste it here. Next time “${item.name}” '
                  'is linked by itself.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => Links.open(walmartSearchUri(item.name)),
                  icon: const Icon(Icons.search_rounded),
                  label: Text('Find “${item.name}” on Walmart'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  onSubmitted: (_) => _useLink(),
                  decoration: InputDecoration(
                    labelText: 'Walmart product link',
                    errorText: _linkError,
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      icon: const Icon(Icons.content_paste_rounded),
                      onPressed: _paste,
                    ),
                  ),
                ),
              ] else
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          Links.open(walmartProductUri(item.walmartId!)),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('See product'),
                    ),
                    TextButton(
                      onPressed: () => _list.link(item.id, null),
                      child: const Text('Unlink'),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                onPressed: () {
                  _list.remove(item.id);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove from list'),
              ),
              const SizedBox(height: 8),
              RelatedCard(ref: shopRef(item.id)),
            ],
          ),
        );
      },
    );
  }
}

/// The ways to buy this item (brand / size), each with H-E-B and Walmart
/// prices and aisles. Tap one to pick it; it's remembered for next time.
class _Options extends StatelessWidget {
  const _Options({required this.list, required this.item});
  final ShoppingList list;
  final ShopItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = list.productOf(item).options;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Which one',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (options.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Add the brands and sizes you buy (say, a gallon and a half '
              'gallon) with each store’s price and aisle. The list then '
              'shows which store is cheaper and where to find it.',
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ),
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: o.id == item.optionId
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () =>
                    list.choose(item.id, o.id == item.optionId ? null : o.id),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    children: [
                      Icon(
                        o.id == item.optionId
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 10),
                      if (o.image.isNotEmpty) ...[
                        OfferImage(o.image, size: 48),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            _StorePrice(
                              option: o,
                              store: ShopStore.heb,
                              qty: item.qty,
                            ),
                            _StorePrice(
                              option: o,
                              store: ShopStore.walmart,
                              qty: item.qty,
                            ),
                            // Other stores (yours, or from an imported link).
                            for (final e in o.prices.entries)
                              Text(
                                '${list.stores.where((x) => x.id == e.key).firstOrNull?.name ?? o.names[e.key] ?? e.key} '
                                '${money(e.value * item.qty)}'
                                '${o.cheapest?.$1 == e.key ? ' · cheapest' : ''}',
                                style: TextStyle(
                                  fontWeight: o.cheapest?.$1 == e.key
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: o.cheapest?.$1 == e.key
                                      ? Colors.green.shade600
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit option',
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => editShopOption(
                          context,
                          list: list,
                          item: item,
                          existing: o,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () =>
                    editShopOption(context, list: list, item: item),
                icon: const Icon(Icons.add_rounded),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('Add an option'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('option-import'),
                onPressed: () async {
                  final picks = await LinkImportScreen.open(
                    context,
                    where: item.name,
                    qty: false,
                  );
                  if (picks == null || picks.isEmpty) return;
                  await list.importOptions(item, [for (final p in picks) p.$1]);
                },
                icon: const Icon(Icons.add_link_rounded),
                label: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('From a link'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Add or edit one option: brand, size, and each store's price and aisle.
Future<void> editShopOption(
  BuildContext context, {
  required ShoppingList list,
  required ShopItem item,
  ShopOption? existing,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => _OptionEditor(list: list, item: item, existing: existing),
  ),
);

class _OptionEditor extends StatefulWidget {
  const _OptionEditor({required this.list, required this.item, this.existing});
  final ShoppingList list;
  final ShopItem item;
  final ShopOption? existing;

  @override
  State<_OptionEditor> createState() => _OptionEditorState();
}

class _OptionEditorState extends State<_OptionEditor> {
  late final ShopOption? _o = widget.existing;
  late final _brand = TextEditingController(text: _o?.brand ?? '');
  late final _size = TextEditingController(text: _o?.size ?? '');
  late final _hp = TextEditingController(
    text: _o?.hebPrice?.toStringAsFixed(2) ?? '',
  );
  late final _ha = TextEditingController(text: _o?.hebAisle ?? '');
  late final _wp = TextEditingController(
    text: _o?.walmartPrice?.toStringAsFixed(2) ?? '',
  );
  late final _wa = TextEditingController(text: _o?.walmartAisle ?? '');
  late final _wl = TextEditingController(text: _o?.walmartId ?? '');

  @override
  void dispose() {
    for (final c in [_brand, _size, _hp, _ha, _wp, _wa, _wl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final nav = Navigator.of(context);
    final o = await widget.list.saveOption(
      widget.item.name,
      ShopOption(
        id: _o?.id ?? ShoppingList.newOptionId(),
        brand: _brand.text.trim(),
        size: _size.text.trim(),
        hebPrice: parsePrice(_hp.text),
        hebAisle: _ha.text.trim(),
        walmartPrice: parsePrice(_wp.text),
        walmartAisle: _wa.text.trim(),
        walmartId: walmartIdFrom(_wl.text),
        links: _o?.links ?? const {},
        prices: _o?.prices ?? const {},
        image: _o?.image ?? '',
        names: _o?.names ?? const {},
      ),
    );
    // A new option, or the picked one changed: use it.
    if (_o == null || widget.item.optionId == o.id) {
      await widget.list.choose(widget.item.id, o.id);
    }
    nav.pop();
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool price = false,
    TextInputAction action = TextInputAction.next,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      textInputAction: action,
      keyboardType: price
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textCapitalization: TextCapitalization.words,
      onSubmitted: action == TextInputAction.done ? (_) => _save() : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: price ? '\$ ' : null,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget _store(String name, Color color) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 0, 8),
    child: Text(
      name,
      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.item.name}: ${_o == null ? 'new option' : 'edit'}',
        ),
        actions: [
          if (_o != null)
            IconButton(
              tooltip: 'Delete option',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final nav = Navigator.of(context);
                await widget.list.deleteOption(widget.item.name, _o.id);
                nav.pop();
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _field(_brand, 'Brand', hint: 'Great Value, H-E-B Organics…'),
          _field(_size, 'Size', hint: 'Gallon, half gallon, 12 ct…'),
          _store('H-E-B', hebRed),
          Row(
            children: [
              Expanded(child: _field(_hp, 'Price', price: true)),
              const SizedBox(width: 10),
              Expanded(child: _field(_ha, 'Aisle', hint: '12, Dairy…')),
            ],
          ),
          _store('Walmart', walmartBlue),
          Row(
            children: [
              Expanded(child: _field(_wp, 'Price', price: true)),
              const SizedBox(width: 10),
              Expanded(child: _field(_wa, 'Aisle', hint: 'A12, F3…')),
            ],
          ),
          _field(
            _wl,
            'Walmart product link (for the cart)',
            hint: 'Paste from Share › Copy link',
            action: TextInputAction.done,
          ),
          Text(
            'Find the aisle in each store’s app (H-E-B and Walmart show it '
            'on the product page once you pick your store).',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
          ),
          TestRunLink(page: 'Shopping · Item'),
        ],
      ),
    );
  }
}

/// A subsection inside a section: its name and what it adds up to.
class _SubHeader extends StatelessWidget {
  const _SubHeader({required this.name, required this.items});
  final String name;
  final List<ShopItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    var total = 0.0;
    for (final i in items) {
      final p = i.offer?.price;
      if (p != null) total += p * i.qty;
    }
    final role = parseSupplyRef(items.first.ref)?.$2;
    return Padding(
      key: ValueKey('shop-sub-$name'),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
      child: Row(
        children: [
          Icon(
            role == null
                ? Icons.subdirectory_arrow_right_rounded
                : roleIcon(role),
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            name,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          if (total > 0)
            Text(
              money(total),
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
