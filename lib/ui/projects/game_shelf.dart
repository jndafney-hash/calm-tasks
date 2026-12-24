import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import '../../core/gaming.dart';
import '../../data/library_store.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'device_sections.dart';
import 'game_media.dart';
import 'gaming_widgets.dart';

/// Build 296: the Game shelf. Every game on the device as physical media
/// on lit shelves: store games are cases, ROMs are carts, small carts or
/// discs. Tap one to open it (the case flies into the game page); long
/// press to switch it between Retro and Modern.
class GameShelf extends StatefulWidget {
  const GameShelf({
    super.key,
    required this.listId,
    required this.device,
    required this.marked,
    required this.onOpen,
  });
  final int listId;

  /// Null: the whole shelf (every device and store).
  final Device? device;
  final List<Game> marked;
  final void Function(LibraryEntry, MediaInfo) onOpen;

  static String eraKey(int listId) => 'shelf_era_$listId';

  /// How [e] sits on the shelf (case, cart or disc, art and logo).
  static MediaInfo infoFor(LibraryEntry e, Map<String, bool> over, Game? g) =>
      _GameShelfState.infoFor(e, over, g);

  /// Every game on the shelf with its look (build 298), for the strip.
  static List<(LibraryEntry, MediaInfo)> everything(
    TaskStore store,
    int listId,
  ) {
    final data = gamingOf(store, listId);
    final over = overrides(store, listId);
    final games = {for (final g in data.games) g.title.toLowerCase(): g};
    return [
      for (final e in shelfLibrary(
        LibraryStore.owned(store, listId),
        data.devices,
        data.games,
      ))
        (e, infoFor(e, over, games[e.title.toLowerCase()])),
    ];
  }

  /// Your Retro/Modern switches for [listId].
  static Map<String, bool> overrides(TaskStore store, int listId) =>
      parseEraOverrides(store.pref(eraKey(listId)));

  @override
  State<GameShelf> createState() => _GameShelfState();
}

enum _Era { all, modern, retro }

class _GameShelfState extends State<GameShelf> {
  String _q = '';
  _Era _era = _Era.all;
  int _shown = 30;

  static MediaInfo infoFor(LibraryEntry e, Map<String, bool> over, Game? g) {
    final retro = isRetro(
      e.source,
      override: over[e.title.toLowerCase()] ?? g?.emulated,
    );
    final steam = e.source == 'steam' && e.id.isNotEmpty
        ? e.id
        : (g?.steamId.isNotEmpty ?? false)
        ? g!.steamId
        : steamIdFromArt(e.art);
    return MediaInfo(
      title: e.title,
      source: e.source,
      art: e.art,
      logo: steam.isEmpty ? '' : steamLogo(steam),
      media: mediaFor(
        retro: retro,
        system: e.system.isNotEmpty ? e.system : g?.system ?? '',
      ),
      faded: false,
    );
  }

