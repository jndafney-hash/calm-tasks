import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/wishlist.dart';
import '../../data/task_store.dart';
import '../../data/wishlist_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'gaming_widgets.dart';
import 'wishlist_page.dart';

/// 💸 Wishlist on the Modern side (build 265): each game's cheapest price
/// across official stores, the lowest ever, your price to wait for, and a
/// notification when it drops. Checks itself every 6 hours when shown.
class WishlistCard extends StatefulWidget {
  const WishlistCard({super.key, required this.listId});
  final int listId;

  @override
  State<WishlistCard> createState() => _WishlistCardState();
}

class _WishlistCardState extends State<WishlistCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh({bool force = false}) async {
    if (!mounted) return;
    final store = StoreScope.read(context);
    setState(() {});
    await WishlistStore.refresh(store, widget.listId, force: force);
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    await addWish(context, widget.listId);
    await _refresh(force: true);
  }

  Future<void> _importSteam() async {
    final store = StoreScope.read(context);
    final had = store.pref('gaming.steamid') ?? '';
    final raw = await askGaming(
      context,
      'Your Steam profile',
      hint: 'steamcommunity.com/profiles/7656119… or the number',
      initial: had,
    );
    if (raw == null || !mounted) return;
    final id = steamId64(raw);
    final messenger = ScaffoldMessenger.of(context);
    if (id == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Use the link with /profiles/ and a long number '
            '(Steam › Profile › Copy page URL).',
          ),
        ),
      );
      return;
    }
    await store.setPref('gaming.steamid', id);
    final n = await WishlistStore.importSteam(store, widget.listId, id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          n == null
              ? 'Couldn\'t read it. In Steam, set Game details to Public.'
              : n == 0
              ? 'Your wishlist is already here'
              : 'Added $n from Steam',
        ),
      ),
    );
    await _refresh(force: true);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final items = [...WishlistStore.items(store, widget.listId)]
      ..sort((a, b) {
        // Deals you'd want first, then biggest savings.
        final ah = a.best != null && a.target > 0 && a.best!.price <= a.target;
        final bh = b.best != null && b.target > 0 && b.best!.price <= b.target;
        if (ah != bh) return ah ? -1 : 1;
        return (b.best?.savings ?? -1).compareTo(a.best?.savings ?? -1);
      });
    final busy = WishlistStore.busy(widget.listId);
    return GamingCard(
      id: 'wishlist',
      title: '💸 Wishlist',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (items.isNotEmpty)
            TextButton(
              key: const ValueKey('wish-count'),
              onPressed: () => openWishlistPage(context, widget.listId),
              child: Text('${items.length} ›'),
            ),
          if (busy)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              key: const ValueKey('wish-refresh'),
              tooltip: 'Check prices now',
              visualDensity: VisualDensity.compact,
              onPressed: () => _refresh(force: true),
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          PopupMenuButton<String>(
            key: const ValueKey('wish-menu'),
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add',
            onSelected: (v) => v == 'steam' ? _importSteam() : _add(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'add',
                child: Text('Add a game (link or name)'),
              ),
              PopupMenuItem(
                value: 'steam',
                child: Text('Import my Steam wishlist'),
              ),
            ],
          ),
        ],
      ),
      child: items.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Add games you want (paste a store link or search), or '
                'import your Steam wishlist. Prices come from Steam, GOG, '
                'Epic, Humble, Fanatical, Green Man Gaming and other '
                'official stores.',
                style: TextStyle(fontSize: 12.5),
              ),
            )
          : _CardBody(listId: widget.listId, items: items),
    );
  }
}

/// One wishlist game as a row (build 300: public, with its cover).
class WishRow extends StatelessWidget {
  const WishRow({super.key, required this.item, required this.onTap});
  final WishItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = item.best;
    final title = item.title.isEmpty
        ? 'Steam game ${item.steamAppId}'
        : item.title;
    final hit = b != null && item.target > 0 && b.price <= item.target;
    final atLow = b != null && item.lowest > 0 && b.price <= item.lowest;
    return InkWell(
      key: ValueKey('wish-${item.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            WishCover(item: item, width: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    b == null
                        ? (item.checked == null
                              ? 'Checking prices…'
                              : 'No store has it listed')
                        : [
                            b.store,
                            if (atLow)
                              'lowest ever 🔥'
                            else if (item.lowest > 0)
                              'low ${money(item.lowest)}',
                            if (item.target > 0) '🎯 ${money(item.target)}',
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: scheme.outline),
                  ),
                ],
              ),
            ),
            if (b != null) ...[
              if (b.savings > 0)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2EBD85).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '-${b.savings}%',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1E9E6A),
                    ),
                  ),
                ),
              _PricePop(
                key: ValueKey('wish-price-${item.id}'),
                text: money(b.price),
                hot: hit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The price, popping in when it changes; glowing when it hits your price.
class _PricePop extends StatelessWidget {
  const _PricePop({super.key, required this.text, required this.hot});
  final String text;
  final bool hot;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    key: ValueKey(text),
    tween: Tween(begin: 0.7, end: 1),
    duration: const Duration(milliseconds: 380),
    curve: Curves.elasticOut,
    builder: (_, s, child) => Transform.scale(scale: s, child: child),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: hot ? const Color(0xFF2EBD85) : null,
        borderRadius: BorderRadius.circular(99),
        boxShadow: hot
            ? const [BoxShadow(color: Color(0x552EBD85), blurRadius: 10)]
            : null,
      ),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: hot ? Colors.white : null,
        ),
      ),
    ),
  );
}

