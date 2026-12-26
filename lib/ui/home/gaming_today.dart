import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/models.dart';
import '../projects/gaming_ui.dart' show openGame, openDevice;
import '../projects/battery_cell.dart';
import '../projects/gaming_widgets.dart' show DeviceIcon, GameArt, gamingOf;
import '../projects/glow_icons.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';
import 'ring_card.dart';

/// Build 290: Gaming's Today card. Half warm plum (Retro), half cool
/// indigo (Modern), split by a glowing line a little 🎮 keeps hopping
/// across. Now Playing (Retro games first, then Modern) and Devices scroll
/// sideways; the apps row ends it.
class GamingTodayCard extends StatelessWidget {
  const GamingTodayCard({super.key, required this.area, this.projects});
  final TaskList area;

  /// The hobby's own projects (folded icons), when it has any.
  final Widget? projects;

  static const plum = Color(0xFF3A1D4A);
  static const indigo = Color(0xFF1D2455);
  static const orange = Color(0xFFFF7A59);
  static const gold = Color(0xFFFFB84F);
  static const pink = Color(0xFFFF4FD8);
  static const cyan = Color(0xFF4FD8FF);
  static const violet = Color(0xFF7C8CFF);
  static const lime = Color(0xFF8CFF5A);

  static const _head = 'ChakraPetch';
  static const _pixel = 'PressStart2P';

  static const look = RingCardLook(
    ink: gold,
    sub: Color(0xFFDCC6E4),
    label: Color(0xFFF2E6F7),
    track: Color(0x33FFFFFF),
    iconFill: Color(0xFF2A1638),
    pickFill: Color(0x1FFFFFFF),
    titleStyle: TextStyle(
      fontFamily: _head,
      fontWeight: FontWeight.w700,
      fontSize: 24,
      letterSpacing: 0.6,
    ),
    summaryStyle: TextStyle(fontFamily: _pixel, fontSize: 7.5, height: 1.6),
    ringLabelStyle: TextStyle(
      fontFamily: _head,
      fontWeight: FontWeight.w600,
      fontSize: 11.5,
    ),
    ringSubStyle: TextStyle(fontFamily: _pixel, fontSize: 6.5, height: 1.7),
  );

  /// Build 376: the games on [x] that are in Playing now (all of them when
  /// none are marked as on it).
  static List<Game> playingOn(Device x, List<Game> playing) {
    final here = [
      for (final g in playing)
        if (g.installedOn.contains(x.id)) g,
    ];
    return here.isEmpty ? playing : here;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = gamingOf(store, area.id);
    final playing = [
      ...d.allPlaying.where((g) => g.emulated),
      ...d.allPlaying.where((g) => !g.emulated),
    ];
    final now = DateTime.now();
    final low = [
      for (final x in d.devices)
        if (batteryOf(x, now: now) case final b?
            when !b.stale && !b.charging && b.percent < 20)
          x,
    ];
    // Build 376 (render r-cards-vibe-layout): the vibe-code layout. One
    // ring per device (the ring is its battery); tap one for what's
    // playing on it. No devices yet: one ring per game you're playing.
    final items = d.devices.isNotEmpty
        ? [
            for (final x in d.devices)
              () {
                final b = batteryOf(x, now: now);
                final onIt = playing
                    .where((g) => g.installedOn.contains(x.id))
                    .isNotEmpty;
                return RingItem(
                  id: x.id,
                  label: x.displayName,
                  sub: b == null
                      ? (onIt ? 'playing' : 'no battery')
                      : '${b.percent}%${b.charging && !b.stale ? ' ⚡' : ''}',
                  fraction: b == null ? 0 : b.percent / 100,
                  color: b == null
                      ? const Color(0xFFB9A3C9)
                      : batteryColor(b.percent, stale: b.stale),
                  dashed: b == null,
                  badge: low.contains(x)
                      ? gold
                      : onIt
                      ? pink
                      : null,
                  picture: ColoredBox(
                    color: const Color(0x33000000),
                    child: Center(child: DeviceIcon(x, size: 22)),
                  ),
                  onOpen: () => openDevice(context, area.id, x.id),
                );
              }(),
          ]
        : [
            for (final g in playing)
              RingItem(
                id: 'g-${g.id}',
                label: g.title,
                sub: g.progress > 0 ? '${g.progress}%' : 'playing',
                fraction: g.progress / 100,
                color: g.emulated ? orange : cyan,
                picture: ColoredBox(
                  color: g.emulated ? orange : indigo,
                  child: g.art.isNotEmpty
                      ? Image.network(
                          g.art,
                          fit: BoxFit.cover,
                          cacheWidth: 96,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        )
                      : Center(
                          child: Text(
                            g.title.isEmpty ? '?' : g.title.characters.first,
                            style: const TextStyle(
                              fontFamily: _pixel,
                              fontSize: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                ),
                onOpen: () => openGame(context, area.id, g.id),
              ),
          ];
    final summary = [
      '// ${d.devices.length} ${d.devices.length == 1 ? 'DEVICE' : 'DEVICES'}',
      '${playing.length} PLAYING',
      if (low.isNotEmpty) '${low.length} LOW',
    ].join(' · ');
    return KeyedSubtree(
      key: ValueKey('gaming-today-${area.id}'),
      child: ProjectRingCard(
        areaId: area.id,
        prefix: 'gaming-ring',
        look: look,
        live: playing.isNotEmpty,
        background: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [plum, Color(0xFF2C2350), indigo],
            ),
          ),
        ),
        title: area.name.toUpperCase(),
        summary: summary,
        icon: const GlowIcon(GlowGlyph.controller, size: 30),
        under: const _Chomper(),
        items: items,
        trailing: AddRing(
          key: const ValueKey('gaming-today-add-device'),
          look: look,
          label: d.devices.isEmpty ? '+ device' : '+ more',
          onTap: () => Navigator.of(context).push(ProjectScreen.route(area.id)),
        ),
        panel: (context, it) {
          final x = d.devices.where((x) => x.id == it.id).firstOrNull;
          return _DevicePanel(
            listId: area.id,
            device: x,
            games: x == null ? playing : playingOn(x, playing),
          );
        },
        footer: [
          if (projects != null) ...[
            const _Section(null, 'PROJECTS', ''),
            projects!,
          ],
          const _Section(GlowGlyph.apps, 'APPS', 'hold to reorder'),
          ShortcutDock(store: store, listId: area.id, onCard: true),
        ],
      ),
    );
  }
}

