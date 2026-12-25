import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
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
  });
  final BatteryNow battery;
  final bool retro;
  final double height;

  @override
  State<BatteryCell> createState() => _BatteryCellState();
}

class _BatteryCellState extends State<BatteryCell>
    with SingleTickerProviderStateMixin, _Loop {
  @override
  Widget build(BuildContext context) {
    final b = widget.battery;
    final color = batteryColor(b.percent, stale: b.stale);
    final w = widget.height * 0.38;
    return Semantics(
      label: 'Battery ${b.percent} percent, ${batteryStatus(b)}',
      child: Column(
        key: const ValueKey('device-battery'),
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(
            child: TweenAnimationBuilder<double>(
              // Fills up from empty when the page opens.
              tween: Tween(begin: 0, end: b.percent / 100),
              duration: const Duration(milliseconds: 1200),
              curve: Curves.easeOutCubic,
              builder: (_, level, _) => AnimatedBuilder(
                animation: loop,
                builder: (_, _) => CustomPaint(
                  size: Size(w, widget.height),
                  painter: _CellPainter(
                    level: level,
                    t: loop.value,
                    color: color,
                    charging: b.charging && !b.stale,
                    low: b.percent < 20 && !b.charging && !b.stale,
                    retro: widget.retro,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${b.percent}%',
            key: const ValueKey('device-battery-pct'),
            style: TextStyle(
              fontFamily: widget.retro ? 'PressStart2P' : 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: widget.retro ? 14 : 24,
              color: Colors.white,
              shadows: [
                Shadow(color: color.withValues(alpha: 0.8), blurRadius: 12),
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
                batteryStatus(b),
                key: const ValueKey('device-battery-status'),
                style: TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  color: Color.lerp(color, Colors.white, 0.45),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