  Future<void> _switch(TaskStore store, MediaInfo i) async {
    final over = GameShelf.overrides(store, widget.listId);
    final nowRetro = i.media != GameMedia.gameCase;
    over[i.title.toLowerCase()] = !nowRetro;
    await store.setPref(
      GameShelf.eraKey(widget.listId),
      encodeEraOverrides(over),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${i.title} is ${nowRetro ? 'Modern' : 'Retro'} now'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _segment(BuildContext context) {
    Widget seg(_Era e, String label, {bool retro = false}) {
      final on = _era == e;
      return Expanded(
        child: GestureDetector(
          key: ValueKey('shelf-era-${e.name}'),
          onTap: () => setState(() {
            _era = e;
            _shown = 30;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: on
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              boxShadow: on
                  ? const [BoxShadow(color: Color(0x554FD8FF), blurRadius: 12)]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontFamily: retro ? 'PressStart2P' : null,
                fontSize: retro ? 8.5 : 12.5,
                fontWeight: FontWeight.w800,
                color: retro
                    ? const Color(0xFFFF7A59)
                    : Colors.white.withValues(alpha: on ? 1 : 0.7),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        children: [
          seg(_Era.all, 'All'),
          seg(_Era.modern, 'Modern'),
          seg(_Era.retro, 'RETRO', retro: true),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    List<(LibraryEntry, MediaInfo)> items,
    double width,
    double height,
    Color glow, {
    bool retro = false,
  }) {
    final store = StoreScope.read(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Text(
            '$label · ${items.length}',
            style: TextStyle(
              fontFamily: retro ? 'PressStart2P' : null,
              fontSize: retro ? 8 : 11,
              letterSpacing: retro ? 0 : 1.4,
              fontWeight: FontWeight.w800,
              color: retro
                  ? const Color(0xFFFF7A59)
                  : Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ),
        SizedBox(
          height: height + 10,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final (e, info) = items[i];
              return Align(
                alignment: Alignment.bottomCenter,
                child: _ShelfItem(
                  key: ValueKey('library-card-${e.title}'),
                  info: info,
                  width: width,
                  onTap: () => widget.onOpen(e, info),
                  onLongPress: () => _switch(store, info),
                ),
              );
            },
          ),
        ),
        // The lit ledge the media stands on.
        Container(
          height: 12,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF5B3A7A), Color(0xFF241536)],
            ),
            boxShadow: [
              const BoxShadow(
                color: Color(0x99000000),
                blurRadius: 14,
                offset: Offset(0, 7),
              ),
              BoxShadow(
                color: glow.withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final owned = LibraryStore.owned(store, widget.listId);
    final dev = widget.device;
    final all = dev == null
        ? shelfLibrary(
            owned,
            gamingOf(store, widget.listId).devices,
            widget.marked,
          )
        : deviceLibrary(owned, dev, widget.marked);
    final over = GameShelf.overrides(store, widget.listId);
    final games = {for (final g in widget.marked) g.title.toLowerCase(): g};
    final q = _q.trim().toLowerCase();
    final list = <(LibraryEntry, MediaInfo)>[
      for (final e in all)
        if (q.isEmpty || e.title.toLowerCase().contains(q))
          (e, infoFor(e, over, games[e.title.toLowerCase()])),
    ];
    final shown = list
        .where(
          (x) => switch (_era) {
            _Era.all => true,
            _Era.modern => x.$2.media == GameMedia.gameCase,
            _Era.retro => x.$2.media != GameMedia.gameCase,
          },
        )
        .take(_shown)
        .toList();
    List<(LibraryEntry, MediaInfo)> of(Set<GameMedia> m) => [
      for (final x in shown)
        if (m.contains(x.$2.media)) x,
    ];
    final cases = of({GameMedia.gameCase});
    final carts = of({GameMedia.cart, GameMedia.miniCart});
    final discs = of({GameMedia.disc});
    final more = list.length - shown.length;
    return Column(
      key: const ValueKey('game-shelf'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            '${all.length} ${all.length == 1 ? 'game' : 'games'}',
            if ((dev?.romCount ?? 0) > 0) '${dev!.romCount} ROMs',
            'long press to switch Retro/Modern',
          ].join(' · '),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('library-search'),
          onChanged: (v) => setState(() {
            _q = v;
            _shown = 30;
          }),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Search ${all.length} games',
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(99),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 8),
        _segment(context),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              all.isEmpty
                  ? 'Pair Calm Companion to see every game on this device.'
                  : 'No games match.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        if (cases.isNotEmpty)
          _row(context, 'GAMES', cases, 92, 92 * 1.42, const Color(0xFF4FD8FF)),
        if (carts.isNotEmpty)
          _row(
            context,
            'CARTRIDGES',
            carts,
            70,
            76,
            const Color(0xFFFF7A59),
            retro: true,
          ),
        if (discs.isNotEmpty)
          _row(
            context,
            'DISCS',
            discs,
            96,
            86,
            const Color(0xFFFF7A59),
            retro: true,
          ),
        if (more > 0)
          TextButton(
            key: const ValueKey('library-more'),
            onPressed: () => setState(() => _shown += 40),
            child: Text('Show more ($more)'),
          ),
      ],
    );
  }
}

/// One piece on the shelf: pops a little when pressed, shared with the
/// game page through a Hero (the flight).
class _ShelfItem extends StatefulWidget {
  const _ShelfItem({
    super.key,
    required this.info,
    required this.width,
    required this.onTap,
    required this.onLongPress,
  });
  final MediaInfo info;
  final double width;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_ShelfItem> createState() => _ShelfItemState();
}

class _ShelfItemState extends State<_ShelfItem> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => _down = true),
    onTapCancel: () => setState(() => _down = false),
    onTapUp: (_) => setState(() => _down = false),
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    child: AnimatedSlide(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutBack,
      offset: Offset(0, _down ? -0.06 : 0),
      child: Hero(
        tag: widget.info.tag,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Color(0x88000000),
                blurRadius: 10,
                offset: Offset(3, 6),
              ),
            ],
          ),
          child: GameMediaPiece(info: widget.info, width: widget.width),
        ),
      ),
    ),
  );
}
