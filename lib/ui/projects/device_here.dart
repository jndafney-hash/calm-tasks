import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import '../../core/gaming.dart';
import '../../core/library.dart';
import '../../data/library_store.dart';
import '../store_scope.dart';
import 'device_sections.dart';
import 'game_media.dart';
import 'game_shelf.dart';
import 'gaming_look.dart';
import 'gaming_widgets.dart';
import 'shelf_page.dart';

// Build 312: the device page's storage and "On this device" shelf, all
// from Calm Companion, and the Calm Companion logo in place of "cc".

// ── Calm Companion logo ──────────────────────────────────────────────

/// The Calm Companion logo: a phone linked to a handheld on a round
/// badge. Green when it's connected, gray when it's away. Tap it for a
/// little bubble that says what it means.
class CcLogo extends StatelessWidget {
  const CcLogo({
    super.key,
    this.size = 18,
    this.on = true,
    this.message = 'Measured by Calm Companion',
  });
  final double size;
  final bool on;

  /// What the bubble says.
  final String message;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 3),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.elasticOut,
        builder: (_, v, c) => Transform.scale(scale: v, child: c),
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _CcLogoPainter(on)),
        ),
      ),
    );
  }
}

class _CcLogoPainter extends CustomPainter {
  _CcLogoPainter(this.on);
  final bool on;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 180;
    canvas.scale(s);
    final colors = on
        ? const [Color(0xFFC9F7DA), Color(0xFF5FBF8A), Color(0xFF2F7A58)]
        : const [Color(0xFFE4E6EE), Color(0xFF9EA3B5), Color(0xFF5F6478)];
    canvas.drawCircle(
      const Offset(90, 90),
      86,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 0.75,
          stops: const [0, 0.55, 1],
          colors: colors,
        ).createShader(const Rect.fromLTWH(0, 0, 180, 180)),
    );
    final white = Paint()..color = Colors.white;
    RRect r(double x, double y, double w, double h, double rad) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(rad),
        );
    // The phone.
    canvas.drawRRect(r(34, 56, 34, 62, 9), white);
    canvas.drawRRect(
      r(40, 64, 22, 38, 4),
      Paint()..color = on ? const Color(0xFF4C6FB0) : const Color(0xFF6C7186),
    );
    // The handheld.
    final dark = Paint()..color = colors[2];
    canvas.drawRRect(r(96, 70, 58, 34, 12), white);
    canvas.drawRRect(r(113, 76, 24, 22, 3), dark);
    canvas.drawCircle(const Offset(104, 87), 3.5, dark);
    canvas.drawCircle(const Offset(146, 87), 3.5, dark);
    // The link between them.
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var x = 71.0; x < 94; x += 9) {
      canvas.drawLine(Offset(x, 88), Offset(x + 2, 88), line);
    }
    // The smile.
    canvas.drawPath(
      Path()
        ..moveTo(80, 138)
        ..cubicTo(86, 144, 94, 144, 100, 138),
      line..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_CcLogoPainter old) => old.on != on;
}

/// "2 min ago", "3 h ago", "Dec 20".
String ccAgo(DateTime? t, DateTime now) {
  if (t == null) return '';
  final d = now.difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${m[t.month - 1]} ${t.day}';
}

// ── Storage ──────────────────────────────────────────────────────────

String hereSize(int mb) => mb >= 1024 * 1024
    ? '${(mb / 1024 / 1024).toStringAsFixed(1)} TB'
    : mb >= 1024
    ? '${(mb / 1024).round()} GB'
    : '$mb MB';

/// Totals first (free of total, one bar split into games, ROMs and the
/// rest), then one thin line per drive.
class DeviceStorage extends StatelessWidget {
  const DeviceStorage({super.key, required this.device});
  final Device device;

