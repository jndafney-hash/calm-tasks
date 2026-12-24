import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../data/companion_sync.dart';
import '../../data/library_store.dart';
import '../../platform/ai_key.dart';
import '../../platform/links.dart';
import '../../core/wishlist.dart' show steamId64;
import '../store_scope.dart';
import 'gaming_widgets.dart';

/// Opens the Stores screen.
void openStores(BuildContext context, int listId) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => StoresScreen(listId: listId)));

/// 🏪 Stores (build 267): connect each store, see what you own, and bring
/// it into your backlog with box art.
class StoresScreen extends StatefulWidget {
  const StoresScreen({super.key, required this.listId});
  final int listId;

  @override
  State<StoresScreen> createState() => _StoresScreenState();
}

class _StoresScreenState extends State<StoresScreen> {
  final _busy = <String>{};

  Future<void> _run(String id, Future<String?> Function() job) async {
    setState(() => _busy.add(id));
    final problem = await job();
    if (!mounted) return;
    setState(() => _busy.remove(id));
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  Future<bool> _askKey(
    SealedKey key,
    String title,
    String where,
    String url,
  ) async {
    final store = StoreScope.read(context);
    final v = await askGaming(context, title, hint: where);
    if (v == null || v.trim().isEmpty) return false;
    final ok = await key.save(store, v);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That key couldn\'t be saved')),
      );
    }
    return ok;
  }

  Future<void> _connectSteam() async {
    final store = StoreScope.read(context);
    if ((store.pref('gaming.steamid') ?? '').isEmpty) {
      final raw = await askGaming(
        context,
        'Your Steam profile',
        hint: 'steamcommunity.com/profiles/7656119…',
      );
      final id = steamId64(raw ?? '');
      if (id == null) return;
      await store.setPref('gaming.steamid', id);
    }
    if (!mounted) return;
    if (!SealedKey.steam.has(store) &&
        !await _askKey(
          SealedKey.steam,
          'Steam Web API key',
          'From steamcommunity.com/dev/apikey',
          'https://steamcommunity.com/dev/apikey',
        )) {
      return;
    }
    await _run('steam', () => LibraryStore.syncSteam(store, widget.listId));
  }

  Future<void> _connectXbox() async {
    final store = StoreScope.read(context);
    if (!SealedKey.xbox.has(store) &&
        !await _askKey(
          SealedKey.xbox,
          'OpenXBL key',
          'Sign in at xbl.io, then copy your API key',
          'https://xbl.io',
        )) {
      return;
    }
    await _run('xbox', () => LibraryStore.syncXbox(store, widget.listId));
  }

  Future<void> _refreshDevices() async {
    final store = StoreScope.read(context);
    await _run('devices', () async {
      final n = await autoRefreshCompanions(
        store,
        widget.listId,
        () => gamingOf(store, widget.listId),
        (d) => saveGaming(store, widget.listId, d),
        every: Duration.zero,
      );
      return n == 0
          ? 'No Calm Companion answered. Is it open on the same Wi-Fi?'
          : null;
    });
  }

  Future<void> _import(List<LibraryRow> rows) async {
    final store = StoreScope.read(context);
    final (d, added) = importLibrary(
      gamingOf(store, widget.listId),
      rows,
      store.now,
    );
    await saveGaming(store, widget.listId, d);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added == 0
              ? 'Everything is already in your games'
              : 'Added $added to your backlog',
        ),
      ),
    );
    // Box art in the background (Steam's own, or SteamGridDB with a key).
    await LibraryStore.fillArt(store, widget.listId);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final owned = LibraryStore.owned(store, widget.listId);
    final rows = libraryRows(owned);
    final data = gamingOf(store, widget.listId);
    final mine = {
      for (final g in data.games)
        if (!g.emulated) normTitle(g.title),
    };
    final fresh = [
      for (final r in rows)
        if (!mine.contains(normTitle(r.title))) r,
    ];
    int count(String source) =>
        owned.where((o) => o.source == source).map((o) => o.id).toSet().length;
    final paired = data.devices.where((d) => d.companion != null).toList();
    final noArt = data.games.where((g) => !g.emulated && g.art.isEmpty).length;
    return Scaffold(
      key: const ValueKey('stores-screen'),
      appBar: AppBar(title: const Text('🏪 Stores')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
        children: [
          _StoreTile(
            id: 'steam',
            emoji: '🟦',
            name: 'Steam',
            count: count('steam'),
            when: LibraryStore.syncedAt(store, widget.listId, 'steam'),
            how: 'Your profile link and a free Web API key',
            busy: _busy.contains('steam'),
            onTap: _connectSteam,
            onHelp: () =>
                Links.open(Uri.parse('https://steamcommunity.com/dev/apikey')),
          ),
          _StoreTile(
            id: 'xbox',
            emoji: '🟩',
            name: 'Xbox',
            count: count('xbox'),
            when: LibraryStore.syncedAt(store, widget.listId, 'xbox'),
            how: 'A free OpenXBL key (sign in with Microsoft at xbl.io)',
            busy: _busy.contains('xbox'),
            onTap: _connectXbox,
            onHelp: () => Links.open(Uri.parse('https://xbl.io')),
          ),
          _StoreTile(
            id: 'devices',
            emoji: '💻',
            name: 'GOG, Epic and more',
            count: count('gog') + count('epic') + count('playstation'),
            when: paired
                .map((d) => d.companion!.lastSeen)
                .whereType<DateTime>()
                .fold<DateTime?>(
                  null,
                  (a, b) => a == null || b.isAfter(a) ? b : a,
                ),
            how: paired.isEmpty
                ? 'Pair a PC or Deck with Calm Companion: it reads GOG '
                      'Galaxy, the Epic launcher and Heroic'
                : 'From ${paired.map((d) => d.name).join(', ')} '
                      '(GOG Galaxy, Epic, Heroic)',
            busy: _busy.contains('devices'),
            onTap: paired.isEmpty ? null : _refreshDevices,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              'PlayStation: link it inside GOG Galaxy on your PC and it '
              'comes through Calm Companion, or add games by hand.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 14),
          if (rows.isNotEmpty)
            GamingCard(
              id: 'library',
              title: 'Your library · ${rows.length}',
              trailing: FilledButton.tonal(
                key: const ValueKey('stores-import'),
                onPressed: fresh.isEmpty ? null : () => _import(rows),
                child: Text(
                  fresh.isEmpty ? 'All in' : 'Add ${fresh.length} to backlog',
                ),
              ),
              child: Column(
                children: [
                  for (final r in rows.take(60))
                    _LibraryLine(
                      row: r,
                      mine: mine.contains(normTitle(r.title)),
                    ),
                  if (rows.length > 60)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('+${rows.length - 60} more'),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          ListTile(
            key: const ValueKey('stores-art'),
            leading: const Text('🖼️', style: TextStyle(fontSize: 22)),
            title: const Text('Box art'),
            subtitle: Text(
              SealedKey.art.has(store)
                  ? '$noArt games without art. Tap to look for it.'
                  : 'Steam games get theirs. For others, add a free '
                        'SteamGridDB key.',
            ),
            trailing: LibraryStore.busy(widget.listId)
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: () async {
              if (!SealedKey.art.has(store) &&
                  !await _askKey(
                    SealedKey.art,
                    'SteamGridDB key',
                    'steamgriddb.com › Preferences › API',
                    'https://www.steamgriddb.com/profile/preferences/api',
                  )) {
                return;
              }
              setState(() {});
              final n = await LibraryStore.fillArt(store, widget.listId);
              if (mounted) {
                setState(() {});
                ScaffoldMessenger.of(this.context).showSnackBar(
                  SnackBar(content: Text('Found art for $n games')),
                );
              }
            },
          ),
          ListTile(
            key: const ValueKey('stores-keys'),
            leading: const Icon(Icons.key_off_outlined),
            title: const Text('Remove saved store keys'),
            subtitle: const Text('Steam, OpenXBL and SteamGridDB'),
            onTap: () async {
              for (final k in [
                SealedKey.steam,
                SealedKey.xbox,
                SealedKey.art,
              ]) {
                await k.clear(store);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _StoreTile extends StatelessWidget {
  const _StoreTile({
    required this.id,
    required this.emoji,
    required this.name,
    required this.count,
    required this.when,
    required this.how,
    required this.busy,
    required this.onTap,
    this.onHelp,
  });
  final String id;
  final String emoji;
  final String name;
  final int count;
  final DateTime? when;
  final String how;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback? onHelp;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final connected = count > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: ListTile(
        key: ValueKey('store-$id'),
        leading: Text(emoji, style: const TextStyle(fontSize: 26)),
        title: Text(
          connected ? '$name · $count games' : name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          when == null
              ? how
              : '$how\nUpdated ${MaterialLocalizations.of(context).formatShortDate(when!)}',
        ),
        isThreeLine: when != null,
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onHelp != null)
                    IconButton(
                      tooltip: 'Where to get it',
                      onPressed: onHelp,
                      icon: const Icon(Icons.help_outline_rounded, size: 20),
                    ),
                  FilledButton(
                    key: ValueKey('store-connect-$id'),
                    style: FilledButton.styleFrom(
                      backgroundColor: gamingPurple,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onTap,
                    child: Text(connected ? 'Refresh' : 'Connect'),
                  ),
                ],
              ),
      ),
    );
  }
}

class _LibraryLine extends StatelessWidget {
  const _LibraryLine({required this.row, required this.mine});
  final LibraryRow row;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              row.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: mine ? scheme.outline : null,
              ),
            ),
          ),
          for (final s in {for (final o in row.owned) o.source})
            Container(
              margin: const EdgeInsets.only(left: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: gamingPurple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                storeName(s),
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (mine)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.check_rounded, size: 16),
            ),
        ],
      ),
    );
  }
}
