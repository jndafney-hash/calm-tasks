import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/blocks.dart';
import '../../core/clay.dart';
import '../../core/supplies.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'clay_ui.dart';
import 'project_screen.dart' show blocksOf;
import 'supplies_ui.dart' show SupplySearchScreen;

/// The Clay Library (build 326): your clay by brand › line › color, with
/// every catalog color as a clay ball. A brand dropdown (★ primary first),
/// line chips, filters, and a sheet per color (how many, running low,
/// wishlist, compare prices). With [pieceId] it picks that piece's colors.
class ClayLibraryPage extends StatefulWidget {
  const ClayLibraryPage({super.key, required this.listId, this.pieceId});
  final int listId;
  final String? pieceId;

  static Route<void> route(int listId, {String? pieceId}) => MaterialPageRoute(
    builder: (_) => ClayLibraryPage(listId: listId, pieceId: pieceId),
  );

  @override
  State<ClayLibraryPage> createState() => _ClayLibraryPageState();
}

enum _Show { all, have, low, wish, missing }

class _ClayLibraryPageState extends State<ClayLibraryPage> {
  String? _brand;
  String? _line;
  _Show _show = _Show.all;
  ClayFinish? _finish;

  TaskStore get _store => StoreScope.read(context);
  ClayData get _data => clayOf(_store, widget.listId);
  Future<void> _save(ClayData d) => saveClay(_store, widget.listId, d);

  ClayPiece? _piece(ClayData d) =>
      d.pieces.where((p) => p.id == widget.pieceId).firstOrNull;

  void _pick(String brand, {String? line}) => setState(() {
    _brand = brand;
    _line = line;
    _finish = null;
  });

  Future<void> _addBrand() async {
    final b = await clayAsk(context, 'Add a brand', hint: 'Souffle, Pardo…');
    if (b == null || !mounted) return;
    final l = await clayAsk(context, 'A line of $b', hint: b);
    final d = _data;
    await _save(
      d.copyWith(
        extraLines: {
          ...d.extraLines,
          b: [...?d.extraLines[b], l ?? b],
        },
      ),
    );
    _pick(b, line: l ?? b);
  }

  Future<void> _addLine(String brand) async {
    final l = await clayAsk(context, 'Add a $brand line', hint: 'Line name');
    if (l == null) return;
    final d = _data;
    await _save(
      d.copyWith(
        extraLines: {
          ...d.extraLines,
          brand: [...?d.extraLines[brand], l],
        },
      ),
    );
    _pick(brand, line: l);
  }

  Future<void> _addColor(String brand, String line) async {
    final c = await pickClayColor(context, 'Add a $line color');
    if (c == null) return;
    await _save(
      putStock(
        _data,
        ClayStock(
          brand: brand,
          line: line,
          name: c.$1,
          color: c.$2,
          count: 1,
          custom: true,
        ),
      ),
    );
  }