  @override
  Widget build(BuildContext context) {
    final d = device;
    final look = GamingLook.of(context);
    final scheme = Theme.of(context).colorScheme;
    final total = d.drives.fold<int>(0, (n, x) => n + x.totalMb);
    final free = d.drives.fold<int>(0, (n, x) => n + x.freeMb);
    final used = math.max(0, total - free);
    final games = math.min(d.gamesMb, used);
    final roms = math.min(d.romsMb, used - games);
    final other = math.max(0, used - games - roms);
    final cGames = look?.b ?? const Color(0xFF7C8CFF);
    final cRoms = look?.a ?? const Color(0xFFFF6B9A);
    const cOther = Color(0xFF9AA0C8);
    final nRoms = d.romSets.fold<int>(0, (n, r) => n + r.count);
    final apps = d.software.length;
    final pct = total == 0 ? 0 : (used * 100 / total).round();
    final sub = TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant);
    Widget key(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(t, style: sub),
      ],
    );
    return Column(
      key: const ValueKey('device-storage'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: hereSize(free),
                style:
                    look?.title(size: look.retro ? 13 : 20, color: look.c) ??
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
              TextSpan(
                text: '  free of ${hereSize(total)} · $pct% used',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 7),
        _SplitBar(
          key: const ValueKey('device-space-split'),
          total: total,
          parts: [(games, cGames), (roms, cRoms), (other, cOther)],
          height: 10,
        ),
        const SizedBox(height: 5),
        Wrap(
          spacing: 10,
          runSpacing: 3,
          children: [
            if (games > 0)
              key(
                cGames,
                'Games ${hereSize(games)}'
                '${d.installed.isEmpty ? '' : ' · ${d.installed.length}'}',
              ),
            if (roms > 0)
              key(
                cRoms,
                'ROMs ${hereSize(roms)}${nRoms > 0 ? ' · $nRoms' : ''}',
              ),
            if (apps > 0) key(const Color(0xFF46D6C2), 'Apps $apps'),
            if (other > 0) key(cOther, 'Other ${hereSize(other)}'),
          ],
        ),
        for (final (i, x) in d.drives.indexed)
          Padding(
            key: ValueKey('drive-$i'),
            padding: const EdgeInsets.only(top: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    driveLabel(x.mount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                Expanded(
                  child: _SplitBar(
                    total: x.totalMb,
                    parts: [
                      (
                        x.totalMb - x.freeMb,
                        look == null
                            ? scheme.primary
                            : (i.isEven ? look.a : look.b),
                      ),
                    ],
                    height: 5,
                    delay: Duration(milliseconds: 120 * (i + 1)),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${hereSize(x.freeMb)} free / ${hereSize(x.totalMb)}',
                  style: sub,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A bar of colored parts out of [total]; it grows in from the left once.
class _SplitBar extends StatelessWidget {
  const _SplitBar({
    super.key,
    required this.total,
    required this.parts,
    required this.height,
    this.delay = Duration.zero,
  });
  final int total;
  final List<(int, Color)> parts;
  final double height;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final retro = GamingLook.of(context)?.retro ?? false;
    return ClipRRect(
      borderRadius: BorderRadius.circular(retro ? 2 : 99),
      child: Container(
        height: height,
        color: Colors.white.withValues(alpha: 0.1),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 900) + delay,
          curve: retro ? const StepCurve(8) : Curves.easeOutCubic,
          builder: (_, v, _) => LayoutBuilder(
            builder: (_, box) => Row(
              children: [
                for (final (mb, c) in parts)
                  if (mb > 0 && total > 0)
                    Container(
                      width: box.maxWidth * (mb / total).clamp(0.0, 1.0) * v,
                      color: c,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── On this device ───────────────────────────────────────────────────

/// One game on the device's shelf, with its size and drive.
typedef HerePiece = ({LibraryEntry entry, int sizeMb, String drive});

/// Games installed on [d] (from cc, plus ones you marked), biggest first.
List<HerePiece> herePieces(List<OwnedGame> owned, Device d, List<Game> marked) {
  final info = {for (final g in d.installed) g.title.toLowerCase(): g};
  final list = [
    for (final e in deviceLibrary(owned, d, marked))
      (
        entry: e,
        sizeMb: info[e.title.toLowerCase()]?.sizeMb ?? 0,
        drive: driveLabel(info[e.title.toLowerCase()]?.drive ?? ''),
      ),
  ];
  list.sort((a, b) => b.sizeMb.compareTo(a.sizeMb));
  return list;
}

/// Three shelves of the games on this device; the rest fold behind
/// "＋ N more". Tap a game for its card; tap anywhere else for the full
/// shelf, filtered to this device.
class DeviceShelfHere extends StatefulWidget {
  const DeviceShelfHere({
    super.key,
    required this.listId,
    required this.device,
    required this.marked,
  });
  final int listId;
  final Device device;
  final List<Game> marked;

  @override
  State<DeviceShelfHere> createState() => _DeviceShelfHereState();
}

class _DeviceShelfHereState extends State<DeviceShelfHere> {
  bool _roms = false;

  void _all() {
    openShelfPage(context, widget.listId, deviceId: widget.device.id);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final look = GamingLook.of(context);
    final d = widget.device;
    final over = GameShelf.overrides(store, widget.listId);
    final byTitle = {for (final g in widget.marked) g.title.toLowerCase(): g};
    final pieces = herePieces(
      LibraryStore.owned(store, widget.listId),
      d,
      widget.marked,
    );
    final infos = [
      for (final p in pieces)
        GameShelf.infoFor(p.entry, over, byTitle[p.entry.title.toLowerCase()]),
    ];
    final games = [
      for (final (i, p) in pieces.indexed)
        if (infos[i].media == GameMedia.gameCase) (p, infos[i]),
    ];
    final romPieces = [
      for (final (i, p) in pieces.indexed)
        if (infos[i].media != GameMedia.gameCase) (p, infos[i]),
    ];
    final hasRoms = d.romSets.isNotEmpty || romPieces.isNotEmpty;
    final roms = _roms && hasRoms;
    final count = games.length + romPieces.length;
    final title = Row(
      children: [
        Expanded(
          child: Text(
            '📚 On this device',
            style:
                look?.title(size: look.retro ? 11 : 16, color: Colors.white) ??
                const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        Text(
          count == 0
              ? 'Game shelf ›'
              : '$count ${count == 1 ? 'game' : 'games'} ›',
          key: const ValueKey('device-see-all'),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: look?.c ?? scheme.primary,
          ),
        ),
      ],
    );
    Widget seg(bool v, String label) {
      final on = roms == v;
      return GestureDetector(
        key: ValueKey('here-${v ? 'roms' : 'games'}'),
        onTap: () => setState(() => _roms = v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: on
                ? (look?.a ?? scheme.primary).withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: on ? Colors.white : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      key: const ValueKey('device-games-here'),
      behavior: HitTestBehavior.opaque,
      onTap: _all,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: 2),
          Text(
            'Installed games cc found · biggest first',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
          if (hasRoms) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                seg(false, '🎮 Games'),
                const SizedBox(width: 6),
                seg(true, '💾 ROMs'),
              ],
            ),
          ],
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: KeyedSubtree(
              key: ValueKey(roms),
              child: roms
                  ? _romShelf(context, romPieces)
                  : _gameShelf(context, games),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      t,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  Widget _gameShelf(BuildContext context, List<(HerePiece, MediaInfo)> games) {
    if (games.isEmpty) {
      return _empty(
        context,
        widget.device.companion == null
            ? 'Pair Calm Companion to see the games on this device.'
            : 'No games installed here yet.',
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        const itemW = 78.0;
        final per = ((box.maxWidth + 8) / (itemW + 8)).floor().clamp(2, 10);
        final shown = math.min(games.length, per * 3);
        final rows = (shown / per).ceil();
        final more = games.length - shown;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var r = 0; r < rows; r++)
              _plank(context, [
                for (var i = r * per; i < math.min(shown, (r + 1) * per); i++)
                  _HereCase(
                    key: ValueKey('here-game-$i'),
                    piece: games[i].$1,
                    info: games[i].$2,
                    width: itemW,
                    index: i,
                    onTap: () => _card(context, games[i].$1, games[i].$2),
                  ),
              ]),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Center(
                  child: Text(
                    '＋ $more more on this device ▾',
                    key: const ValueKey('here-more'),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color:
                          GamingLook.of(context)?.c ??
                          Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _romShelf(BuildContext context, List<(HerePiece, MediaInfo)> pieces) {
    final sets = [...widget.device.romSets]
      ..sort((a, b) => b.sizeMb.compareTo(a.sizeMb));
    if (sets.isEmpty && pieces.isEmpty) return _empty(context, 'No ROMs yet.');
    final look = GamingLook.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, r) in sets.take(12).indexed)
          Container(
            key: ValueKey('here-romset-$i'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: (look?.a ?? const Color(0xFFFF6B9A)).withValues(
                alpha: 0.16,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r.system.toUpperCase()} ROMs · ${r.count}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                if (r.sizeMb > 0)
                  Text(
                    hereSize(r.sizeMb),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFF2B544),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        for (final (i, p) in pieces.take(12).indexed)
          _HereCase(
            key: ValueKey('here-rom-$i'),
            piece: p.$1,
            info: p.$2,
            width: 66,
            index: i,
            onTap: () => _card(context, p.$1, p.$2),
          ),
      ],
    );
  }

  /// One shelf: the cases standing on a plank.
  Widget _plank(BuildContext context, List<Widget> items) {
    final look = GamingLook.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            height: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                  colors: [
                    (look?.b ?? const Color(0xFF7C8CFF)).withValues(alpha: 0.5),
                    (look?.a ?? const Color(0xFFFF6B9A)).withValues(
                      alpha: 0.35,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Wrap(spacing: 8, children: items),
        ],
      ),
    );
  }

  Future<void> _card(BuildContext context, HerePiece p, MediaInfo info) =>
      showHereGame(
        context,
        listId: widget.listId,
        device: widget.device,
        piece: p,
        info: info,
      );
}

/// A case on the device shelf with its drive and size under it. Pops up
/// a little when pressed.
class _HereCase extends StatefulWidget {
  const _HereCase({
    super.key,
    required this.piece,
    required this.info,
    required this.width,
    required this.index,
    required this.onTap,
  });
  final HerePiece piece;
  final MediaInfo info;
  final double width;
  final int index;
  final VoidCallback onTap;

  @override
  State<_HereCase> createState() => _HereCaseState();
}

class _HereCaseState extends State<_HereCase> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.piece;
    final still = MediaQuery.disableAnimationsOf(context);
    final line = [
      if (p.drive.isNotEmpty) p.drive,
      if (p.sizeMb > 0) hereSize(p.sizeMb),
    ].join(' · ');
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: Duration(milliseconds: 380 + 45 * math.min(widget.index, 12)),
      curve: Curves.easeOutBack,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c),
      ),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: SizedBox(
          width: widget.width,
          child: Column(
            children: [
              AnimatedSlide(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutBack,
                offset: Offset(0, _down ? -0.06 : 0),
                child: Hero(
                  tag: 'here-${widget.info.tag}',
                  child: GameMediaPiece(info: widget.info, width: widget.width),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                line.isEmpty ? ' ' : line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF2B544),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The game's card: where it's installed and how big, hours, the other
/// devices that have it, and its page.
Future<void> showHereGame(
  BuildContext context, {
  required int listId,
  required Device device,
  required HerePiece piece,
  required MediaInfo info,
}) {
  final store = StoreScope.read(context);
  final data = gamingOf(store, listId);
  final t = piece.entry.title.toLowerCase();
  final game = data.games.where((g) => g.title.toLowerCase() == t).firstOrNull;
  final others = [
    for (final x in data.devices)
      if (x.id != device.id &&
          (x.installed.any((g) => g.title.toLowerCase() == t) ||
              (game?.installedOn.contains(x.id) ?? false)))
        x.displayName,
  ];
  final look = GamingLook.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: look?.bg,
    builder: (sheet) {
      final scheme = Theme.of(sheet).colorScheme;
      Widget fact(String icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
      );
      return SafeArea(
        child: Padding(
          key: const ValueKey('here-game-card'),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Hero(
                    tag: 'here-${info.tag}',
                    child: GameMediaPiece(info: info, width: 96),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          piece.entry.title,
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                          ),
                        ),
                        Text(
                          '${sourceLabel(piece.entry.source)} · Installed',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        if (piece.sizeMb > 0 || piece.drive.isNotEmpty)
                          fact(
                            '💾',
                            [
                              if (piece.sizeMb > 0) hereSize(piece.sizeMb),
                              if (piece.drive.isNotEmpty) 'on ${piece.drive}',
                            ].join(' '),
                          ),
                        if ((game?.hours ?? 0) > 0)
                          fact('⏱', '${game!.hours.round()} h played'),
                        fact(
                          '📱',
                          others.isEmpty
                              ? 'Only on ${device.displayName}'
                              : 'Also on ${others.join(' · ')}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('here-game-open'),
                icon: const Icon(Icons.sports_esports_rounded),
                label: const Text('Open game page'),
                onPressed: () {
                  Navigator.pop(sheet);
                  openShelfEntry(
                    context,
                    listId,
                    piece.entry,
                    info,
                    deviceId: device.id,
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
