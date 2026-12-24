import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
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

/// The sky behind Today's header, drawn like a storybook: a smiling sun,
/// sleepy clouds, teardrop rain, a moon in a nightcap. It keeps moving
/// while you can see it ([covered] below 1), rests once the page is
/// scrolled over it or the app is in the background, and picks up again.
class WeatherBackdrop extends StatefulWidget {
  const WeatherBackdrop({
    super.key,
    required this.weather,
    this.height = 440,
    this.playFor = const Duration(seconds: 22),
    this.covered,
  });

  final CurrentWeather weather;
  final double height;
  final Duration playFor;

  /// How far the page has scrolled over the sky (0 open … 1 covered).
  final ValueListenable<double>? covered;

  /// Off in tests, where a sky that keeps moving would never settle.
  static bool loop = !Platform.environment.containsKey('FLUTTER_TEST');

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

  /// Seconds from rounds already played.
  double _base = 0;

  /// Reduced motion: the sky is drawn once and holds.
  bool _still = false;

  bool get _seen => (widget.covered?.value ?? 0) < 0.97;

  @override
  void initState() {
    super.initState();
    _clock.addStatusListener((s) {
      if (s == AnimationStatus.completed &&
          WeatherBackdrop.loop &&
          _seen &&
          !_still) {
        _base += widget.playFor.inMilliseconds / 1000;
        _clock.forward(from: 0);
      }
    });
    widget.covered?.addListener(_coverChanged);
  }

