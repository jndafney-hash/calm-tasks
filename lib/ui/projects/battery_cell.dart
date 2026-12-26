import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../widgets/bouncy.dart';
import 'gaming_widgets.dart' show deviceConnected;

/// Build 338 (render r-device-battery, option A): a device's battery from
/// Calm Companion's health report, shown as a glass cell beside it on its
/// page and as a ring + % pill on its Today tile.
typedef BatteryNow = ({int percent, bool charging, bool stale, Duration? age});

/// Null if Calm Companion never sent a battery % (a desktop, or not paired).
BatteryNow? batteryOf(Device d, {DateTime? now}) {
  final p = d.health['batteryPercent'];
  if (p is! num) return null;
  final t = now ?? DateTime.now();
  final seen = d.companion?.lastSeen;
  return (
    percent: p.round().clamp(0, 100),
    charging: d.health['charging'] == true,
    stale: !deviceConnected(d, now: t),
    age: seen == null ? null : t.difference(seen),
  );
}

/// Green, amber under 50 %, red under 20 % (gray when the number is old).
Color batteryColor(int percent, {bool stale = false}) => stale
    ? const Color(0xFF9A8BAA)
    : percent < 20
    ? const Color(0xFFFF5F7A)
    : percent < 50
    ? const Color(0xFFFFB84F)
    : const Color(0xFF8CFF5A);

/// Build 340: Retro's palette: amber, red when low, gray when old.
Color retroBatteryColor(int percent, {bool stale = false}) => stale
    ? const Color(0xFF8E7A9E)
    : percent < 20
    ? const Color(0xFFFF4F6A)
    : const Color(0xFFFFB84F);

/// "2 h ago", "5 min ago".
String batteryAge(Duration? d) {
  if (d == null) return 'a while ago';
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 48) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

String batteryStatus(BatteryNow b) => b.stale
    ? batteryAge(b.age)
    : b.charging
    ? 'charging'
    : b.percent < 20
    ? 'charge soon'
    : 'on battery';

/// One controller that loops while on screen; still with Reduce motion,
/// once in tests.
mixin _Loop<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      loop
        ..stop()
        ..value = 0.25;
    } else if (Platform.environment.containsKey('FLUTTER_TEST')) {
      if (loop.value == 0 && !loop.isAnimating) loop.forward();
    } else if (!loop.isAnimating) {
      loop.repeat();
    }
  }

  @override
  void dispose() {
    loop.dispose();
    super.dispose();
  }
}

/// The glass cell: liquid filled to the %, a sloshing top, bubbles and a
/// pulsing ⚡ while charging, a red pulse when low. [retro] = chunky pixel
/// steps and the pixel font.
class BatteryCell extends StatefulWidget {
  const BatteryCell({
    super.key,
    required this.battery,
    this.retro = false,
    this.height = 150,
    this.onTap,
    this.heroTag,
    this.label = true,
  });
  final BatteryNow battery;
  final bool retro;
  final double height;

  /// Build 340: opens the Battery page.
  final VoidCallback? onTap;

  /// Build 340: the cell grows into the Battery page's big one.
  final Object? heroTag;

  /// The % and status under it (the Battery page shows its own).
  final bool label;

  @override
  State<BatteryCell> createState() => _BatteryCellState();
}