  Future<void> _toggleForPiece(ClayStock s) async {
    final d = _data;
    final p = _piece(d);
    if (p == null) return;
    final has = p.colors.contains(s.key);
    await _save(
      d.copyWith(
        pieces: [
          for (final x in d.pieces)
            x.id == p.id
                ? x.copyWith(
                    colors: has
                        ? [
                            for (final k in x.colors)
                              if (k != s.key) k,
                          ]
                        : [...x.colors, s.key],
                  )
                : x,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = clayOf(store, widget.listId);
    final brands = clayBrands(d);
    final brand = brands.contains(_brand) ? _brand! : brands.first;
    final lines = clayLines(d, brand);
    final line = lines.contains(_line) ? _line! : lines.firstOrNull ?? brand;
    final all = lineColors(d, brand, line);
    final finishes = {
      for (final c in all)
        if (c.finish != ClayFinish.solid) c.finish,
    };
    bool shows(ClayStock c) =>
        (_finish == null || c.finish == _finish) &&
        switch (_show) {
          _Show.all => true,
          _Show.have => c.count > 0,
          _Show.low => c.status == ColorStatus.low,
          _Show.wish => c.wish,
          _Show.missing => c.count <= 0,
        };
    final colors = all.where(shows).toList();
    final piece = _piece(d);
    final sum = librarySummary(d, brand: brand);
    final scheme = Theme.of(context).colorScheme;
    int n(_Show s) => all
        .where(
          (c) => switch (s) {
            _Show.all => true,
            _Show.have => c.count > 0,
            _Show.low => c.status == ColorStatus.low,
            _Show.wish => c.wish,
            _Show.missing => c.count <= 0,
          },
        )
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text(piece == null ? 'Clay Stash' : 'Colors for ${piece.name}'),
      ),
      bottomNavigationBar: piece == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: FilledButton(
                  key: const ValueKey('clay-pick-done'),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Done · ${piece.colors.length} '
                    '${piece.colors.length == 1 ? 'color' : 'colors'}',
                  ),
                ),
              ),
            ),
      body: ListView(
        key: const ValueKey('clay-library'),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          Row(
            children: [
              MenuAnchor(
                builder: (context, menu, _) => FilledButton.tonal(
                  key: const ValueKey('clay-brand-menu'),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (brand == d.primary) const Text('★ '),
                      Text(
                        brand,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const Icon(Icons.arrow_drop_down_rounded),
                    ],
                  ),
                ),
                menuChildren: [
                  for (final b in brands) ...[
                    MenuItemButton(
                      key: ValueKey('clay-brand-$b'),
                      leadingIcon: Text(b == d.primary ? '★' : ' '),
                      trailingIcon: Text(
                        _blocks(librarySummary(d, brand: b).blocks),
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () => _pick(b),
                      child: Text(
                        b,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (b == brand)
                      for (final l in clayLines(d, b))
                        MenuItemButton(
                          key: ValueKey('clay-menu-line-$l'),
                          leadingIcon: const SizedBox(width: 18),
                          trailingIcon: Text(
                            '${librarySummary(d, brand: b, line: l).colors}'
                            ' / ${lineColors(d, b, l).length}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () => _pick(b, line: l),
                          child: Text(l),
                        ),
                  ],
                  const Divider(height: 8),
                  MenuItemButton(
                    key: const ValueKey('clay-add-brand'),
                    leadingIcon: const Icon(Icons.add_rounded),
                    onPressed: _addBrand,
                    child: const Text('Add a brand'),
                  ),
                  if (brand != d.primary)
                    MenuItemButton(
                      key: const ValueKey('clay-make-primary'),
                      leadingIcon: const Icon(Icons.star_outline_rounded),
                      onPressed: () => _save(d.copyWith(primary: brand)),
                      child: Text('Make $brand my primary brand'),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${lines.length} ${lines.length == 1 ? 'line' : 'lines'}'
                  ' · ${_blocks(sum.blocks)}'
                  '${sum.low > 0 ? ' · ${sum.low} low' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final l in lines)
                ChoiceChip(
                  key: ValueKey('clay-line-$l'),
                  label: Text(l),
                  selected: l == line,
                  onSelected: (_) => _pick(brand, line: l),
                ),
              ActionChip(
                key: const ValueKey('clay-add-line'),
                label: const Text('＋ Line'),
                onPressed: () => _addLine(brand),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (s, label) in [
                (_Show.all, 'All'),
                (_Show.have, 'I have'),
                (_Show.low, 'Low'),
                (_Show.wish, 'Wishlist'),
                (_Show.missing, "Don't have"),
              ])
                ChoiceChip(
                  key: ValueKey('clay-show-${s.name}'),
                  visualDensity: VisualDensity.compact,
                  label: Text('$label ${n(s)}'),
                  selected: _show == s,
                  onSelected: (_) => setState(() => _show = s),
                ),
              for (final f in finishes)
                FilterChip(
                  key: ValueKey('clay-finish-${f.name}'),
                  visualDensity: VisualDensity.compact,
                  label: Text(finishLabel(f)),
                  selected: _finish == f,
                  onSelected: (on) => setState(() => _finish = on ? f : null),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 4,
            runSpacing: 12,
            children: [
              for (final c in colors)
                _Swatch(
                  stock: c,
                  picked: piece?.colors.contains(c.key),
                  onTap: piece != null
                      ? () => _toggleForPiece(c)
                      : () => openClayColor(context, widget.listId, c),
                  onLongPress: () => openClayColor(context, widget.listId, c),
                ),
              SizedBox(
                width: 76,
                child: InkWell(
                  key: const ValueKey('clay-add-color'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _addColor(brand, line),
                  child: Column(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.outline),
                        ),
                        child: const Icon(Icons.add_rounded),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Add a color',
                        style: TextStyle(fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (colors.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                all.isEmpty
                    ? 'No colors listed for $line yet: add the ones you have.'
                    : 'None here with this filter.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 14),
          Text(
            piece != null
                ? 'Tap colors to use them in ${piece.name}; hold one for '
                      'how many you have.'
                : 'Colors are close matches from the brand’s chart. Tap one '
                      'for how many you have, running low or prices.',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _blocks(int n) => '$n ${n == 1 ? 'block' : 'blocks'}';

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.stock,
    required this.onTap,
    this.onLongPress,
    this.picked,
  });
  final ClayStock stock;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// In pick mode: whether the piece uses it.
  final bool? picked;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 76,
    child: InkWell(
      key: ValueKey('clay-color-${stock.name}'),
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClayBall(
                  color: Color(stock.color),
                  finish: stock.finish,
                  size: 44,
                  status: stock.count > 0 || stock.low ? stock.status : null,
                  faded: stock.count <= 0 && picked == null,
                  count: stock.count,
                ),
                if (picked == true)
                  const Positioned(
                    left: -4,
                    bottom: -2,
                    child: CircleAvatar(
                      radius: 10,
                      child: Icon(Icons.check_rounded, size: 14),
                    ),
                  ),
                if (stock.wish)
                  const Positioned(
                    left: -4,
                    top: -4,
                    child: Text('♡', style: TextStyle(fontSize: 13)),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              stock.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, height: 1.15),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A color's sheet: how many you have, running low, wishlist, prices.
Future<void> openClayColor(
  BuildContext context,
  int listId,
  ClayStock start,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (s) => StatefulBuilder(
    builder: (s, set) {
      final store = StoreScope.read(s);
      final c = clayColor(clayOf(store, listId), start.key) ?? start;
      Future<void> put(ClayStock n) async {
        await saveClay(store, listId, putStock(clayOf(store, listId), n));
        set(() {});
      }

      final (status, statusColor) = switch (c.status) {
        ColorStatus.have => ('You have it', const Color(0xFF16794A)),
        ColorStatus.low => ('Running low', const Color(0xFF8A6200)),
        ColorStatus.out => ("You don't have it", const Color(0xFFA33333)),
      };
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClayBall(color: Color(c.color), finish: c.finish, size: 58),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${c.brand} · ${c.line}'.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          c.name,
                          key: const ValueKey('clay-sheet-name'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          c.finish == ClayFinish.solid
                              ? status
                              : '$status · ${finishLabel(c.finish)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'I have',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('clay-count-minus'),
                    onPressed: c.count > 0
                        ? () => put(c.copyWith(count: c.count - 1))
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${c.count}',
                      key: const ValueKey('clay-count'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('clay-count-plus'),
                    onPressed: () =>
                        put(c.copyWith(count: c.count + 1, wish: false)),
                    icon: const Icon(Icons.add_rounded),
                  ),
                  const SizedBox(width: 6),
                  Text(c.count == 1 ? 'block' : 'blocks'),
                ],
              ),
              SwitchListTile(
                key: const ValueKey('clay-low'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Running low'),
                value: c.low,
                onChanged: (v) => put(c.copyWith(low: v)),
              ),
              SwitchListTile(
                key: const ValueKey('clay-wish'),
                contentPadding: EdgeInsets.zero,
                title: const Text('On my wishlist'),
                value: c.wish,
                onChanged: (v) => put(c.copyWith(wish: v)),
              ),
              if (clayEstimateText(c.line) case final est when est.isNotEmpty)
                EstimateTag(
                  key: const ValueKey('clay-estimate'),
                  text: est,
                  why:
                      'A typical store price, not a live one. Compare '
                      'prices shows real prices from stores.',
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      key: const ValueKey('clay-shop'),
                      onPressed: () => shopClay(s, listId, c),
                      child: const Text('Compare prices'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('clay-add-shopping'),
                      onPressed: () async {
                        await addClayToShopping(store, listId, c);
                        if (s.mounted) {
                          ScaffoldMessenger.maybeOf(s)?.showSnackBar(
                            SnackBar(
                              content: Text('${c.name} added to Shopping'),
                            ),
                          );
                        }
                      },
                      child: const Text('Add to Shopping'),
                    ),
                  ),
                ],
              ),
              if (c.custom)
                TextButton(
                  key: const ValueKey('clay-remove-color'),
                  onPressed: () async {
                    final d = clayOf(store, listId);
                    await saveClay(
                      store,
                      listId,
                      d.copyWith(
                        library: [
                          for (final x in d.library)
                            if (x.key != c.key) x,
                        ],
                      ),
                    );
                    if (s.mounted) Navigator.pop(s);
                  },
                  child: const Text('Remove this color'),
                ),
            ],
          ),
        ),
      );
    },
  ),
);

/// What a color is called when shopping for it.
String clayShoppingName(ClayStock c) {
  if (c.brand == myClayBrand) return '${c.name} polymer clay';
  // "Fimo Effect" already says Fimo; "Kato Polyclay" is the brand.
  final line = c.line.startsWith(c.brand) ? c.line : '${c.brand} ${c.line}';
  return '$line ${c.name} polymer clay';
}

/// Onto the Shopping list under the project's materials field.
Future<void> addClayToShopping(TaskStore store, int listId, ClayStock c) =>
    ShoppingList.of(store)
        .add(clayShoppingName(c), ref: supplyRef(listId, SupplyRole.materials));

/// Prices for [c] from many stores (the project's price search), in
/// the project's materials field (made as "Clay" if it isn't there).
Future<void> shopClay(BuildContext context, int listId, ClayStock c) async {
  final store = StoreScope.read(context);
  final project = store.index.list(listId);
  if (project == null) return;
  final nav = Navigator.of(context);
  final blocks = blocksOf(store, listId);
  var b = blocks
      .where(
        (x) => x.kind == BlockKind.supplies && x.role == SupplyRole.materials,
      )
      .firstOrNull;
  if (b == null) {
    b = const ProjectBlock(
      BlockKind.supplies,
      role: SupplyRole.materials,
      label: 'Clay',
    );
    await store.setPref('blocks.$listId', encodeBlocks([...blocks, b]));
  }
  nav.push(SupplySearchScreen.route(project, b, query: clayShoppingName(c)));
}

/// A piece's colors: have / low / don't have, shop the rest, or pick.
Future<void> openPieceColors(
  BuildContext context,
  int listId,
  String pieceId,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (s) => StatefulBuilder(
    builder: (s, set) {
      final store = StoreScope.of(s);
      final d = clayOf(store, listId);
      final p = d.pieces.where((x) => x.id == pieceId).firstOrNull;
      if (p == null) return const SizedBox.shrink();
      final colors = [for (final k in p.colors) ?clayColor(d, k)];
      final need = [
        for (final c in colors)
          if (c.status != ColorStatus.have) c,
      ];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Colors for ${p.name}',
                style: Theme.of(s).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (colors.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Pick the colors this piece needs to see if you have '
                    'them.',
                  ),
                ),
              for (final c in colors)
                ListTile(
                  key: ValueKey('piece-color-${c.name}'),
                  contentPadding: EdgeInsets.zero,
                  leading: ClayBall(
                    color: Color(c.color),
                    finish: c.finish,
                    size: 34,
                    status: c.status,
                  ),
                  title: Text(c.name),
                  subtitle: Text(
                    '${c.brand} ${c.line} · ${switch (c.status) {
                      ColorStatus.have => 'have ${c.count}',
                      ColorStatus.low => '${c.count} left',
                      ColorStatus.out => "don't have",
                    }}',
                  ),
                  trailing: c.status == ColorStatus.have
                      ? const Chip(
                          label: Text('✓ Have'),
                          visualDensity: VisualDensity.compact,
                        )
                      : FilledButton.tonal(
                          key: ValueKey('piece-shop-${c.name}'),
                          onPressed: () => shopClay(s, listId, c),
                          child: const Text('Shop ›'),
                        ),
                  onTap: () => openClayColor(s, listId, c),
                ),
              const SizedBox(height: 6),
              FilledButton.tonalIcon(
                key: const ValueKey('piece-pick-colors'),
                onPressed: () async {
                  await Navigator.of(s)
                      .push(ClayLibraryPage.route(listId, pieceId: pieceId));
                  set(() {});
                },
                icon: const Icon(Icons.palette_outlined),
                label: const Text('Pick colors from your stash'),
              ),
              if (need.isNotEmpty) ...[
                const SizedBox(height: 8),
                FilledButton(
                  key: const ValueKey('piece-add-need'),
                  onPressed: () async {
                    for (final c in need) {
                      await addClayToShopping(store, listId, c);
                    }
                    if (s.mounted) {
                      ScaffoldMessenger.maybeOf(s)?.showSnackBar(
                        SnackBar(
                          content: Text(
                            '${need.length} '
                            '${need.length == 1 ? 'color' : 'colors'} '
                            'added to Shopping',
                          ),
                        ),
                      );
                    }
                  },
                  child: Text('Add ${need.length} to get to Shopping'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  ),
);

/// A clay-ball swatch: the color with a soft highlight, a fingerprint
/// and its finish (pearl sheen, metallic, glitter, stone, translucent).
/// [status] adds an amber ring (low) or a dashed red one (don't have);
/// [count] a ×N badge.
class ClayBall extends StatelessWidget {
  const ClayBall({
    super.key,
    required this.color,
    this.finish = ClayFinish.solid,
    this.size = 44,
    this.status,
    this.count = 0,
    this.faded = false,
  });
  final Color color;
  final ClayFinish finish;
  final double size;
  final ColorStatus? status;
  final int count;
  final bool faded;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size + 10,
    height: size + 10,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: faded ? 0.55 : 1,
            child: CustomPaint(
              painter: _BallPainter(color, finish, status, size),
            ),
          ),
        ),
        if (count > 0)
          Positioned(
            right: -2,
            top: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF1F6B57),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Text(
                '×$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _BallPainter extends CustomPainter {
  _BallPainter(this.color, this.finish, this.status, this.d);
  final Color color;
  final ClayFinish finish;
  final ColorStatus? status;
  final double d;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = d / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    // Soft shadow under the ball.
    canvas.drawCircle(
      c + Offset(0, r * 0.14),
      r * 0.96,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.16),
    );
    final base = finish == ClayFinish.translucent
        ? color.withValues(alpha: 0.78)
        : color;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.05,
          colors: [
            Color.lerp(base, Colors.white, 0.28)!,
            base,
            Color.lerp(base, Colors.black, 0.22)!,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(rect));
    switch (finish) {
      case ClayFinish.pearl:
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = SweepGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.45),
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.3),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(rect),
        );
      case ClayFinish.metallic:
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.55),
                Colors.white.withValues(alpha: 0),
                Colors.black.withValues(alpha: 0.25),
                Colors.white.withValues(alpha: 0.2),
              ],
              stops: const [0, 0.4, 0.7, 1],
            ).createShader(rect),
        );
      case ClayFinish.glitter || ClayFinish.stone:
        final rnd = math.Random(color.toARGB32());
        final dot = Paint();
        for (var i = 0; i < (r * 2.2).round(); i++) {
          final a = rnd.nextDouble() * math.pi * 2;
          final dist = math.sqrt(rnd.nextDouble()) * r;
          dot.color = finish == ClayFinish.glitter
              ? Colors.white.withValues(alpha: 0.5 + rnd.nextDouble() * 0.5)
              : (rnd.nextBool() ? Colors.black : Colors.white).withValues(
                  alpha: 0.35,
                );
          canvas.drawCircle(
            c + Offset(math.cos(a) * dist, math.sin(a) * dist),
            r * (finish == ClayFinish.glitter ? 0.035 : 0.05),
            dot,
          );
        }
      case ClayFinish.solid || ClayFinish.translucent:
        break;
    }
    // Fingerprint: faint rings off to one side, like pressed clay.
    final print = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, r * 0.03)
      ..color = Colors.black.withValues(alpha: 0.06);
    final pc = c + Offset(r * 0.38, r * 0.42);
    for (var i = 1; i <= 5; i++) {
      canvas.drawOval(
        Rect.fromCenter(center: pc, width: r * 0.26 * i, height: r * 0.2 * i),
        print,
      );
    }
    canvas.restore();
    // Highlight.
    canvas.drawCircle(
      c + Offset(-r * 0.36, -r * 0.42),
      r * 0.32,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.75),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: c + Offset(-r * 0.36, -r * 0.42),
                radius: r * 0.32,
              ),
            ),
    );
    // Light colors get a faint edge so they show on pale cards.
    if (color.computeLuminance() > 0.8) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.black.withValues(alpha: 0.12),
      );
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, r * 0.1);
    switch (status) {
      case ColorStatus.low:
        canvas.drawCircle(
          c,
          r + ring.strokeWidth + 1,
          ring..color = const Color(0xFFFFB020),
        );
      case ColorStatus.out:
        ring.color = const Color(0xFFE2525E);
        const dashes = 14;
        final rr = r + ring.strokeWidth + 1;
        for (var i = 0; i < dashes; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: c, radius: rr),
            i * 2 * math.pi / dashes,
            math.pi / dashes,
            false,
            ring,
          );
        }
      case ColorStatus.have || null:
        break;
    }
  }

  @override
  bool shouldRepaint(_BallPainter o) =>
      o.color != color || o.finish != finish || o.status != status || o.d != d;
}

/// Build 330: a price the app guessed. Dashed amber outline and "~", so
/// it never looks like a real price; tap for why.
class EstimateTag extends StatelessWidget {
  const EstimateTag({super.key, required this.text, required this.why});
  final String text;
  final String why;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Tooltip(
      message: why,
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: const Color(0xFFFFF4DC),
          border: Border.all(color: const Color(0xFFE5A93B)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              size: 15,
              color: Color(0xFF8A6200),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF8A6200),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