/// One wishlist game: every store's price, your price, bought it, remove.
Future<void> showWish(BuildContext context, int listId, String id) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) {
        final store = StoreScope.of(sheet);
        final i = WishlistStore.items(
          store,
          listId,
        ).where((x) => x.id == id).firstOrNull;
        if (i == null) return const SizedBox(height: 80);
        final scheme = Theme.of(sheet).colorScheme;
        final title = i.title.isEmpty ? 'Steam game ${i.steamAppId}' : i.title;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * 0.8,
            ),
            child: ListView(
              key: const ValueKey('wish-sheet'),
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                if (i.lowest > 0)
                  Text(
                    'Lowest ever: ${money(i.lowest)}',
                    style: TextStyle(color: scheme.outline),
                  ),
                const SizedBox(height: 8),
                // Build 310: how the price moved since it went on the list.
                if (i.history.length >= 2) PriceHistory(item: i),
                for (final d in i.deals)
                  ListTile(
                    key: ValueKey('wish-deal-${d.store}'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(d.store),
                    subtitle: d.savings > 0
                        ? Text('${d.savings}% off ${money(d.retail)}')
                        : null,
                    trailing: Text(
                      money(d.price),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: d == i.best ? const Color(0xFF1E9E6A) : null,
                      ),
                    ),
                    onTap: d.link.isEmpty
                        ? null
                        : () => Links.open(Uri.parse(d.link)),
                  ),
                if (i.deals.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No prices yet. Pull ↻ to check.'),
                  ),
                const Divider(),
                ListTile(
                  key: const ValueKey('wish-target'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Text('🎯', style: TextStyle(fontSize: 20)),
                  title: const Text('Tell me when it\'s under…'),
                  subtitle: Text(
                    i.target > 0
                        ? money(i.target)
                        : 'Any sale (tap to set a price)',
                  ),
                  onTap: () async {
                    final s = await askGaming(
                      sheet,
                      'Your price',
                      hint: '19.99 (empty = any sale)',
                      initial: i.target > 0 ? i.target.toStringAsFixed(2) : '',
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    );
                    if (s == null) return;
                    final v = double.tryParse(s.replaceAll('\$', '')) ?? 0;
                    await WishlistStore.put(
                      store,
                      listId,
                      i.copyWith(target: v, notified: 0),
                    );
                  },
                ),
                ListTile(
                  key: const ValueKey('wish-bought'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Text('🎉', style: TextStyle(fontSize: 20)),
                  title: const Text('Bought it: move to my backlog'),
                  onTap: () async {
                    final data = gamingOf(store, listId);
                    await saveGaming(
                      store,
                      listId,
                      data.withGame(
                        Game(
                          id: 'g${store.now.microsecondsSinceEpoch}',
                          title: title,
                          system: i.best?.store ?? '',
                          steamId: i.steamAppId,
                          addedAt: store.now,
                        ),
                      ),
                    );
                    await WishlistStore.remove(store, listId, i.id);
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                ),
                ListTile(
                  key: const ValueKey('wish-remove'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Remove from wishlist'),
                  onTap: () async {
                    await WishlistStore.remove(store, listId, i.id);
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

/// Search a game by name and pick it.
/// Build 300: the Gaming card's inside: the top 5 deals as covers, the
/// release strip, and the buttons to the full wishlist and calendar.
class _CardBody extends StatelessWidget {
  const _CardBody({required this.listId, required this.items});
  final int listId;
  final List<WishItem> items;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final deals = topDeals(items, n: 5);
    // Nothing on sale: the cheapest five instead.
    final top = deals.isNotEmpty
        ? deals
        : ([...items]..sort(
                (a, b) =>
                    (a.best?.price ?? 1e9).compareTo(b.best?.price ?? 1e9),
              ))
              .take(5)
              .toList();
    final wide = ReleaseDays.wide(context);
    final tile = wide ? 92.0 : 74.0;
    Widget label(String t, {String? more, VoidCallback? onMore, Key? key}) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.3,
                    color: Color(0xFF8A92AD),
                  ),
                ),
              ),
              if (more != null)
                GestureDetector(
                  key: key,
                  onTap: onMore,
                  child: Text(
                    more,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4FD8FF),
                    ),
                  ),
                ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        label(deals.isNotEmpty ? 'TOP 5 DEALS' : 'NO SALES RIGHT NOW'),
        SizedBox(
          height: tile * 1.42 + 80,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final i in top)
                _DealTile(
                  item: i,
                  width: tile,
                  onTap: () => showWish(context, listId, i.id),
                ),
            ],
          ),
        ),
        label(
          'COMING OUT',
          more: wide ? 'Calendar ›' : 'Today ›',
          key: const ValueKey('wish-strip-more'),
          onMore: () => openReleaseCalendar(context, listId),
        ),
        ReleaseDays(listId: listId, start: store.now),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                key: const ValueKey('wish-open'),
                onPressed: () => openWishlistPage(context, listId),
                child: const FittedBox(child: Text('Open wishlist')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('wish-calendar'),
                onPressed: () => openReleaseCalendar(context, listId),
                child: const FittedBox(child: Text('📅 Release calendar')),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A deal on the card: cover with its badge, then the price.
class _DealTile extends StatelessWidget {
  const _DealTile({
    required this.item,
    required this.width,
    required this.onTap,
  });
  final WishItem item;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = item.best;
    return GestureDetector(
      key: ValueKey('wish-${item.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: width,
        margin: const EdgeInsets.only(right: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(width * 0.16),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (item.hitTarget
                                    ? const Color(0xFFFF4FD8)
                                    : const Color(0xFF4FD8FF))
                                .withValues(alpha: item.onSale ? 0.4 : 0.12),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: WishCover(item: item, width: width),
                ),
                if (b != null && b.savings > 0)
                  Positioned(
                    left: 4,
                    top: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2EBD85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '-${b.savings}%',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                if (item.atLowest || item.hitTarget)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: item.hitTarget
                            ? const Color(0xFFFF4FD8)
                            : const Color(0xFFF0A04B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.hitTarget ? '🎯' : 'LOW',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (b != null)
              _PricePop(
                key: ValueKey('wish-price-${item.id}'),
                text: money(b.price),
                hot: item.hitTarget,
              ),
            Text(
              wishTitle(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Build 300: add a game by pasting a store link (Steam, GOG, Epic, Xbox,
/// PlayStation, Nintendo, Humble) or by searching its name.
Future<void> addWish(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _AddWish(),
  );
  if (picked is WishItem) {
    await WishlistStore.put(store, listId, picked);
  } else if (picked is (String, String)) {
    final added = await WishlistStore.addLink(
      store,
      listId,
      picked.$1,
      title: picked.$2,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          added == null
              ? 'That link isn\'t from a store Calm Tasks knows'
              : 'Added ${wishTitle(added)}',
        ),
      ),
    );
  } else {
    return;
  }
  await WishlistStore.refresh(store, listId, force: true);
}

/// Build 310: the page whose wishlist a shared link goes on: the Gaming
/// page that already has one, else the first Gaming page.
int? wishlistHome(TaskStore store) {
  int? first;
  for (final (l, _) in store.index.listTree()) {
    if (!showsGaming(store, l.id)) continue;
    if (WishlistStore.items(store, l.id).isNotEmpty) return l.id;
    first ??= l.id;
  }
  return first;
}

/// Build 310: a game shared from a store app (Steam, GOG, Epic, Xbox,
/// PlayStation, Nintendo, Humble) goes straight on the wishlist.
Future<void> addSharedWish(BuildContext context, String text) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final link = parseStoreLink(text);
  final home = wishlistHome(store);
  if (link == null || home == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          link == null
              ? 'That isn\'t a game store link'
              : 'Make a Gaming page first, then share games to it',
        ),
      ),
    );
    return;
  }
  final added = await WishlistStore.addLink(store, home, text);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        added == null
            ? 'Couldn\'t add that game'
            : '💸 Added ${wishTitle(added)} to your wishlist',
      ),
      action: context.mounted
          ? SnackBarAction(
              label: 'Open',
              onPressed: () {
                if (context.mounted) openWishlistPage(context, home);
              },
            )
          : null,
    ),
  );
  if (added != null) {
    await WishlistStore.refresh(store, home, force: true);
  }
}