class _BatteryCellState extends State<BatteryCell>
    with SingleTickerProviderStateMixin, _Loop {
  @override
  Widget build(BuildContext context) {
    final b = widget.battery;
    final retro = widget.retro;
    final color = retro
        ? retroBatteryColor(b.percent, stale: b.stale)
        : batteryColor(b.percent, stale: b.stale);
    final w = widget.height * (retro ? 0.5 : 0.38);
    Widget cell = RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        // Fills up from empty when the page opens.
        tween: Tween(begin: 0, end: b.percent / 100),
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (_, level, _) => AnimatedBuilder(
          animation: loop,
          builder: (_, _) => CustomPaint(
            size: Size(w, widget.height),
            painter: retro
                ? _PixelPainter(
                    level: level,
                    t: loop.value,
                    color: color,
                    charging: b.charging && !b.stale,
                    low: b.percent < 20 && !b.charging && !b.stale,
                    rows: widget.height > 160 ? 10 : 8,
                  )
                : _CellPainter(
                    level: level,
                    t: loop.value,
                    color: color,
                    charging: b.charging && !b.stale,
                    low: b.percent < 20 && !b.charging && !b.stale,
                    retro: false,
                  ),
          ),
        ),
      ),
    );
    if (widget.heroTag != null) {
      cell = Hero(tag: widget.heroTag!, child: cell);
    }
    if (!widget.label) {
      return Semantics(
        label: 'Battery ${b.percent} percent, ${batteryStatus(b)}',
        child: cell,
      );
    }
    final body = Semantics(
      label: 'Battery ${b.percent} percent, ${batteryStatus(b)}',
      button: widget.onTap != null,
      child: Column(
        key: const ValueKey('device-battery'),
        mainAxisSize: MainAxisSize.min,
        children: [
          cell,
          const SizedBox(height: 6),
          Text(
            '${b.percent}%',
            key: const ValueKey('device-battery-pct'),
            style: TextStyle(
              fontFamily: widget.retro ? 'PressStart2P' : 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: widget.retro ? 14 : 24,
              color: Colors.white,
              shadows: retro
                  ? const [
                      Shadow(color: Color(0xFFFF4FD8), offset: Offset(2, 2)),
                    ]
                  : [
                      Shadow(
                        color: color.withValues(alpha: 0.8),
                        blurRadius: 12,
                      ),
                    ],
            ),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (b.charging && !b.stale)
                AnimatedBuilder(
                  animation: loop,
                  builder: (_, child) => Transform.scale(
                    scale: 1 + 0.25 * math.sin(loop.value * math.pi * 4).abs(),
                    child: child,
                  ),
                  child: const Text('⚡', style: TextStyle(fontSize: 12)),
                ),
              Text(
                retro ? batteryStatus(b).toUpperCase() : batteryStatus(b),
                key: const ValueKey('device-battery-status'),
                style: TextStyle(
                  fontFamily: retro ? 'PressStart2P' : 'Manrope',
                  fontWeight: FontWeight.w700,
                  fontSize: retro ? 7.5 : 11,
                  color: Color.lerp(color, Colors.white, 0.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (widget.onTap == null) return body;
    return Bouncy(
      child: GestureDetector(
        key: const ValueKey('device-battery-open'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: body,
      ),
    );
  }
}

/// Build 340: the Retro battery: chunky pixel blocks behind a white pixel
/// border, scanlines, a pink drop shadow. The top lit block blinks while
/// charging (with an 8-bit bolt); the bottom one flashes when low.
class _PixelPainter extends CustomPainter {
  _PixelPainter({
    required this.level,
    required this.t,
    required this.color,
    required this.charging,
    required this.low,
    required this.rows,
  });
  final double level;
  final double t;
  final Color color;
  final bool charging;
  final bool low;
  final int rows;

  @override
  void paint(Canvas canvas, Size size) {
    final px = (size.width / 16).floorToDouble().clamp(3.0, 8.0);
    final capH = px * 2;
    final body = Rect.fromLTWH(
      0,
      capH,
      size.width - px,
      size.height - capH - px,
    );
    final white = Paint()..color = Colors.white;
    final shadow = Paint()..color = const Color(0xFFFF4FD8);
    // Shadow, border, cap.
    canvas.drawRect(body.shift(Offset(px, px)), shadow);
    canvas.drawRect(body, white);
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(body.center.dx, capH / 2 + px / 2),
        width: body.width * 0.4,
        height: capH,
      ),
      white,
    );
    final inner = body.deflate(px);
    canvas.drawRect(inner, Paint()..color = const Color(0xFF1D1027));
    // Blocks: 4 across, [rows] high.
    const cols = 4;
    final gap = (px * 0.75).floorToDouble().clamp(2.0, 6.0);
    final area = inner.deflate(gap);
    final bw = (area.width - gap * (cols - 1)) / cols;
    final bh = (area.height - gap * (rows - 1)) / rows;
    final lit = (level * rows).round().clamp(0, rows);
    final blink = (t * 6).floor().isEven;
    for (var r = 0; r < rows; r++) {
      final on = r < lit;
      var c = on ? color : const Color(0xFF2C1A3A);
      if (on && charging && r == lit - 1 && !blink) c = const Color(0xFF2C1A3A);
      if (low && r == 0 && blink) c = const Color(0xFFFF4F6A);
      if (low && r == 0 && !blink) c = const Color(0xFF2C1A3A);
      for (var k = 0; k < cols; k++) {
        final rect = Rect.fromLTWH(
          area.left + k * (bw + gap),
          area.bottom - (r + 1) * bh - r * gap,
          bw,
          bh,
        );
        canvas.drawRect(rect, Paint()..color = c);
        if (c != const Color(0xFF2C1A3A)) {
          // Pixel shading: light top-left, dark bottom-right.
          final e = (gap * 0.8).clamp(1.5, 4.0);
          canvas.drawRect(
            Rect.fromLTWH(rect.left, rect.top, rect.width, e),
            Paint()..color = Colors.white.withValues(alpha: 0.35),
          );
          canvas.drawRect(
            Rect.fromLTWH(rect.left, rect.bottom - e, rect.width, e),
            Paint()..color = Colors.black.withValues(alpha: 0.25),
          );
        }
      }
    }
    // Scanlines.
    final scan = Paint()..color = Colors.black.withValues(alpha: 0.18);
    for (var y = inner.top; y < inner.bottom; y += 4) {
      canvas.drawRect(Rect.fromLTWH(inner.left, y + 3, inner.width, 1), scan);
    }
    // 8-bit bolt while charging.
    if (charging && blink) {
      final u = inner.width / 10;
      final o = Offset(inner.center.dx - u * 2.5, inner.center.dy - u * 4);
      final bolt = Paint()..color = Colors.white;
      final pink = Paint()..color = const Color(0xFFFF4FD8);
      const cells = [
        [3, 0],
        [4, 0],
        [2, 1],
        [3, 1],
        [1, 2],
        [2, 2],
        [1, 3],
        [2, 3],
        [3, 3],
        [4, 3],
        [3, 4],
        [4, 4],
        [2, 5],
        [3, 5],
        [2, 6],
        [1, 7],
      ];
      for (final p in cells) {
        canvas.drawRect(
          Rect.fromLTWH(o.dx + (p[0] + 0.5) * u, o.dy + (p[1] + 0.5) * u, u, u),
          pink,
        );
      }
      for (final p in cells) {
        canvas.drawRect(
          Rect.fromLTWH(o.dx + p[0] * u, o.dy + p[1] * u, u, u),
          bolt,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PixelPainter o) =>
      o.level != level ||
      (o.t * 6).floor() != (t * 6).floor() ||
      o.color != color ||
      o.charging != charging ||
      o.low != low ||
      o.rows != rows;
}

class _CellPainter extends CustomPainter {
  _CellPainter({
    required this.level,
    required this.t,
    required this.color,
    required this.charging,
    required this.low,
    required this.retro,
  });
  final double level;
  final double t;
  final Color color;
  final bool charging;
  final bool low;
  final bool retro;

  @override
  void paint(Canvas canvas, Size size) {
    final capH = size.height * 0.05;
    final body = Rect.fromLTWH(0, capH, size.width, size.height - capH);
    final r = Radius.circular(retro ? 4 : size.width * 0.26);
    final glass = RRect.fromRectAndRadius(body, r);
    final pulse = low ? 0.5 + 0.5 * math.sin(t * math.pi * 4).abs() : 1.0;
    // Glow, glass and cap.
    canvas.drawRRect(
      glass,
      Paint()
        ..color = color.withValues(alpha: 0.22 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 10),
    );
    canvas.drawRRect(
      glass,
      Paint()..color = Colors.white.withValues(alpha: 0.06),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, capH / 2),
          width: size.width * 0.36,
          height: capH,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    // Liquid.
    canvas.save();
    canvas.clipRRect(glass.deflate(3));
    final inner = body.deflate(3);
    final top = inner.bottom - inner.height * level.clamp(0.0, 1.0);
    final path = Path()..moveTo(inner.left, inner.bottom);
    if (retro) {
      // Chunky pixel steps instead of a wave.
      const step = 6.0;
      for (var x = inner.left; x <= inner.right; x += step) {
        final up = ((x / step).floor() + (t * 8).floor()) % 2 == 0
            ? 0
            : step / 2;
        path
          ..lineTo(x, top + up)
          ..lineTo(x + step, top + up);
      }
    } else {
      for (var x = inner.left; x <= inner.right; x += 2) {
        final y =
            top +
            3 * math.sin((x / inner.width) * 2 * math.pi + t * 2 * math.pi);
        path.lineTo(x, y);
      }
    }
    path
      ..lineTo(inner.right, inner.bottom)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(color, Colors.white, 0.3)!.withValues(alpha: pulse),
            color.withValues(alpha: 0.85 * pulse),
          ],
        ).createShader(inner),
    );
    // Bubbles rise while charging.
    if (charging) {
      final p = Paint()..color = Colors.white.withValues(alpha: 0.7);
      for (var i = 0; i < 4; i++) {
        final f = (t + i / 4) % 1;
        final y = inner.bottom - 4 - f * (inner.bottom - top);
        final x =
            inner.left + inner.width * (0.2 + 0.2 * i) + 2 * math.sin(f * 9);
        if (y < top) continue;
        retro
            ? canvas.drawRect(
                Rect.fromCenter(center: Offset(x, y), width: 4, height: 4),
                p,
              )
            : canvas.drawCircle(Offset(x, y), 2.4 * (1 - f * 0.4), p);
      }
    }
    // A shine down the glass.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inner.left + 4, inner.top + 6, 4, inner.height * 0.55),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.18),
    );
    canvas.restore();
    canvas.drawRRect(
      glass,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = retro ? 3 : 2.5
        ..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_CellPainter o) =>
      o.level != level ||
      o.t != t ||
      o.color != color ||
      o.charging != charging ||
      o.low != low ||
      o.retro != retro;
}

/// The Today tile's ring: an arc filled to the %, behind the picture.
class BatteryRing extends StatelessWidget {
  const BatteryRing({super.key, required this.battery, this.size = 76});
  final BatteryNow battery;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: battery.percent / 100),
    duration: const Duration(milliseconds: 1000),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => CustomPaint(
      size: Size.square(size),
      painter: _RingPainter(
        v,
        batteryColor(battery.percent, stale: battery.stale),
        battery.stale,
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.color, this.stale);
  final double v;
  final Color color;
  final bool stale;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = Colors.white.withValues(alpha: 0.12);
    canvas.drawArc(rect.deflate(2), 0, 2 * math.pi, false, track);
    if (stale) return;
    canvas.drawArc(
      rect.deflate(2),
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2),
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.v != v || o.color != color || o.stale != stale;
}

/// The Today tile's pill: "⚡ 72%", red glow under 20 %, gray "88% · 2 h ago".
class BatteryPill extends StatelessWidget {
  const BatteryPill({super.key, required this.battery});
  final BatteryNow battery;

  @override
  Widget build(BuildContext context) {
    final b = battery;
    final c = batteryColor(b.percent, stale: b.stale);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF1A0F22),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: c, width: 1.5),
        boxShadow: b.percent < 20 && !b.stale && !b.charging
            ? [BoxShadow(color: c.withValues(alpha: 0.7), blurRadius: 8)]
            : null,
      ),
      child: Text(
        [
          if (b.charging && !b.stale) '⚡',
          '${b.percent}%',
          if (b.stale) '· ${batteryAge(b.age)}',
        ].join(b.charging && !b.stale ? '' : ' '),
        style: TextStyle(
          fontFamily: 'ChakraPetch',
          fontWeight: FontWeight.w700,
          fontSize: 10.5,
          color: Color.lerp(c, Colors.white, 0.5),
        ),
      ),
    );
  }
}

