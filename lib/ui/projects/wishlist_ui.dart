import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/wishlist.dart';
import '../../data/wishlist_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'gaming_widgets.dart';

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
    final picked = await showModalBottomSheet<WishItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddWish(),
    );
    if (picked == null || !mounted) return;
    final store = StoreScope.read(context);
    await WishlistStore.put(store, widget.listId, picked);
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
      title: '💸 Wishlist${items.isEmpty ? '' : ' · ${items.length}'}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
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
              PopupMenuItem(value: 'add', child: Text('Add a game')),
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
                'Add games you want, or import your Steam wishlist. Prices '
                'come from Steam, GOG, Epic, Humble, Fanatical, Green Man '
                'Gaming and other official stores.',
                style: TextStyle(fontSize: 12.5),
              ),
            )
          : Column(
              children: [
                for (final i in items)
                  _WishRow(
                    item: i,
                    onTap: () => showWish(context, widget.listId, i.id),
                  ),
              ],
            ),
    );
  }
}

class _WishRow extends StatelessWidget {
  const _WishRow({required this.item, required this.onTap});
  final WishItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = item.best;
    final title = item.title.isEmpty
        ? 'Steam game ${item.steamAppId}'
        : item.title;
    final (c1, c2) = artColors(title);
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
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(colors: [Color(c1), Color(c2)]),
              ),
              alignment: Alignment.center,
              child: Text(
                title.characters.first.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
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
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              labelText: 'Game name',
              suffixIcon: IconButton(
                onPressed: _search,
                icon: const Icon(Icons.search_rounded),
              ),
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