  void _coverChanged() {
    if (!WeatherBackdrop.loop || !mounted || _still) return;
    if (_seen && !_clock.isAnimating) {
      _clock.forward();
    } else if (!_seen && _clock.isAnimating) {
      _clock.stop();
    }
  }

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
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _clock.value = 1;
      return;
    }
    // Ease to a stop over the last second rather than freeze.
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    widget.covered?.removeListener(_coverChanged);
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
              final round = widget.playFor.inMilliseconds / 1000;
              // Looping: steady time. Once only (tests, reduced motion):
              // ease to a stop.
              final secs = WeatherBackdrop.loop
                  ? _base + round * _clock.value
                  : round * Curves.easeOutSine.transform(_clock.value);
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
        _buddy(canvas, size, _Mood.sleepy, x: 0.3);
      case Sky.cloudy:
        _clouds(canvas, size, count: 3, alpha: 0.7);
        _buddy(canvas, size, _Mood.sleepy);
      case Sky.fog:
        _mist(canvas, size);
      case Sky.drizzle || Sky.rain:
        _clouds(canvas, size, count: 2, alpha: 0.55);
        _rain(canvas, size, skyStrength(weather.code));
        _buddy(canvas, size, _Mood.rainy);
      case Sky.snow:
        _clouds(canvas, size, count: 2, alpha: 0.45);
        _snow(canvas, size, skyStrength(weather.code));
        _snowman(canvas, size);
      case Sky.storm:
        _clouds(canvas, size, count: 3, alpha: 0.7);
        _rain(canvas, size, 0.7);
        _buddy(canvas, size, _Mood.grumpy);
        _lightning(canvas, size);
      case Sky.clear:
        if (day) _birds(canvas, size);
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
    // The sun itself: a round, smiling face that blinks now and then.
    final r = 30.0;
    final face = c + const Offset(-8, 34);
    final rays = Paint()
      ..color = const Color(0xFFF6B73C).withValues(alpha: 0.85)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final breathe = 1 + 0.08 * math.sin(t * 1.6);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + t * 0.25;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
        face + d * (r + 8),
        face + d * (r + 8 + 12 * breathe),
        rays,
      );
    }
    canvas.drawCircle(face, r, Paint()..color = const Color(0xFFFFD25E));
    canvas.drawCircle(
      face,
      r,
      Paint()
        ..color = const Color(0xFFF6B73C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    _face(canvas, face, r, _Mood.happy, const Color(0xFF7A5320));
  }

  /// Eyes, cheeks and a mouth; blinks every few seconds.
  void _face(Canvas canvas, Offset c, double r, _Mood mood, Color ink) {
    final p = Paint()
      ..color = ink
      ..strokeWidth = r * 0.09
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = ink;
    final blink = (t % 5.5) < 0.16;
    final eyeY = c.dy - r * 0.12;
    for (final sx in [-1.0, 1.0]) {
      final e = Offset(c.dx + sx * r * 0.32, eyeY);
      if (mood == _Mood.sleepy || blink) {
        // Closed: a little smile-shaped arc.
        canvas.drawArc(
          Rect.fromCenter(center: e, width: r * 0.3, height: r * 0.2),
          0,
          math.pi,
          false,
          p,
        );
      } else {
        canvas.drawCircle(e, r * 0.085, dot);
      }
      if (mood == _Mood.grumpy) {
        canvas.drawLine(
          e + Offset(-sx * r * 0.18, -r * 0.24),
          e + Offset(sx * r * 0.12, -r * 0.14),
          p,
        );
      }
      // Rosy cheeks.
      canvas.drawCircle(
        Offset(c.dx + sx * r * 0.58, c.dy + r * 0.12),
        r * 0.13,
        Paint()..color = const Color(0xFFFF9F7A).withValues(alpha: 0.55),
      );
    }
    final m = Offset(c.dx, c.dy + r * 0.26);
    final mouth = Rect.fromCenter(center: m, width: r * 0.5, height: r * 0.3);
    switch (mood) {
      case _Mood.happy || _Mood.sleepy:
        canvas.drawArc(mouth, 0.15, math.pi - 0.3, false, p);
      case _Mood.rainy || _Mood.grumpy:
        canvas.drawArc(
          mouth.shift(Offset(0, r * 0.12)),
          math.pi + 0.3,
          math.pi - 0.6,
          false,
          p,
        );
    }
  }

  /// The big cloud with a face, bobbing slowly.
  void _buddy(Canvas canvas, Size size, _Mood mood, {double x = 0.5}) {
    final w = size.width * 0.42;
    final bob = math.sin(t * 0.9) * 4;
    final drift = math.sin(t * 0.12) * 14;
    final at = Offset(size.width * x + drift, size.height * 0.05 + bob);
    final body = switch (mood) {
      _Mood.grumpy => dark ? const Color(0xFF6E7C8C) : const Color(0xFFAAB8C6),
      _Mood.rainy => dark ? const Color(0xFF7D8A99) : const Color(0xFFC9D5DF),
      _ => dark ? const Color(0xFFB8C4D0) : Colors.white,
    };
    _cloud(
      canvas,
      at + const Offset(3, 5),
      w,
      (dark ? Colors.black : const Color(0xFFD5DEE8)).withValues(alpha: 0.35),
    );
    _cloud(canvas, at, w, body);
    final h = w * 0.32;
    _face(
      canvas,
      at + Offset(w * 0.52, h * 0.72),
      h * 0.55,
      mood,
      dark ? const Color(0xFF2B3440) : const Color(0xFF6B7B88),
    );
    if (mood == _Mood.grumpy) _bolt(canvas, at + Offset(w * 0.5, h * 1.25));
  }

  /// A cartoon bolt that pops in with each soft flash.
  void _bolt(Canvas canvas, Offset top) {
    final f = t % 6;
    final on = f < 0.5 || (f > 0.7 && f < 0.95);
    if (!on) return;
    final s = 1 + 0.15 * math.sin(f * 20);
    final p = Path()
      ..moveTo(top.dx + 4 * s, top.dy)
      ..lineTo(top.dx - 10 * s, top.dy + 26 * s)
      ..lineTo(top.dx + 1 * s, top.dy + 26 * s)
      ..lineTo(top.dx - 6 * s, top.dy + 50 * s)
      ..lineTo(top.dx + 16 * s, top.dy + 18 * s)
      ..lineTo(top.dx + 5 * s, top.dy + 18 * s)
      ..lineTo(top.dx + 12 * s, top.dy)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFFFFD25E));
    canvas.drawPath(
      p,
      Paint()
        ..color = const Color(0xFFF6B73C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Two birds flapping across a clear day.
  void _birds(Canvas canvas, Size size) {
    final p = Paint()
      ..color = (dark ? Colors.white70 : const Color(0xFF5A6B78))
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 2; i++) {
      final span = size.width + 80;
      final x = ((t * (16 + i * 5) + i * 140) % span) - 40;
      final y = size.height * (0.1 + i * 0.07) + math.sin(t * 1.3 + i) * 6;
      final flap = math.sin(t * 9 + i * 2) * 4;
      final w = 7.0 - i;
      canvas.drawPath(
        Path()
          ..moveTo(x - w, y - flap)
          ..quadraticBezierTo(x - w / 2, y - w * 0.8, x, y)
          ..quadraticBezierTo(x + w / 2, y - w * 0.8, x + w, y - flap),
        p,
      );
    }
  }

  /// A tiny snowman in the corner, peeking.
  void _snowman(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.86, size.height * 0.4);
    final white = Paint()..color = Colors.white;
    final edge = Paint()
      ..color = const Color(0xFFC7D6E3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final tilt = math.sin(t * 0.8) * 0.05;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(tilt);
    for (final (o, r) in [(Offset.zero, 13.0), (const Offset(0, -19), 9.0)]) {
      canvas.drawCircle(o, r, white);
      canvas.drawCircle(o, r, edge);
    }
    final ink = Paint()..color = const Color(0xFF33424E);
    final blink = (t % 4.5) < 0.15;
    for (final sx in [-3.0, 3.0]) {
      if (blink) {
        canvas.drawLine(
          Offset(sx - 1.3, -21),
          Offset(sx + 1.3, -21),
          ink..strokeWidth = 1.2,
        );
      } else {
        canvas.drawCircle(Offset(sx, -21), 1.3, ink);
      }
    }
    canvas.drawPath(
      Path()
        ..moveTo(0, -18.5)
        ..lineTo(6, -17)
        ..lineTo(0, -15.5)
        ..close(),
      Paint()..color = const Color(0xFFF08A3C),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-10, -12, 20, 3.5),
        const Radius.circular(1.7),
      ),
      Paint()..color = const Color(0xFFD4483D),
    );
    canvas.restore();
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
    final c = Offset(size.width * 0.82, size.height * 0.12 + 40);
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
    final moon = Path()..addOval(Rect.fromCircle(center: c, radius: 30));
    final bite = Path()
      ..addOval(Rect.fromCircle(center: c + const Offset(14, -9), radius: 25));
    canvas.drawPath(
      Path.combine(PathOperation.difference, moon, bite),
      Paint()..color = const Color(0xFFFFE7A0).withValues(alpha: 0.95),
    );
    // A floppy nightcap on the crescent's top tip, with a pompom.
    final base1 = c + const Offset(-26, -12);
    final base2 = c + const Offset(-4, -30);
    final tip = c + const Offset(-36, -50);
    final cap = Path()
      ..moveTo(base1.dx, base1.dy)
      ..quadraticBezierTo(c.dx - 30, c.dy - 34, tip.dx, tip.dy)
      ..quadraticBezierTo(c.dx - 12, c.dy - 46, base2.dx, base2.dy)
      ..quadraticBezierTo(c.dx - 16, c.dy - 18, base1.dx, base1.dy)
      ..close();
    canvas.drawPath(cap, Paint()..color = const Color(0xFF6B5AA8));
    canvas.drawLine(
      base1,
      base2,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(tip, 4.5, Paint()..color = Colors.white);
    // A sleepy eye and a rosy cheek.
    final ink = Paint()
      ..color = const Color(0xFF7A5F20)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawArc(
      Rect.fromCenter(center: c + const Offset(-17, 0), width: 8, height: 5),
      0,
      math.pi,
      false,
      ink,
    );
    canvas.drawCircle(
      c + const Offset(-19, 10),
      3.5,
      Paint()..color = const Color(0xFFF3A38A).withValues(alpha: 0.55),
    );
    // z z, drifting up and fading.
    for (var i = 0; i < 2; i++) {
      final u = ((t * 0.35) + i * 0.5) % 1;
      final tp = TextPainter(
        text: TextSpan(
          text: 'z',
          style: TextStyle(
            fontSize: 11 + i * 3.0,
            fontWeight: FontWeight.w800,
            color: const Color(0xFFBCD0FF).withValues(alpha: 1 - u),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + Offset(4 + u * 14, -4 - u * 30));
    }
    // Now and then a shooting star.
    final f = t % 9;
    if (f < 1.2) {
      final u = f / 1.2;
      final from = Offset(
        size.width * (0.15 + 0.4 * u),
        size.height * (0.04 + 0.1 * u),
      );
      final tail = from - const Offset(40, 15);
      canvas.drawLine(
        tail,
        from,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.9 * (1 - u)),
            ],
          ).createShader(Rect.fromPoints(tail, from))
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        from,
        2.2,
        Paint()..color = Colors.white.withValues(alpha: 1 - u),
      );
    }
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

  /// Teardrop rain under the clouds, with little ripples where it lands.
  void _rain(Canvas canvas, Size size, double strength) {
    final n = (18 + 40 * strength).round();
    final color = (dark ? const Color(0xFFA9C7E8) : const Color(0xFF5B9BD5))
        .withValues(alpha: 0.6);
    final drop = Paint()..color = color;
    final ground = size.height * 0.5;
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final speed = size.height * (0.35 + sp * 0.25);
      final fall = ground - size.height * 0.1;
      final u = ((y * fall + t * speed) % fall) / fall;
      final yy = size.height * 0.1 + u * fall;
      final xx = x * size.width;
      final r = 2.4 + s * 1.6;
      canvas.drawPath(
        Path()
          ..moveTo(xx, yy - r * 2.6)
          ..quadraticBezierTo(xx + r * 1.2, yy - r * 0.2, xx, yy + r)
          ..quadraticBezierTo(xx - r * 1.2, yy - r * 0.2, xx, yy - r * 2.6),
        drop,
      );
      // Its splash: a ring that grows and fades right after it lands.
      if (u > 0.9) {
        final k = (u - 0.9) / 0.1;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(xx, ground),
            width: 6 + k * 22,
            height: 2 + k * 5,
          ),
          Paint()
            ..color = color.withValues(alpha: 0.6 * (1 - k))
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  void _snow(Canvas canvas, Size size, double strength) {
    final n = (40 + 80 * strength).round();
    final p = Paint()
      ..color = (dark ? Colors.white : const Color(0xFF9DBBD6)).withValues(
        alpha: 0.75,
      );
    for (var i = 0; i < n; i++) {
      final (x, y, s, sp) = _p[i];
      final yy = (y * size.height + t * (18 + sp * 26)) % (size.height + 6) - 6;
      final xx = x * size.width + math.sin(t * (0.6 + sp) + i) * 10;
      if (i % 7 == 0) {
        // Every few, a proper six-armed flake that turns as it falls.
        final arm = Paint()
          ..color = (dark ? Colors.white : const Color(0xFF9FB8CC))
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round;
        final rr = 4 + s * 3;
        for (var k = 0; k < 3; k++) {
          final a = k * math.pi / 3 + t * 0.6 + i;
          final d = Offset(math.cos(a), math.sin(a)) * rr;
          canvas.drawLine(Offset(xx, yy) - d, Offset(xx, yy) + d, arm);
        }
      } else {
        canvas.drawCircle(Offset(xx, yy), 1.6 + s * 2.4, p);
      }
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
      Paint()..color = Colors.white.withValues(alpha: 0.22 * flash),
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

enum _Mood { happy, sleepy, rainy, grumpy }
