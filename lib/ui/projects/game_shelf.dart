import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import '../../core/gaming.dart';
import '../../data/library_store.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'device_sections.dart';
import 'game_media.dart';
import 'gaming_widgets.dart';
import 'glow_icons.dart';
import '../voice.dart';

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
    this.fill = false,
  });
  final int listId;

  /// Build 302: fills its space (the shelf page): the bookcase scrolls by
  /// itself with the Games / ROMs switch and A–Z down the side.
  final bool fill;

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

/// The letter a title files under: A–Z, else #.
String shelfLetter(String title) {
  final t = title.trim().toUpperCase();
  final c = t.isEmpty ? '' : t[0];
  return RegExp('[A-Z]').hasMatch(c) ? c : '#';
}

const _letters = [
  '#', 'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', //
  'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z',
];

enum _Kind { all, games, roms }

class _GameShelfState extends State<GameShelf> {
  String _q = '';
  // Build 306: typed or spoken (the mic sets the text, not onChanged).
  late final TextEditingController _searchC = TextEditingController()
    ..addListener(() {
      if (_searchC.text != _q && mounted) {
        setState(() {
          _q = _searchC.text;
          _rowsShown = 10;
        });
      }
    });
  // Build 304: All (default), Games or ROMs.
  _Kind _kind = _Kind.all;
  bool get _roms => _kind == _Kind.roms;
  String _chip = '';
  int _rowsShown = 10;
  // One per view, so the outgoing shelf (fading out) keeps its own.
  final _scrolls = {for (final k in _Kind.values) k: ScrollController()};
  ScrollController get _scroll => _scrolls[_kind]!;
  final _at = ValueNotifier<String>('#');
  String? _bubble;
  Timer? _bubbleOff;
  // Kept from the last build for jumping and the letter under the thumb.
  List<(LibraryEntry, MediaInfo)> _sorted = const [];
  int _per = 3;
  double _rowH = 180;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    for (final c in _scrolls.values) {
      c.addListener(_track);
    }
  }

  @override
  void dispose() {
    _searchC.dispose();
    HardwareKeyboard.instance.removeHandler(_key);
    for (final c in _scrolls.values) {
      c.dispose();
    }
    _at.dispose();
    _bubbleOff?.cancel();
    super.dispose();
  }

  // LB / RB flip between Games and ROMs (controller).
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted) return false;
    if (e.logicalKey == LogicalKeyboardKey.gameButtonLeft1 ||
        e.logicalKey == LogicalKeyboardKey.gameButtonRight1) {
      final k = _Kind.values;
      final step = e.logicalKey == LogicalKeyboardKey.gameButtonRight1 ? 1 : -1;
      _setKind(k[(_kind.index + step) % k.length]);
      return true;
    }
    return false;
  }

  void _setKind(_Kind v) {
    if (v == _kind) return;
    setState(() {
      _kind = v;
      _chip = '';
      _rowsShown = 10;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _track() {
    if (_sorted.isEmpty || !_scroll.hasClients) return;
    final row = (_scroll.offset / _rowH).floor().clamp(0, 1 << 30);
    final i = (row * _per).clamp(0, _sorted.length - 1);
    _at.value = shelfLetter(_sorted[i].$1.title);
  }

  void _jump(String letter) {
    final at = _letters.indexOf(letter);
    final i = _sorted.indexWhere(
      (x) => _letters.indexOf(shelfLetter(x.$1.title)) >= at,
    );
    setState(() => _bubble = letter);
    _bubbleOff?.cancel();
    _bubbleOff = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _bubble = null);
    });
    if (i < 0 || !_scroll.hasClients) return;
    final to = (i ~/ _per) * _rowH;
    _scroll.jumpTo(to.clamp(0, _scroll.position.maxScrollExtent));
    _at.value = letter;
  }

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

  /// All / Games / ROMs as a pill of icons (build 304): tall on the side
  /// of the page, flat in a card.
  Widget _kindSwitch({required bool tall}) {
    Widget seg(_Kind k, String label, GlowGlyph glyph, List<Color> grad) {
      final on = _kind == k;
      return KeyedSubtree(
        child: Tooltip(
          message: label,
          child: Semantics(
            button: true,
            selected: on,
            label: label,
            child: GestureDetector(
              key: ValueKey('shelf-kind-${k.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _setKind(k),
              // Bounce lives in the scale; shadows can't overshoot.
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                height: tall ? 52 : 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: on
                      ? LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: grad,
                        )
                      : null,
                  boxShadow: on
                      ? [
                          BoxShadow(
                            color: grad.last.withValues(alpha: 0.55),
                            blurRadius: 14,
                          ),
                        ]
                      : null,
                ),
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutBack,
                  scale: on ? 1.15 : 1,
                  child: GlowIcon(
                    glyph,
                    size: 24,
                    color: on ? Colors.white : const Color(0xFFB9B2D4),
                    accent: on ? Colors.white : grad.last,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final segs = [
      seg(_Kind.all, 'All games and ROMs', GlowGlyph.library, const [
        Color(0xFFFFD166),
        Color(0xFFFF9A5A),
      ]),
      seg(_Kind.games, 'Games', GlowGlyph.controller, const [
        Color(0xFF6AD0FF),
        Color(0xFF7A8CFF),
      ]),
      seg(_Kind.roms, 'ROMs', GlowGlyph.disk, const [
        Color(0xFFFF9A5A),
        Color(0xFFFF5F8A),
      ]),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: tall
          ? Column(
              children: [
                for (final (i, w) in segs.indexed) ...[
                  if (i > 0) const SizedBox(height: 4),
                  w,
                ],
              ],
            )
          : Row(
              children: [
                for (final (i, w) in segs.indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(child: w),
                ],
              ],
            ),
    );
  }

  Widget _az() => LayoutBuilder(
    builder: (context, box) {
      void at(double dy) {
        final i = (dy / box.maxHeight * _letters.length).floor().clamp(
          0,
          _letters.length - 1,
        );
        if (_bubble != _letters[i]) _jump(_letters[i]);
      }

      return GestureDetector(
        key: const ValueKey('shelf-az'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => at(d.localPosition.dy),
        onVerticalDragStart: (d) => at(d.localPosition.dy),
        onVerticalDragUpdate: (d) => at(d.localPosition.dy),
        child: ValueListenableBuilder<String>(
          valueListenable: _at,
          builder: (context, cur, _) => Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final l in _letters)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: l == cur ? const Color(0xFFFF6F7A) : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      color: l == cur ? Colors.white : const Color(0xFF9A92BC),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _chips(List<(String, int)> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (k, n) in [('', 0), ...chips])
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              key: ValueKey('shelf-chip-${k.isEmpty ? 'all' : k}'),
              label: Text(
                k.isEmpty
                    ? 'All'
                    : '${k.startsWith('r:') ? k.substring(2) : sourceLabel(k.substring(2))} · $n',
              ),
              selected: _chip == k,
              onSelected: (_) => setState(() {
                _chip = k;
                _rowsShown = 10;
              }),
            ),
          ),
      ],
    ),
  );

  Widget _plank(Color glow) => Container(
    height: 12,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF6A4EA8), Color(0xFF3E2C6E)],
      ),
      boxShadow: [
        const BoxShadow(
          color: Color(0x99000000),
          blurRadius: 12,
          offset: Offset(0, 7),
        ),
        BoxShadow(
          color: glow.withValues(alpha: 0.28),
          blurRadius: 18,
          offset: const Offset(0, -4),
        ),
      ],
    ),
  );

  /// One shelf: up to [_per] pieces standing on a plank, a letter tab on
  /// the first of each letter.
  Widget _shelf(BuildContext context, int row, double itemW, double pieceH) {
    final store = StoreScope.read(context);
    final from = row * _per;
    final items = _sorted.sublist(from, (from + _per).clamp(0, _sorted.length));
    final glow = switch (_kind) {
      _Kind.roms => const Color(0xFFFF7A59),
      _Kind.games => const Color(0xFF4FD8FF),
      _Kind.all => const Color(0xFFFFD166),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: pieceH + 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (k, (e, info)) in items.indexed) ...[
                if (k > 0) const SizedBox(width: 8),
                Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (from + k == 0 ||
                        shelfLetter(_sorted[from + k - 1].$1.title) !=
                            shelfLetter(e.title))
                      Container(
                        key: ValueKey('shelf-letter-${shelfLetter(e.title)}'),
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFD166),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(5),
                          ),
                        ),
                        child: Text(
                          shelfLetter(e.title),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1A1030),
                          ),
                        ),
                      ),
                    _ShelfItem(
                      key: ValueKey('library-card-${e.title}'),
                      info: info,
                      // In All, carts and discs keep their own smaller size.
                      width: info.media == GameMedia.gameCase
                          ? itemW
                          : itemW.clamp(0, 76).toDouble(),
                      onTap: () => widget.onOpen(e, info),
                      onLongPress: () => _switch(store, info),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        _plank(glow),
        const SizedBox(height: 16),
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
    final pieces = [
      for (final e in all) (e, infoFor(e, over, games[e.title.toLowerCase()])),
    ];
    final nGames = pieces.where((x) => x.$2.media == GameMedia.gameCase).length;
    final nRoms = pieces.length - nGames;
    final romTitles = {
      for (final x in pieces)
        if (x.$2.media != GameMedia.gameCase) x.$1.title,
    };
    bool isRom(LibraryEntry e) => romTitles.contains(e.title);
    String chipOf(LibraryEntry e) => isRom(e)
        ? 'r:${e.system.isEmpty ? 'Other' : e.system}'
        : 'g:${e.source}';
    final mine = [
      for (final x in pieces)
        if (_kind == _Kind.all ||
            (x.$2.media != GameMedia.gameCase) == (_kind == _Kind.roms))
          x,
    ];
    final counts = <String, int>{};
    for (final x in mine) {
      final k = chipOf(x.$1);
      if (k.isNotEmpty) counts[k] = (counts[k] ?? 0) + 1;
    }
    final chips = [for (final e in counts.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final q = _q.trim().toLowerCase();
    _sorted =
        [
          for (final x in mine)
            if ((q.isEmpty || x.$1.title.toLowerCase().contains(q)) &&
                (_chip.isEmpty || chipOf(x.$1) == _chip))
              x,
        ]..sort((a, b) {
          final la = _letters.indexOf(shelfLetter(a.$1.title));
          final lb = _letters.indexOf(shelfLetter(b.$1.title));
          return la != lb
              ? la - lb
              : a.$1.title.toLowerCase().compareTo(b.$1.title.toLowerCase());
        });
    // All: cases set the shelf height; carts stand smaller beside them.
    final itemW = _roms ? 74.0 : 96.0;
    final pieceH = _roms ? itemW * 1.12 : itemW * 1.42;
    _rowH = pieceH + 18 + 12 + 16;

    final search = TextField(
      key: const ValueKey('library-search'),
      controller: _searchC,
      decoration: InputDecoration(
        suffixIcon: micSuffix(context, _searchC),
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: switch (_kind) {
          _Kind.roms => 'Search $nRoms ROMs',
          _Kind.games => 'Search $nGames games',
          _Kind.all => 'Search ${nGames + nRoms}',
        },
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(99),
          borderSide: BorderSide.none,
        ),
      ),
    );
    final line = Text(
      [
        '$nGames ${nGames == 1 ? 'game' : 'games'}',
        if (nRoms > 0 || (dev?.romCount ?? 0) > 0)
          '${nRoms > 0 ? nRoms : dev!.romCount} ROMs',
        'long press to switch Retro/Modern',
      ].join(' · '),
      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
    );
    final empty = Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Text(
        all.isEmpty
            ? 'Pair Calm Companion to see every game on this device.'
            : mine.isEmpty
            ? (_roms ? 'No ROMs yet.' : 'No games yet.')
            : 'Nothing matches.',
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final railW = widget.fill ? 54.0 : 0.0;
        final w = box.maxWidth - railW;
        _per = ((w + 8) / (itemW + 8)).floor().clamp(2, 12);
        final rows = (_sorted.length / _per).ceil();
        if (!widget.fill) {
          final shownRows = rows.clamp(0, _rowsShown);
          return Column(
            key: const ValueKey('game-shelf'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              line,
              const SizedBox(height: 8),
              search,
              const SizedBox(height: 8),
              _kindSwitch(tall: false),
              const SizedBox(height: 6),
              _chips(chips),
              const SizedBox(height: 16),
              if (_sorted.isEmpty) empty,
              for (var r = 0; r < shownRows; r++)
                _shelf(context, r, itemW, pieceH),
              if (rows > shownRows)
                TextButton(
                  key: const ValueKey('library-more'),
                  onPressed: () => setState(() => _rowsShown += 10),
                  child: Text(
                    'Show more (${_sorted.length - shownRows * _per})',
                  ),
                ),
            ],
          );
        }
        return Column(
          key: const ValueKey('game-shelf'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.only(right: railW),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  line,
                  const SizedBox(height: 8),
                  search,
                  const SizedBox(height: 8),
                  _chips(chips),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    right: railW,
                    child: _sorted.isEmpty
                        ? Align(alignment: Alignment.topLeft, child: empty)
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            transitionBuilder: (c, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(
                                position: Tween(
                                  begin: const Offset(0, 0.04),
                                  end: Offset.zero,
                                ).animate(a),
                                child: c,
                              ),
                            ),
                            child: ListView.builder(
                              key: ValueKey('shelf-rows-${_kind.name}'),
                              controller: _scroll,
                              padding: const EdgeInsets.only(
                                top: 16,
                                bottom: 24,
                              ),
                              itemExtent: _rowH,
                              itemCount: rows,
                              itemBuilder: (context, r) =>
                                  _shelf(context, r, itemW, pieceH),
                            ),
                          ),
                  ),
                  // The rail: Games / ROMs, then A–Z.
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 12,
                    width: railW - 6,
                    child: Column(
                      children: [
                        _kindSwitch(tall: true),
                        const SizedBox(height: 8),
                        Expanded(child: _az()),
                      ],
                    ),
                  ),
                  if (_bubble != null)
                    Positioned(
                      right: railW + 8,
                      top: 120,
                      child: Container(
                        key: const ValueKey('shelf-bubble'),
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF6F7A),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: const [
                            BoxShadow(color: Color(0x88FF6F7A), blurRadius: 20),
                          ],
                        ),
                        child: Text(
                          _bubble!,
                          style: const TextStyle(
                            fontFamily: 'PressStart2P',
                            fontSize: 20,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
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
