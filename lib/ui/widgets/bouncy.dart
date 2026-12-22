import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Light, bubbly touch: the child squishes a little while pressed and
/// springs back with a small wobble when let go. Doesn't take the touch:
/// taps, long-presses and swipes still reach the child. A finger that
/// starts scrolling lets go at once.
///
/// Runs even with the phone's "reduce motion" (battery saver turns that
/// on; the movement is tiny and the user asked for it).
class Bouncy extends StatefulWidget {
  const Bouncy({super.key, required this.child, this.scale = 0.965});

  final Widget child;

  /// How small it gets while pressed.
  final double scale;

  @override
  State<Bouncy> createState() => _BouncyState();
}

class _BouncyState extends State<Bouncy> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    reverseDuration: const Duration(milliseconds: 110),
    animationBehavior: AnimationBehavior.preserve,
  );
  Offset? _start;
  var _down = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _press(PointerDownEvent e) {
    _start = e.position;
    _down = true;
    _c.reverse(from: _c.value == 0 ? 1 : _c.value);
  }

  void _release() {
    if (!_down) return;
    _down = false;
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _press,
    onPointerMove: (e) {
      if (_start != null && (e.position - _start!).distance > 12) _release();
    },
    onPointerUp: (_) => _release(),
    onPointerCancel: (_) => _release(),
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        // While pressed (going down): _c runs 1 → 0, ease to [scale].
        // Let go (going up): 0 → 1 with a springy overshoot.
        final t = _c.value;
        final s = _down
            ? widget.scale + (1 - widget.scale) * Curves.easeOut.transform(t)
            : 1 -
                  (1 - widget.scale) *
                      math.cos(t * math.pi * 2.5) *
                      math.exp(-5 * t);
        return Transform.scale(scale: s, child: child);
      },
      child: widget.child,
    ),
  );
}

/// A one-off pop when [child] first appears: grows from a little smaller
/// with a soft overshoot and fades in. For things just added.
class PopIn extends StatefulWidget {
  const PopIn({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) => Opacity(
      opacity: Curves.easeOut.transform(_c.value.clamp(0.0, 1.0)),
      child: Transform.scale(
        scale: 0.86 + 0.14 * Curves.easeOutBack.transform(_c.value),
        child: child,
      ),
    ),
    child: widget.child,
  );
}

/// Little dots flying out of a point and fading, plus a soft ring: the
/// "done!" sparkle. [t] runs 0 → 1.
class BurstPainter extends CustomPainter {
  BurstPainter({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = size.center(Offset.zero);
    final base = size.shortestSide / 2;
    final out = Curves.easeOutCubic.transform(t);
    // Ring.
    canvas.drawCircle(
      c,
      base * (0.55 + 0.65 * out),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * (1 - t)
        ..color = color.withValues(alpha: 0.45 * (1 - t)),
    );
    // Dots, two sizes, alternating.
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + math.pi / 8;
      final r = base * (0.6 + 0.75 * out) * (i.isEven ? 1 : 0.8);
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      canvas.drawCircle(
        p,
        (i.isEven ? 2.6 : 1.9) * (1 - t * 0.7),
        Paint()..color = color.withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(BurstPainter o) => o.t != t || o.color != color;
}
