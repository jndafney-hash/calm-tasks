import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/weather.dart';

IconData skyIcon(Sky sky, {bool day = true}) => switch (sky) {
  Sky.clear => day ? Icons.wb_sunny_rounded : Icons.nightlight_round_rounded,
  Sky.partly => day ? Icons.wb_cloudy_rounded : Icons.cloud_queue_rounded,
  Sky.cloudy => Icons.cloud_rounded,
  Sky.fog => Icons.foggy,
  Sky.drizzle => Icons.grain_rounded,
  Sky.rain => Icons.water_drop_rounded,
  Sky.snow => Icons.ac_unit_rounded,
  Sky.storm => Icons.thunderstorm_rounded,
};

/// A soft color per sky (icons, glows).
Color skyColor(Sky sky, {bool day = true}) => switch (sky) {
  Sky.clear => day ? const Color(0xFFF2B33D) : const Color(0xFF9FA8DA),
  Sky.partly => day ? const Color(0xFFE8A94A) : const Color(0xFF9FA8DA),
  Sky.cloudy || Sky.fog => const Color(0xFF8FA3B5),
  Sky.drizzle || Sky.rain => const Color(0xFF5B8DB8),
  Sky.snow => const Color(0xFF7FB7D9),
  Sky.storm => const Color(0xFF7E6FC2),
};

/// The sky behind Today's header: sun glow, stars, drifting clouds, rain,
/// snow, mist or lightning, from the current weather. It moves for a
/// little while when shown (or tapped), then holds still: a moving sky
/// all day would keep the screen redrawing.
class WeatherBackdrop extends StatefulWidget {
  const WeatherBackdrop({
    super.key,
    required this.weather,
    this.height = 340,
    this.playFor = const Duration(seconds: 14),
  });

  final CurrentWeather weather;
  final double height;
  final Duration playFor;

  @override
  State<WeatherBackdrop> createState() => WeatherBackdropState();
}

