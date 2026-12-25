import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The Clay card's buddies (build 328): a clay frog, a pink blob and a
/// snail, in random turns, one per 6 s loop. Drawn like stop-motion clay:
/// moves in 1/8 s steps and the shape "boils" (shifts a hair each step).
/// One controller, nothing loaded; stops when Today is covered.
enum ClayBuddy { frog, blob, snail }

class ClayBuddyStage extends StatefulWidget {
  const ClayBuddyStage({super.key, this.height = 64, this.seed});
  final double height;

  /// Fixed order (tests); random otherwise.
  final int? seed;

  @override
  State<ClayBuddyStage> createState() => _ClayBuddyStageState();
}

class _ClayBuddyStageState extends State<ClayBuddyStage>
    with SingleTickerProviderStateMixin {
  late final _rnd = math.Random(widget.seed);
  late ClayBuddy _who = ClayBuddy.values[_rnd.nextInt(3)];
  double _last = 0;
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..addListener(_turn);

  /// A new loop: someone else's turn (never the same twice in a row).
  void _turn() {
    if (_c.value < _last) {
      final next = [
        for (final b in ClayBuddy.values)
          if (b != _who) b,
      ];
      _who = next[_rnd.nextInt(next.length)];
    }
    _last = _c.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.4;
      _c.stop();
    } else if (!_c.isAnimating) {
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(_c.forward(from: 0.4));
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
    child: SizedBox(
      key: const ValueKey('clay-buddy'),
      height: widget.height,
      width: double.infinity,
      child: CustomPaint(painter: _BuddyPainter(_c, () => _who)),
    ),
  );
}