/// Build 376: the picked device: its battery in words, what's playing on
/// it, and Open.
class _DevicePanel extends StatelessWidget {
  const _DevicePanel({
    required this.listId,
    required this.device,
    required this.games,
  });
  final int listId;
  final Device? device;
  final List<Game> games;

  @override
  Widget build(BuildContext context) {
    final x = device;
    final b = x == null ? null : batteryOf(x);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: GamingTodayCard.gold.withValues(alpha: 0.7),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (x != null)
            Row(
              children: [
                DeviceIcon(x, size: 34),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        x.displayName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: GamingTodayCard._head,
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                          color: GamingTodayCard.gold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        b == null
                            ? 'NO BATTERY READING YET'
                            : '${b.percent}% · ${batteryStatus(b).toUpperCase()}',
                        key: ValueKey('gaming-today-battery-${x.id}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: GamingTodayCard._pixel,
                          fontSize: 7,
                          height: 1.6,
                          color: b == null
                              ? Colors.white.withValues(alpha: 0.7)
                              : batteryColor(b.percent, stale: b.stale),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const _Section(GlowGlyph.play, 'NOW PLAYING', ''),
          SizedBox(
            height: 120,
            child: ListView(
              key: const ValueKey('gaming-today-playing'),
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in games)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _GameCard(game: g, listId: listId),
                  ),
                _AddTile(
                  key: const ValueKey('gaming-today-add-game'),
                  label: 'Add a game',
                  width: 90,
                  onTap: () =>
                      Navigator.of(context).push(ProjectScreen.route(listId)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: GamingTodayCard.orange,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: ValueKey('gaming-today-open-${x?.id ?? 'page'}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => x == null
                  ? Navigator.of(context).push(ProjectScreen.route(listId))
                  : openDevice(context, listId, x.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    x == null
                        ? 'OPEN GAMING ›'
                        : 'OPEN ${x.displayName.toUpperCase()} ›',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: GamingTodayCard._head,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Color(0xFF2A1020),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.glyph, this.title, this.trailing);
  final GlowGlyph? glyph;
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 12, 2, 6),
    child: Row(
      children: [
        if (glyph != null) ...[
          GlowIcon(glyph!, size: 18),
          const SizedBox(width: 7),
        ],
        Text(
          title,
          style: const TextStyle(
            fontFamily: GamingTodayCard._pixel,
            fontSize: 8,
            height: 1.6,
            letterSpacing: 0.5,
          ),
        ),
        const Spacer(),
        Text(
          trailing,
          style: TextStyle(
            fontFamily: GamingTodayCard._head,
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ],
    ),
  );
}

/// Retro cards: square-ish, warm border, pixel title. Modern: round, soft
/// cyan glow.
class _GameCard extends StatelessWidget {
  const _GameCard({required this.game, required this.listId});
  final Game game;
  final int listId;

  @override
  Widget build(BuildContext context) {
    final retro = game.emulated;
    final r = retro ? 8.0 : 16.0;
    final edge = retro ? GamingTodayCard.orange : GamingTodayCard.cyan;
    final badge = game.system.isNotEmpty
        ? game.system.toUpperCase()
        : (retro ? 'ROM' : 'PC');
    return GestureDetector(
      key: ValueKey('gaming-today-game-${game.id}'),
      onTap: () => openGame(context, listId, game.id),
      child: Container(
        width: 100,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r + 2),
          border: Border.all(
            color: edge.withValues(alpha: retro ? 0.55 : 0.4),
            width: retro ? 2 : 1.5,
          ),
          boxShadow: retro
              ? null
              : [BoxShadow(color: edge.withValues(alpha: 0.2), blurRadius: 12)],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(r),
          child: Stack(
            fit: StackFit.expand,
            children: [
              GameArt(game: game, height: 150, radius: r),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(retro ? 2 : 99),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: retro ? 'PressStart2P' : 'ChakraPetch',
                      fontSize: retro ? 5.5 : 8,
                      fontWeight: FontWeight.w800,
                      color: retro
                          ? GamingTodayCard.gold
                          : GamingTodayCard.cyan,
                    ),
                  ),
                ),
              ),
              if (game.progress > 0)
                Positioned(
                  left: 7,
                  right: 7,
                  bottom: 6,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(retro ? 0 : 4),
                    child: LinearProgressIndicator(
                      value: game.progress / 100,
                      minHeight: 4,
                      color: retro
                          ? GamingTodayCard.orange
                          : GamingTodayCard.cyan,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    super.key,
    required this.label,
    required this.width,
    required this.onTap,
  });
  final String label;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      width: width,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white38, width: 1.5),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'ChakraPetch',
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    ),
  );
}

/// Build 290: the strip under the name. A little chomper (an original
/// critter) runs the track eating console silhouettes, then they pop back.
/// One 8 s loop; off with Remove animations.
class _Chomper extends StatefulWidget {
  const _Chomper();

  @override
  State<_Chomper> createState() => _ChomperState();
}

class _ChomperState extends State<_Chomper>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.42;
      _c.stop();
    } else if (!_c.isAnimating) {
      // Always on; under `flutter test` it runs once so pumpAndSettle
      // can settle.
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(_c.forward(from: 0.42));
      } else {
        unawaited(_c.repeat());
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Container(
      key: const ValueKey('gaming-today-chomper'),
      height: 40,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      decoration: BoxDecoration(
        color: const Color(0xFF241C3E),
        borderRadius: BorderRadius.circular(99),
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(painter: _ChompPainter(_c)),
    ),
  );
}

class _ChompPainter extends CustomPainter {
  _ChompPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  static const _colors = [
    GamingTodayCard.gold,
    GamingTodayCard.orange,
    GamingTodayCard.pink,
    GamingTodayCard.violet,
    GamingTodayCard.cyan,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, mid = h / 2;
    final x = -30 + (w + 50) * t.value; // the chomper's center
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.33);
    for (var d = 8.0; d < w; d += 14) {
      if (d > x) canvas.drawRect(Rect.fromLTWH(d, mid - 1.5, 3, 3), dot);
    }
    for (var i = 0; i < 5; i++) {
      final cx = 30 + (w - 60) * i / 4;
      if (cx < x + 6) continue; // eaten
      _console(canvas, i, Offset(cx, mid), _colors[i]);
    }
    // The chomper: a round critter with a jaw that opens and shuts.
    final open = (math.sin(t.value * math.pi * 52).abs()) * 0.55 + 0.05;
    final body = Paint()
      ..shader = const LinearGradient(
        colors: [GamingTodayCard.pink, GamingTodayCard.violet],
      ).createShader(Rect.fromCircle(center: Offset(x, mid), radius: 15));
    canvas.drawCircle(
      Offset(x, mid),
      17,
      Paint()
        ..color = GamingTodayCard.pink.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(x, mid), radius: 14),
      open,
      math.pi * 2 - open * 2,
      true,
      body,
    );
    canvas.drawCircle(Offset(x - 2, mid - 6), 3, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(x - 0.8, mid - 6),
      1.5,
      Paint()..color = const Color(0xFF1B1530),
    );
  }

  void _console(Canvas canvas, int i, Offset c, Color color) {
    final p = Paint()..color = color;
    final ink = Paint()..color = const Color(0xFF2A1838);
    switch (i) {
      case 0: // handheld
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 15, height: 17),
            const Radius.circular(3),
          ),
          p,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c.translate(0, -3), width: 10, height: 6),
          ink,
        );
      case 1: // controller
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 22, height: 12),
            const Radius.circular(6),
          ),
          p,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c.translate(-5, 0), width: 5, height: 1.6),
          ink,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c.translate(-5, 0), width: 1.6, height: 5),
          ink,
        );
        canvas.drawCircle(c.translate(5, -1), 1.4, ink);
      case 2: // cartridge
        canvas.drawRect(Rect.fromCenter(center: c, width: 14, height: 16), p);
        canvas.drawRect(
          Rect.fromCenter(center: c.translate(0, -2), width: 10, height: 6),
          Paint()..color = Colors.white70,
        );
      case 3: // disc
        canvas.drawCircle(c, 8, p);
        canvas.drawCircle(c, 2.4, ink);
      default: // TV console
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 22, height: 11),
            const Radius.circular(2),
          ),
          p,
        );
        canvas.drawCircle(
          c.translate(7, 1),
          1.4,
          Paint()..color = GamingTodayCard.lime,
        );
    }
  }

  @override
  bool shouldRepaint(_ChompPainter old) => false;
}