class WeatherBackdropState extends State<WeatherBackdrop>
    with SingleTickerProviderStateMixin {
  // Time in seconds drives everything; the controller just ticks.
  late final _clock = AnimationController(
    vsync: this,
    duration: widget.playFor,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_clock.isAnimating && _clock.value == 0) play();
  }

  @override
  void didUpdateWidget(WeatherBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weather.code != widget.weather.code ||
        oldWidget.weather.isDay != widget.weather.isDay) {
      play();
    }
  }

  /// Plays the sky again (on tap, or when the app comes back).
  void play() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _clock.value = 1;
      return;
    }
    // Ease to a stop over the last second rather than freeze.
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _clock,
            builder: (context, _) {
              final secs =
                  widget.playFor.inMilliseconds /
                  1000 *
                  Curves.easeOutSine.transform(_clock.value);
              return CustomPaint(
                size: Size.infinite,
                painter: SkyPainter(
                  weather: widget.weather,
                  t: secs,
                  dark: dark,
                  ink: scheme.primary,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class SkyPainter extends CustomPainter {
  SkyPainter({
    required this.weather,
    required this.t,
    required this.dark,
    required this.ink,
  });

  final CurrentWeather weather;

  /// Seconds into the show.
  final double t;
  final bool dark;
  final Color ink;

  static final _rand = math.Random(7);
  // Fixed particles: (x 0-1, y 0-1, size 0-1, speed 0-1).
  static final _p = [
    for (var i = 0; i < 120; i++)
      (
        _rand.nextDouble(),
        _rand.nextDouble(),
        _rand.nextDouble(),
        _rand.nextDouble(),
      ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sky = weather.sky;
    final day = weather.isDay;
    // Everything fades out toward the bottom, so cards sit on a calm page.
    canvas.saveLayer(Offset.zero & size, Paint());
    _tint(canvas, size, sky, day);
    if (sky == Sky.clear || sky == Sky.partly) {
      day ? _sun(canvas, size) : _night(canvas, size);
    } else if (!day) {
      _night(canvas, size, starsOnly: true, dim: 0.35);
    }
    switch (sky) {
      case Sky.partly:
        _clouds(canvas, size, count: 2, alpha: 0.55);
      case Sky.cloudy:
        _clouds(canvas, size, count: 4, alpha: 0.7);
      case Sky.fog:
        _mist(canvas, size);
      case Sky.drizzle || Sky.rain:
        _clouds(canvas, size, count: 3, alpha: 0.6);
        _rain(canvas, size, skyStrength(weather.code));
      case Sky.snow:
        _clouds(canvas, size, count: 2, alpha: 0.45);
        _snow(canvas, size, skyStrength(weather.code));
      case Sky.storm:
        _clouds(canvas, size, count: 4, alpha: 0.75);
        _rain(canvas, size, 1);
        _lightning(canvas, size);
      case Sky.clear:
        break;
    }
    // Fade to nothing at the bottom.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 0.45, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.restore();
  }

  void _tint(Canvas canvas, Size size, Sky sky, bool day) {
    final c = skyColor(sky, day: day);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            c.withValues(alpha: dark ? 0.22 : 0.16),
            c.withValues(alpha: 0.0),
          ],
        ).createShader(Offset.zero & size),
    );
  }

  void _sun(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.86, size.height * 0.08);
    final pulse = 1 + 0.04 * math.sin(t * 1.2);
    canvas.drawCircle(
      c,
      size.width * 0.5 * pulse,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD27A).withValues(alpha: 0.55),
            const Color(0xFFFFD27A).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.5)),
    );
    // Slow rays.
    final ray = Paint()
      ..color = const Color(0xFFFFC857).withValues(alpha: 0.13)
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 9; i++) {
      final a = i * math.pi / 4.5 + t * 0.05;
      final from = c + Offset(math.cos(a), math.sin(a)) * 70;
      final to = c + Offset(math.cos(a), math.sin(a)) * 150;
      canvas.drawLine(from, to, ray);
    }
    canvas.drawCircle(
      c,
      44,
      Paint()..color = const Color(0xFFFFD27A).withValues(alpha: 0.6),
    );
  }

  void _night(
    Canvas canvas,
    Size size, {
    bool starsOnly = false,
    double dim = 1,
  }) {
    for (var i = 0; i < 40; i++) {
      final (x, y, s, sp) = _p[i];
      final twinkle = 0.5 + 0.5 * math.sin(t * (1 + sp * 2) + i);
      canvas.drawCircle(
        Offset(x * size.width, y * size.height * 0.6),
        0.8 + s * 1.4,
        Paint()
          ..color = (dark ? Colors.white : const Color(0xFF6A78B8)).withValues(
            alpha: (0.25 + 0.55 * twinkle) * dim,
          ),
      );
    }
    if (starsOnly) return;
    // Crescent moon.
    final c = Offset(size.width * 0.84, size.height * 0.12);
    canvas.drawCircle(
      c,
      90,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFC5CAE9).withValues(alpha: 0.4),
            const Color(0xFFC5CAE9).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: 90)),
    );
    final moon = Path()..addOval(Rect.fromCircle(center: c, radius: 22));
    final bite = Path()
      ..addOval(Rect.fromCircle(center: c + const Offset(10, -7), radius: 19));
    canvas.drawPath(
      Path.combine(PathOperation.difference, moon, bite),
      Paint()
        ..color = const Color(0xFFE8EAF6).withValues(alpha: dark ? 0.9 : 0.85),
    );
  }

  void _cloud(Canvas canvas, Offset at, double w, Color color) {
    final p = Paint()..color = color;
    final h = w * 0.32;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at.dx, at.dy + h * 0.45, w, h * 0.62),
        Radius.circular(h),
      ),
      p,
    );
    canvas.drawCircle(at + Offset(w * 0.32, h * 0.55), h * 0.45, p);
    canvas.drawCircle(at + Offset(w * 0.6, h * 0.42), h * 0.6, p);
  }

  void _clouds(
    Canvas canvas,
    Size size, {
    required int count,
    required double alpha,
  }) {
    final base = dark ? const Color(0xFF9AA8B8) : Colors.white;
    final shade = dark ? const Color(0xFF6E7C8C) : const Color(0xFFD5DEE8);
    for (var i = 0; i < count; i++) {
      final (x, y, s, sp) = _p[60 + i];
      final w = size.width * (0.42 + s * 0.3);
      // Drift sideways, wrapping around.
      final span = size.width + w;
      final dx = ((x * span + t * (6 + sp * 10)) % span) - w;
      final at = Offset(dx, size.height * (0.04 + y * 0.28));
      _cloud(
        canvas,
        at + const Offset(4, 6),
        w,
        shade.withValues(alpha: alpha * 0.6),
      );
      _cloud(canvas, at, w, base.withValues(alpha: alpha));
    }
  }

  void _rain(Canvas canvas, Size size, double strength) {
    final n = (30 + 70 * strength).round();
    final p = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = (dark ? const Color(0xFFA9C7E8) : ink).withValues(alpha: 0.35);
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final speed = size.height * (0.9 + sp * 0.6);
      final len = 10 + s * 12;
      final yy = (y * size.height + t * speed) % (size.height + len) - len;
      final xx = (x * size.width + yy * 0.18) % size.width;
      canvas.drawLine(Offset(xx, yy), Offset(xx - len * 0.18, yy - len), p);
    }
  }

  void _snow(Canvas canvas, Size size, double strength) {
    final n = (25 + 55 * strength).round();
    final p = Paint()
      ..color = (dark ? Colors.white : const Color(0xFF9DBBD6)).withValues(
        alpha: 0.75,
      );
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final yy = (y * size.height + t * (18 + sp * 26)) % (size.height + 6) - 6;
      final xx = x * size.width + math.sin(t * (0.6 + sp) + i) * 10;
      canvas.drawCircle(Offset(xx, yy), 1.6 + s * 2.4, p);
    }
  }

  void _mist(Canvas canvas, Size size) {
    for (var i = 0; i < 5; i++) {
      final (x, _, s, sp) = _p[80 + i];
      final w = size.width * (0.9 + s * 0.6);
      final dx = math.sin(t * (0.08 + sp * 0.08) + x * 6) * 40 - w * 0.15;
      final y = size.height * (0.1 + i * 0.13);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(dx, y, w, 26 + s * 18),
          const Radius.circular(30),
        ),
        Paint()
          ..color = (dark ? const Color(0xFFB0BEC5) : Colors.white).withValues(
            alpha: 0.35,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }
  }

  void _lightning(Canvas canvas, Size size) {
    // A couple of flashes during the show.
    final f = t % 6;
    final flash = f < 0.12 ? 1 - f / 0.12 : (f > 0.3 && f < 0.38 ? 0.6 : 0.0);
    if (flash <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.white.withValues(alpha: 0.35 * flash),
    );
  }

  @override
  bool shouldRepaint(SkyPainter o) =>
      o.t != t ||
      o.weather.code != weather.code ||
      o.weather.isDay != weather.isDay ||
      o.dark != dark ||
      o.ink != ink;
}
