import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/models.dart';
import '../projects/gaming_ui.dart' show openGame, openDevice;
import '../projects/gaming_widgets.dart' show GameArt, DeviceIcon, gamingOf;
import '../projects/glow_icons.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';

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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = gamingOf(store, area.id);
    final playing = [
      ...d.allPlaying.where((g) => g.emulated),
      ...d.allPlaying.where((g) => !g.emulated),
    ];
    final retro = playing.where((g) => g.emulated).length;
    final modern = playing.length - retro;
    return Material(
      key: ValueKey('gaming-today-${area.id}'),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      color: indigo,
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [plum, Color(0xFF2C2350), indigo],
                ),
              ),
            ),
          ),
          DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const GlowIcon(GlowGlyph.controller, size: 28),
                        const SizedBox(width: 8),
                        Flexible(
                          child: InkWell(
                            key: ValueKey('hobby-card-${area.id}'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                Navigator.of(context)
                                    .push(ProjectScreen.route(area.id)),
                            child: Text(
                              area.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontWeight: FontWeight.w800,
                                fontSize: 21,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _Tag('RETRO $retro', retro: true),
                        const SizedBox(width: 6),
                        _Tag('MODERN $modern', retro: false),
                      ],
                    ),
                  ),
                  const _Chomper(),
                  _Section(
                    GlowGlyph.play,
                    'NOW PLAYING',
                    '${playing.length} ›',
                  ),
                  SizedBox(
                    height: 150,
                    child: ListView(
                      key: const ValueKey('gaming-today-playing'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final g in playing)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: _GameCard(game: g, listId: area.id),
                          ),
                        _AddTile(
                          key: const ValueKey('gaming-today-add-game'),
                          label: 'Add a game',
                          width: 100,
                          onTap: () =>
                              Navigator.of(context)
                                  .push(ProjectScreen.route(area.id)),
                        ),
                      ],
                    ),
                  ),
                  _Section(
                    GlowGlyph.handheld,
                    'DEVICES',
                    '${d.devices.length} ›',
                  ),
                  SizedBox(
                    height: 118,
                    child: ListView(
                      key: const ValueKey('gaming-today-devices'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final x in d.devices)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: _DeviceTile(device: x, listId: area.id),
                          ),
                        _AddTile(
                          key: const ValueKey('gaming-today-add-device'),
                          label: '+ Device',
                          width: 120,
                          onTap: () =>
                              Navigator.of(context)
                                  .push(ProjectScreen.route(area.id)),
                        ),
                      ],
                    ),
                  ),
                  if (projects != null) ...[
                    const _Section(null, 'PROJECTS', ''),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: projects,
                    ),
                  ],
                  const _Section(GlowGlyph.apps, 'APPS', 'hold to reorder'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: ShortcutDock(
                      store: store,
                      listId: area.id,
                      onCard: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {required this.retro, this.small = false});
  final String text;
  final bool retro;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: small ? 5 : 8,
      vertical: small ? 2 : (retro ? 5 : 3),
    ),
    decoration: BoxDecoration(
      color: (retro ? GamingTodayCard.orange : GamingTodayCard.cyan).withValues(
        alpha: 0.2,
      ),
      borderRadius: BorderRadius.circular(retro ? 3 : 99),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: retro ? 'PressStart2P' : null,
        fontSize: small ? (retro ? 5 : 7.5) : (retro ? 7 : 10.5),
        fontWeight: FontWeight.w800,
        color: retro ? GamingTodayCard.gold : GamingTodayCard.cyan,
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.glyph, this.title, this.trailing);
  final GlowGlyph? glyph;
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
    child: Row(
      children: [
        if (glyph != null) ...[
          GlowIcon(glyph!, size: 18),
          const SizedBox(width: 7),
        ],
        Text(
          title,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const Spacer(),
        Text(
          trailing,
          style: TextStyle(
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
                      fontFamily: retro ? 'PressStart2P' : null,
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

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.listId});
  final Device device;
  final int listId;

  @override
  Widget build(BuildContext context) {
    final d = device;
    final seen = d.companion?.lastSeen;
    final online =
        seen != null && DateTime.now().difference(seen).inMinutes < 60;
    final dot = d.state != DeviceState.ok
        ? GamingTodayCard.gold
        : online
        ? GamingTodayCard.lime
        : null;
    final free = d.drives.isNotEmpty
        ? d.drives.fold<int>(0, (n, x) => n + x.freeMb) ~/ 1024
        : d.freeGb;
    final total = d.drives.isNotEmpty
        ? d.drives.fold<int>(0, (n, x) => n + x.totalMb) ~/ 1024
        : d.storageGb;
    final sub = [
      if (d.state != DeviceState.ok)
        d.stateNote.isEmpty ? 'Update ready' : d.stateNote
      else if (free >= 0)
        '$free GB free',
      if (d.romCount > 0) '${d.romCount} ROMs',
    ].join(' · ');
    final hasPhoto = d.photo.isNotEmpty && File(d.photo).existsSync();
    // Build 290: Retro devices get the pixel font and a warm edge,
    // Modern ones a round font and a cool glow.
    final retro = d.retro;
    final edge = retro ? GamingTodayCard.orange : GamingTodayCard.cyan;
    final r = retro ? 8.0 : 18.0;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(
          color: edge.withValues(alpha: retro ? 0.45 : 0.35),
          width: retro ? 2 : 1.5,
        ),
        boxShadow: retro
            ? null
            : [BoxShadow(color: edge.withValues(alpha: 0.14), blurRadius: 10)],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('gaming-today-device-${d.id}'),
          borderRadius: BorderRadius.circular(r),
          onTap: () => openDevice(context, listId, d.id),
          child: SizedBox(
            width: 128,
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 40,
                        child: Center(
                          child: hasPhoto
                              ? Image.file(
                                  File(d.photo),
                                  height: 40,
                                  cacheHeight: 120,
                                  fit: BoxFit.contain,
                                )
                              : DeviceIcon(d, size: 34),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        d.name,
                        key: ValueKey(
                          'gaming-today-device-${retro ? 'retro' : 'modern'}',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: retro
                            ? const TextStyle(
                                fontFamily: 'PressStart2P',
                                fontSize: 8.5,
                                height: 1.6,
                                color: Color(0xFFFFE3D2),
                              )
                            : const TextStyle(
                                fontFamily: 'Manrope',
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.white.withValues(alpha: 0.75),
                        ),
                      ),
                      const Spacer(),
                      if (total > 0 && free >= 0)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: SizedBox(
                            height: 4,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                const ColoredBox(color: Colors.white24),
                                FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: (1 - free / total).clamp(0, 1),
                                  child: const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          GamingTodayCard.orange,
                                          GamingTodayCard.cyan,
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    child: _Tag(
                      retro ? 'RETRO' : 'MODERN',
                      retro: retro,
                      small: true,
                    ),
                  ),
                  if (dot != null)
                    Positioned(
                      right: 0,
                      top: 0,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: dot,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: dot.withValues(alpha: 0.7),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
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
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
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
