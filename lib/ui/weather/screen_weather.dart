import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/weather.dart';

/// Weather over the whole Today page (build 215): raindrops landing on the
/// "glass" and sliding down, snowflakes drifting with a little drift
/// building at the bottom, or gusts and tumbling leaves on a windy day.
/// It never takes taps, plays while Today is open (and the app is in
/// front), and rests after [playFor]; showing Today again or tapping the
/// sky plays it again.
class ScreenWeather extends StatefulWidget {
  const ScreenWeather({
    super.key,
    required this.weather,
    required this.windy,
    this.playFor = const Duration(minutes: 2),
  });

  final CurrentWeather weather;

  /// Wind over ~15 mph (24 km/h).
  final bool windy;
  final Duration playFor;

  /// Off in tests, where moving weather would never settle.
  static bool enabled = !Platform.environment.containsKey('FLUTTER_TEST');

  /// Which effect this weather gets, if any.
  static ScreenFx? fxFor(CurrentWeather w, {required bool windy}) =>
      switch (w.sky) {
        Sky.drizzle || Sky.rain || Sky.storm => ScreenFx.rain,
        Sky.snow => ScreenFx.snow,
        _ when windy => ScreenFx.wind,
        _ => null,
      };

  @override
  State<ScreenWeather> createState() => ScreenWeatherState();
}

enum ScreenFx { rain, snow, wind }

class ScreenWeatherState extends State<ScreenWeather>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: widget.playFor,
  );

  @override
  void initState() {
    super.initState();
    play();
  }

  @override
  void didUpdateWidget(ScreenWeather oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weather.code != widget.weather.code ||
        oldWidget.windy != widget.windy) {
      play();
    }
  }

  /// Again from the start (the drift builds up again too).
  void play() {
    if (!ScreenWeather.enabled) return;
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fx = ScreenWeather.fxFor(widget.weather, windy: widget.windy);
    if (fx == null ||
        !ScreenWeather.enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strength = skyStrength(widget.weather.code);
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _clock,
          builder: (context, _) {
            // Fades out over the last few seconds instead of freezing.
            final secs = widget.playFor.inMilliseconds / 1000 * _clock.value;
            final left = (1 - _clock.value) * widget.playFor.inSeconds;
            final fade = (left / 4).clamp(0.0, 1.0);
            if (fade == 0) return const SizedBox.shrink();
            return CustomPaint(
              size: Size.infinite,
              painter: ScreenWeatherPainter(
                fx: fx,
                t: secs,
                strength: strength,
                dark: dark,
                fade: fade,
              ),
            );
          },
        ),
      ),
    );
  }
}

class ScreenWeatherPainter extends CustomPainter {
  ScreenWeatherPainter({
    required this.fx,
    required this.t,
    required this.strength,
    required this.dark,
    this.fade = 1,
  });

  final ScreenFx fx;
  final double t;
  final double strength;
  final bool dark;
  final double fade;