/// Build 383: the cell before any reading has come in, so the device page
/// always shows where the battery goes (user: "I didn't see the battery
/// icons"). A dashed glass cell with a slow ghost of liquid; [paired]
/// says whether Calm Companion is set up (then it's "tap to check").
class BatteryCellEmpty extends StatefulWidget {
  const BatteryCellEmpty({
    super.key,
    required this.paired,
    this.retro = false,
    this.height = 150,
    this.onTap,
  });
  final bool paired;
  final bool retro;
  final double height;
  final VoidCallback? onTap;

  @override
  State<BatteryCellEmpty> createState() => _BatteryCellEmptyState();
}

class _BatteryCellEmptyState extends State<BatteryCellEmpty>
    with SingleTickerProviderStateMixin, _Loop {
  @override
  Widget build(BuildContext context) {
    final retro = widget.retro;
    final w = widget.height * (retro ? 0.5 : 0.38);
    final label = widget.paired ? 'tap to check' : 'pair to see it';
    final body = Semantics(
      label: widget.paired
          ? 'Battery: no reading yet, tap to check'
          : 'Battery: pair Calm Companion to see it',
      button: widget.onTap != null,
      child: Column(
        key: const ValueKey('device-battery-empty'),
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: loop,
              builder: (_, _) => CustomPaint(
                size: Size(w, widget.height),
                painter: _EmptyCellPainter(t: loop.value, retro: retro),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '--%',
            style: TextStyle(
              fontFamily: retro ? 'PressStart2P' : 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: retro ? 14 : 24,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            retro ? label.toUpperCase() : label,
            key: const ValueKey('device-battery-empty-label'),
            style: TextStyle(
              fontFamily: retro ? 'PressStart2P' : 'ChakraPetch',
              fontWeight: FontWeight.w600,
              fontSize: retro ? 7 : 11.5,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
    if (widget.onTap == null) return body;
    return Bouncy(
      child: GestureDetector(
        key: const ValueKey('device-battery-empty-open'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: body,
      ),
    );
  }
}

class _EmptyCellPainter extends CustomPainter {
  _EmptyCellPainter({required this.t, required this.retro});
  final double t;
  final bool retro;

  @override
  void paint(Canvas canvas, Size size) {
    final capH = size.height * 0.05;
    final body = Rect.fromLTWH(0, capH, size.width, size.height - capH);
    final r = Radius.circular(retro ? 4 : size.width * 0.26);
    final glass = RRect.fromRectAndRadius(body, r);
    // Cap.
    final capW = size.width * 0.4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH((size.width - capW) / 2, 0, capW, capH + 2),
        const Radius.circular(3),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.35),
    );
    // A slow ghost of liquid that breathes up and down.
    final ghost = 0.18 + 0.1 * math.sin(t * math.pi * 2);
    final top = body.bottom - body.height * ghost;
    canvas.save();
    canvas.clipRRect(glass);
    final wave = Path()..moveTo(body.left, top);
    for (var x = 0.0; x <= body.width; x += 4) {
      wave.lineTo(
        body.left + x,
        top + 3 * math.sin(x / body.width * math.pi * 2 + t * math.pi * 2),
      );
    }
    wave
      ..lineTo(body.right, body.bottom)
      ..lineTo(body.left, body.bottom)
      ..close();
    canvas.drawPath(wave, Paint()..color = Colors.white.withValues(alpha: 0.1));
    canvas.restore();
    // Dashed glass outline.
    final dash = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = retro ? 3 : 2;
    for (final m in (Path()..addRRect(glass)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 7), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_EmptyCellPainter o) => o.t != t || o.retro != retro;
}
