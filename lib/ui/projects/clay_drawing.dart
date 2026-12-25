import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';

/// Build 359: a ✨ drawing (see [ClayShape]) painted as soft, shaded clay.
/// It pops in with a little bounce the first time it shows.
class ClayDrawing extends StatelessWidget {
  const ClayDrawing({
    super.key,
    required this.shapes,
    this.size = 56,
    this.pop = true,
  });
  final List<ClayShape> shapes;
  final double size;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(
      size: Size.square(size),
      painter: _ClayPainter(shapes),
    );
    if (!pop || MediaQuery.maybeDisableAnimationsOf(context) == true) {
      return paint;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.7, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.elasticOut,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: paint,
    );
  }
}

class _ClayPainter extends CustomPainter {
  _ClayPainter(this.shapes);
  final List<ClayShape> shapes;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final dx = (size.width - side) / 2, dy = (size.height - side) / 2;
    for (final s in shapes) {
      final w = s.w * side, h = s.h * side;
      canvas.save();
      canvas.translate(dx + s.x * side, dy + s.y * side);
      canvas.rotate(s.rot * math.pi / 180);
      final path = _path(s.kind, w, h);
      final base = Color(s.color);
      // Soft shadow under it.
      canvas.drawPath(
        path.shift(Offset(side * 0.012, side * 0.03)),
        Paint()
          ..color = const Color(0x33000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * 0.02 + 0.5),
      );
      if (s.kind == 'disc') {
        canvas.drawPath(
          path.shift(Offset(0, h * 0.14)),
          Paint()..color = _shade(base, -0.3),
        );
      }
      final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
      canvas.drawPath(
        path,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.45),
            radius: 0.95,
            colors: [_shade(base, 0.35), base, _shade(base, -0.28)],
            stops: const [0, 0.55, 1],
          ).createShader(rect),
      );
      if (s.kind != 'sheet' && s.kind != 'cube' && w > 6) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(-w * 0.18, -h * 0.2),
            width: w * 0.22,
            height: h * 0.14,
          ),
          Paint()
            ..color = const Color(0x55FFFFFF)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.04 + 0.3),
        );
      }
      canvas.restore();
    }
  }

  static Path _path(String kind, double w, double h) {
    final r = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    switch (kind) {
      case 'teardrop':
        return Path()
          ..moveTo(0, -h / 2)
          ..cubicTo(w * 0.5, -h * 0.05, w * 0.55, h * 0.5, 0, h * 0.5)
          ..cubicTo(-w * 0.55, h * 0.5, -w * 0.5, -h * 0.05, 0, -h / 2)
          ..close();
      case 'cone':
        return Path()
          ..moveTo(0, -h / 2)
          ..lineTo(w / 2, h * 0.38)
          ..quadraticBezierTo(0, h * 0.6, -w / 2, h * 0.38)
          ..close();
      case 'snake':
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(h / 2)));
      case 'log':
        return Path()
          ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(h * 0.42)));
      case 'sheet':
      case 'cube':
        return Path()..addRRect(
          RRect.fromRectAndRadius(
            r,
            Radius.circular(math.min(w, h) * (kind == 'cube' ? 0.16 : 0.1)),
          ),
        );
      default: // ball, oval, disc
        return Path()..addOval(r);
    }
  }

  static Color _shade(Color c, double t) {
    final target = t > 0 ? Colors.white : Colors.black;
    return Color.lerp(c, target, t.abs())!;
  }

  @override
  bool shouldRepaint(_ClayPainter old) => old.shapes != shapes;
}

/// What to roll for [part]: its ✨ drawing, else its shape drawn in its
/// color ([count] of them).
List<ClayShape> partShapes(ClayData d, ClayPart part) {
  if (part.drawing.isNotEmpty) return part.drawing;
  final c = part.color.isEmpty ? null : clayColor(d, part.color);
  return looseShapes(part.shape, c?.color ?? 0xFFD9CFC0, part.count);
}