class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.a, this.who) : super(repaint: a);
  final Animation<double> a;
  final ClayBuddy Function() who;

  /// Seconds into the loop, in stop-motion steps (8 a second).
  double get t => (a.value * 6 * 8).floorToDouble() / 8;
  int get step => (a.value * 6 * 8).floor();

  @override
  void paint(Canvas canvas, Size size) {
    switch (who()) {
      case ClayBuddy.frog:
        _frog(canvas, size);
      case ClayBuddy.blob:
        _blob(canvas, size);
      case ClayBuddy.snail:
        _snail(canvas, size);
    }
  }

  /// A lump of clay: shadow, shaded body, a faint fingerprint. [boil]
  /// nudges its outline each step.
  void _lump(Canvas c, Rect r, Color color, {double squash = 1}) {
    final b = step % 3;
    final w = r.width * (1 + (b - 1) * 0.025) * (2 - squash);
    final h = r.height * (1 - (b - 1) * 0.02) * squash;
    final box = Rect.fromLTWH(r.center.dx - w / 2, r.bottom - h, w, h);
    c.drawOval(
      box.shift(Offset(0, h * 0.1)).deflate(1),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.drawOval(
      box,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 1,
          colors: [
            Color.lerp(color, Colors.white, 0.3)!,
            color,
            Color.lerp(color, Colors.black, 0.22)!,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(box),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.black.withValues(alpha: 0.07);
    final pc = box.center + Offset(box.width * 0.18, box.height * 0.18);
    for (var i = 1; i <= 4; i++) {
      c.drawOval(
        Rect.fromCenter(center: pc, width: 7.0 * i, height: 5.0 * i),
        ring,
      );
    }
  }

  void _eye(
    Canvas c,
    Offset o,
    double r, {
    bool shut = false,
    double look = 0,
  }) {
    if (shut) {
      c.drawLine(
        o - Offset(r, 0),
        o + Offset(r, 0),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF1B1B1B),
      );
      return;
    }
    c.drawCircle(o, r, Paint()..color = Colors.white);
    c.drawCircle(
      o + Offset(look * r * 0.3, r * 0.1),
      r * 0.5,
      Paint()..color = const Color(0xFF1B1B1B),
    );
    c.drawCircle(
      o + Offset(look * r * 0.3 - r * 0.15, -r * 0.1),
      r * 0.15,
      Paint()..color = Colors.white,
    );
  }

  void _smile(Canvas c, Offset o, double w) => c.drawArc(
    Rect.fromCenter(center: o, width: w, height: w * 0.7),
    0.2,
    math.pi - 0.4,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2A1A12),
  );

  void _cheeks(Canvas c, Offset l, Offset r) {
    final p = Paint()..color = const Color(0x55FF7AA2);
    c.drawOval(Rect.fromCenter(center: l, width: 8, height: 5), p);
    c.drawOval(Rect.fromCenter(center: r, width: 8, height: 5), p);
  }

  bool get _blink => (t > 1.8 && t < 2.0) || (t > 4.8 && t < 5.0);

  /// Hops in, watches your piece bake, hops off.
  void _frog(Canvas c, Size s) {
    final double x;
    var hop = 0.0;
    if (t < 1.5) {
      x = -40 + (s.width * 0.32 + 40) * (t / 1.5);
      hop = (math.sin(t / 0.5 * math.pi)).abs();
    } else if (t < 4.2) {
      x = s.width * 0.32;
    } else {
      x = s.width * 0.32 + (s.width * 0.75) * ((t - 4.2) / 1.8);
      hop = (math.sin((t - 4.2) / 0.45 * math.pi)).abs();
    }
    final y = s.height - 4 - hop * 18;
    final squash = hop < 0.15 && (t < 1.5 || t > 4.2) ? 0.85 : 1.0;
    final body = Rect.fromLTWH(x, y - 34, 50, 34);
    _lump(c, body, const Color(0xFF5FBF6A), squash: squash);
    final top = body.bottom - 34 * squash;
    _lump(
      c,
      Rect.fromCircle(center: Offset(x + 12, top + 2), radius: 8),
      const Color(0xFF5FBF6A),
    );
    _lump(
      c,
      Rect.fromCircle(center: Offset(x + 38, top + 2), radius: 8),
      const Color(0xFF5FBF6A),
    );
    final look = t > 2.4 && t < 3.6 ? 1.0 : 0.0;
    _eye(c, Offset(x + 12, top - 1), 5.5, shut: _blink, look: look);
    _eye(c, Offset(x + 38, top - 1), 5.5, shut: _blink, look: look);
    _cheeks(c, Offset(x + 9, top + 16), Offset(x + 41, top + 16));
    _smile(c, Offset(x + 25, top + 13), 12);
  }

  /// Rolls a clay ball in, waves, gets stamped flat, pops back.
  void _blob(Canvas c, Size s) {
    final stop = s.width * 0.4;
    final bx = t < 0.6
        ? -20.0
        : t < 2.0
        ? -20 + (stop + 52 + 20) * ((t - 0.6) / 1.4)
        : stop + 52;
    final bodyX = t < 0.4
        ? -60.0
        : t < 1.8
        ? -60 + (stop + 60) * ((t - 0.4) / 1.4)
        : stop;
    // The ball it rolls (with a stripe so the roll shows).
    final ball = Rect.fromCircle(
      center: Offset(bx + 11, s.height - 15),
      radius: 11,
    );
    _lump(c, ball, const Color(0xFFFFD36B));
    final ang = bx / 11;
    c.drawLine(
      ball.center + Offset(math.cos(ang) * 8, math.sin(ang) * 8),
      ball.center - Offset(math.cos(ang) * 8, math.sin(ang) * 8),
      Paint()
        ..strokeWidth = 2
        ..color = const Color(0x55FFFFFF),
    );
    // The cutter drops at 3.0 s, stamps at 3.3 s, lifts at 3.9 s.
    final cutterX = stop + 28;
    double squash = 1;
    if (t >= 3.3 && t < 3.6) squash = 0.6;
    if (t >= 3.6 && t < 3.8) squash = 1.12;
    final body = Rect.fromLTWH(bodyX, s.height - 4 - 44, 46, 44);
    _lump(c, body, const Color(0xFFFF8FB1), squash: squash);
    final top = body.bottom - 44 * squash;
    final shut = _blink || squash < 1;
    _eye(c, Offset(bodyX + 15, top + 15 * squash), 5, shut: shut);
    _eye(c, Offset(bodyX + 31, top + 15 * squash), 5, shut: shut);
    _cheeks(
      c,
      Offset(bodyX + 9, top + 27 * squash),
      Offset(bodyX + 37, top + 27 * squash),
    );
    _smile(c, Offset(bodyX + 23, top + 26 * squash), 11);
    // Waving arm (before the stamp).
    if (t > 1.8 && t < 3.0) {
      final w = math.sin(step * 1.6) * 0.6;
      final p = Offset(bodyX + 44, top + 20);
      c.drawLine(
        p,
        p + Offset(math.cos(-0.8 + w) * 12, math.sin(-0.8 + w) * 12),
        Paint()
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFF8FB1),
      );
    }
    final star = _starPath(Offset(cutterX, 0), 15);
    if (t >= 3.3) {
      // The stamped ★ stays a while.
      if (t < 5.6) {
        c.drawPath(
          star.shift(Offset(0, top - 6)),
          Paint()..color = const Color(0xCC9DB8FF),
        );
      }
    }
    if (t >= 2.9 && t < 4.2) {
      final drop = t < 3.3
          ? -30 + (top - 6 + 30) * ((t - 2.9) / 0.4)
          : t < 3.8
          ? top - 6
          : top - 6 - (top + 24) * ((t - 3.8) / 0.4);
      c.drawPath(
        star.shift(Offset(0, drop)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF1F6B57),
      );
    }
  }

  /// Crawls across with a swirled shell, leaving a shiny trail.
  void _snail(Canvas c, Size s) {
    final x = -80 + (s.width + 100) * (t / 6);
    final stretch = 1 + 0.08 * math.sin(step * math.pi / 4);
    final base = s.height - 4;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-80, base - 3, x + 80 + 10, 3),
        const Radius.circular(2),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0x88FFFFFF)],
        ).createShader(Rect.fromLTWH(x - 120, base - 3, 130, 3)),
    );
    final foot = Rect.fromLTWH(x, base - 16, 66 * stretch, 16);
    _lump(c, foot, const Color(0xFFF2C48D));
    final head = Offset(x + 60 * stretch, base - 14);
    final stalk = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFE9B97C);
    final sway = math.sin(step * 0.5) * 3;
    c.drawLine(head, head + Offset(-3 + sway, -16), stalk);
    c.drawLine(head, head + Offset(5 + sway, -15), stalk);
    _eye(c, head + Offset(-3 + sway, -18), 3.6, shut: _blink);
    _eye(c, head + Offset(5 + sway, -17), 3.6, shut: _blink);
    // Shell: swirled stripes in clay colors.
    final shellC = Offset(x + 22, base - 26 - math.sin(step * 0.8));
    const colors = [
      Color(0xFFC77DFF),
      Color(0xFFFF8FB1),
      Color(0xFFFFD36B),
      Color(0xFF7FD6C2),
    ];
    final shell = Rect.fromCircle(center: shellC, radius: 19);
    _lump(c, shell, colors[0]);
    final swirl = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      swirl.color = colors[i + 1].withValues(alpha: 0.9);
      c.drawArc(
        Rect.fromCircle(center: shellC, radius: 14.0 - i * 4.5),
        i * 1.8,
        math.pi * 1.4,
        false,
        swirl,
      );
    }
  }

  Path _starPath(Offset c, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    return p..close();
  }

  @override
  bool shouldRepaint(_BuddyPainter o) => false;
}