class _AddWish extends StatefulWidget {
  const _AddWish();
  @override
  State<_AddWish> createState() => _AddWishState();
}

class _AddWishState extends State<_AddWish> {
  final _c = TextEditingController();
  List<({String id, String title, String steamAppId, double cheapest})> _found =
      const [];
  bool _loading = false;
  bool _searched = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _c.text.trim();
    if (q.isEmpty) return;
    setState(() => _loading = true);
    final r = await WishlistStore.search(q);
    if (mounted) {
      setState(() {
        _found = r;
        _loading = false;
        _searched = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final link = parseStoreLink(_c.text);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
        left: 16,
        right: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('wish-search'),
            controller: _c,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => link == null ? _search() : null,
            decoration: InputDecoration(
              labelText: 'Game name or store link',
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const ValueKey('wish-paste'),
                    tooltip: 'Paste a link',
                    onPressed: () async {
                      final d = await Clipboard.getData(Clipboard.kTextPlain);
                      final t = d?.text?.trim() ?? '';
                      if (t.isEmpty || !mounted) return;
                      setState(() => _c.text = t);
                      if (parseStoreLink(t) == null) await _search();
                    },
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                  IconButton(
                    onPressed: _search,
                    icon: const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ),
          ),
          // Build 300: a pasted store link adds that game straight away.
          if (link != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ListTile(
                key: const ValueKey('wish-add-link'),
                tileColor: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: const Icon(Icons.link_rounded),
                title: Text(
                  link.title.isEmpty
                      ? '${platformNames[link.platform] ?? 'Store'} game'
                      : link.title,
                ),
                subtitle: Text(
                  'From ${platformNames[link.platform] ?? link.platform}'
                  '${link.platform == 'steam' ? ' · price and date found by themselves' : ''}',
                ),
                trailing: const Icon(Icons.add_circle_rounded),
                onTap: () =>
                    Navigator.pop(context, (_c.text.trim(), link.title)),
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final f in _found)
                  ListTile(
                    key: ValueKey('wish-found-${f.id}'),
                    title: Text(f.title),
                    trailing: f.cheapest > 0 ? Text(money(f.cheapest)) : null,
                    onTap: () => Navigator.pop(
                      context,
                      WishItem(
                        id: 'w${store.now.microsecondsSinceEpoch}',
                        title: f.title,
                        dealsId: f.id,
                        steamAppId: f.steamAppId,
                      ),
                    ),
                  ),
                if (_searched && _found.isEmpty)
                  ListTile(
                    key: const ValueKey('wish-add-anyway'),
                    title: Text('Add "${_c.text.trim()}" anyway'),
                    subtitle: const Text('No store lists it yet'),
                    onTap: () => Navigator.pop(
                      context,
                      WishItem(
                        id: 'w${store.now.microsecondsSinceEpoch}',
                        title: _c.text.trim(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// Build 310: the price since the game went on the list, as a glowing
/// line that draws itself in; the lowest point gets a dot and a label.
class PriceHistory extends StatelessWidget {
  const PriceHistory({super.key, required this.item});
  final WishItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final h = item.history;
    final low = h.map((p) => p.price).reduce((a, b) => a < b ? a : b);
    final days = h.last.at.difference(h.first.at).inDays;
    return Container(
      key: const ValueKey('wish-history'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '📈 Price history',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                '${days < 1 ? 'today' : '$days days'} · low ${money(low)}',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (_, t, _) => SizedBox(
              height: 70,
              width: double.infinity,
              child: CustomPaint(
                painter: _HistoryPainter(
                  [for (final p in h) p.price],
                  t,
                  const Color(0xFF1E9E6A),
                  scheme.outline,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  _HistoryPainter(this.v, this.t, this.color, this.muted);
  final List<double> v;
  final double t;
  final Color color, muted;

  @override
  void paint(Canvas canvas, Size z) {
    final hi = v.reduce((a, b) => a > b ? a : b);
    final lo = v.reduce((a, b) => a < b ? a : b);
    final span = hi - lo < 0.01 ? 1.0 : hi - lo;
    Offset at(int i) => Offset(
      v.length == 1 ? 0 : z.width * i / (v.length - 1),
      6 + (z.height - 12) * (1 - (v[i] - lo) / span),
    );
    // A step line: prices hold until the next check.
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) {
      line
        ..lineTo(at(i).dx, at(i - 1).dy)
        ..lineTo(at(i).dx, at(i).dy);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, z.width * t, z.height));
    final fill = Path.from(line)
      ..lineTo(z.width, z.height)
      ..lineTo(0, z.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & z),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    if (t > 0.95) {
      final i = v.lastIndexOf(lo);
      canvas.drawCircle(at(i), 4.5, Paint()..color = color);
      canvas.drawCircle(at(i), 2, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_HistoryPainter o) => o.t != t || o.v != v;
}