  static final _rand = math.Random(11);
  static final _p = [
    for (var i = 0; i < 60; i++)
      (
        _rand.nextDouble(),
        _rand.nextDouble(),
        _rand.nextDouble(),
        _rand.nextDouble(),
      ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    switch (fx) {
      case ScreenFx.rain:
        _glass(canvas, size);
      case ScreenFx.snow:
        _snow(canvas, size);
      case ScreenFx.wind:
        _wind(canvas, size);
    }
  }

  /// Drops land on the screen, sit a while, then slide down with a trail.
  void _glass(Canvas canvas, Size size) {
    final n = (5 + 9 * strength).round();
    final edge = (dark ? const Color(0xFF9FBFDC) : const Color(0xFF7FA8CC))
        .withValues(alpha: 0.5 * fade);
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final period = 6 + sp * 6;
      final local = (t + x * period * 3) % period;
      final round = ((t + x * period * 3) / period).floor();
      // Each round lands somewhere new.
      final rx = (x + round * 0.37) % 1;
      final ry = (y + round * 0.53) % 0.8;
      final at = Offset(rx * size.width, ry * size.height);
      final r = 5 + s * 7;
      final appear = (local / 0.35).clamp(0.0, 1.0);
      final slideFrom = period * 0.55;
      var drop = at;
      if (local > slideFrom) {
        final u = (local - slideFrom) / (period - slideFrom);
        drop = at + Offset(math.sin(u * 6 + i) * 3, u * u * size.height * 0.6);
        // The wet trail it leaves.
        canvas.drawLine(
          at,
          drop - Offset(0, r),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                edge.withValues(alpha: 0),
                edge.withValues(alpha: 0.45 * fade),
              ],
            ).createShader(Rect.fromPoints(at, drop + const Offset(1, 0)))
            ..strokeWidth = r * 0.45
            ..strokeCap = StrokeCap.round,
        );
      }
      final rr = r * Curves.easeOutBack.transform(appear);
      if (rr <= 0) continue;
      final rect = Rect.fromCenter(
        center: drop,
        width: rr * 1.7,
        height: rr * 2,
      );
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [
              Colors.white.withValues(alpha: 0.9 * fade),
              const Color(0xFFCFE2F3).withValues(alpha: 0.45 * fade),
              const Color(0xFF7FA8CC).withValues(alpha: 0.5 * fade),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(rect),
      );
      canvas.drawOval(
        rect,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  /// Flakes over the page and a drift that builds at the bottom.
  void _snow(Canvas canvas, Size size) {
    final n = (14 + 22 * strength).round();
    final flake = Paint()..color = Colors.white.withValues(alpha: 0.95 * fade);
    final edge = Paint()
      ..color = const Color(0xFFC7D6E3).withValues(alpha: fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final speed = 22 + sp * 30;
      final yy = (y * size.height + t * speed) % (size.height + 10) - 10;
      final xx = x * size.width + math.sin(t * (0.5 + sp) + i) * 16;
      final r = 2.2 + s * 2.6;
      canvas.drawCircle(Offset(xx, yy), r, flake);
      canvas.drawCircle(Offset(xx, yy), r, edge);
    }
    // The drift: grows over the first minute, wavy on top.
    final h = 6 + 16 * (t / 60).clamp(0.0, 1.0) * (0.5 + strength / 2);
    final base = size.height;
    final path = Path()..moveTo(0, base);
    for (var x = 0.0; x <= size.width; x += 12) {
      final wave = math.sin(x / 55 + 1) * 4 + math.sin(x / 23) * 2;
      path.lineTo(x, base - h - wave);
    }
    path
      ..lineTo(size.width, base)
      ..close();
    canvas.drawPath(path, flake);
    canvas.drawPath(path, edge);
  }

  /// Curly gusts sweeping across, and leaves tumbling with them.
  void _wind(Canvas canvas, Size size) {
    final gust = Paint()
      ..color = (dark ? const Color(0xFFB7D3C0) : const Color(0xFF7AA08A))
          .withValues(alpha: 0.5 * fade)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 3; i++) {
      final (x, y, s, _) = _p[i];
      final period = 5 + s * 3;
      final u = ((t + x * period) % period) / period;
      // Draws in, travels, then fades.
      final a = math.sin(u * math.pi);
      final w = size.width * (0.35 + s * 0.2);
      final x0 = -w + u * (size.width + w * 1.6);
      final y0 = size.height * (0.12 + y * 0.7);
      final path = Path()..moveTo(x0, y0);
      path.cubicTo(x0 + w * 0.3, y0 - 12, x0 + w * 0.6, y0 + 10, x0 + w, y0);
      if (i == 0) {
        // A little curl at the end.
        path.relativeQuadraticBezierTo(18, -4, 14, -18);
        path.relativeQuadraticBezierTo(-4, -10, -14, -4);
      }
      canvas.drawPath(
        path,
        gust..color = gust.color.withValues(alpha: 0.5 * a * fade),
      );
    }
    const leaves = [
      Color(0xFF7DBB6A),
      Color(0xFFE0A95B),
      Color(0xFFD9844F),
      Color(0xFF9CCB7A),
    ];
    for (var i = 0; i < 5; i++) {
      final (x, y, s, sp) = _p[10 + i];
      final period = 4 + sp * 4;
      final u = ((t + x * period * 2) % period) / period;
      final px = -20 + u * (size.width + 40);
      final py =
          size.height * (0.15 + y * 0.75) + math.sin(u * math.pi * 3 + i) * 30;
      final spin = u * math.pi * 4 * (i.isEven ? 1 : -1);
      final l = 8 + s * 6;
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(spin);
      canvas.drawPath(
        Path()
          ..moveTo(-l, 0)
          ..quadraticBezierTo(0, -l * 0.8, l, 0)
          ..quadraticBezierTo(0, l * 0.8, -l, 0),
        Paint()..color = leaves[i % leaves.length].withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ScreenWeatherPainter o) =>
      o.t != t || o.fx != fx || o.dark != dark || o.fade != fade;
}
