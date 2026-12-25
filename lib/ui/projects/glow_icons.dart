import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Build 290: Gaming's "Glow line" icons. Rounded outlines with a soft
/// neon glow, drawn in the app (no emoji). Cyan on Modern, orange on Retro.
enum GlowGlyph {
  controller,
  play,
  handheld,
  apps,
  // Build 290: every Gaming heading.
  joystick,
  disk,
  signal,
  toolbox,
  library,
  gear,
  refresh,
  headset,
  note,
  medal,
  buttons,
  bookmark,
  download,
  transfer,
  heart,
  star,
  list,
  link,
  layers,
  pulse,
  // Build 310: Vibe Coding status icons.
  hammer,
  flask,
  question,
  failed,
  rocket,
  branch,
  terminal,
  code,
}

/// The icon for a Gaming card, by its id.
GlowGlyph glyphForCard(String id) => switch (id) {
  'companion' => GlowGlyph.signal,
  'storage' => GlowGlyph.disk,
  'emulators' => GlowGlyph.joystick,
  'tools' => GlowGlyph.toolbox,
  'platforms' => GlowGlyph.controller,
  'library' || 'device-games' => GlowGlyph.library,
  'specs' => GlowGlyph.gear,
  'status' || 'updates' => GlowGlyph.refresh,
  'accessories' => GlowGlyph.headset,
  'notes' => GlowGlyph.note,
  'playing' => GlowGlyph.play,
  'best-way' => GlowGlyph.medal,
  'buttons' => GlowGlyph.buttons,
  'left-off' => GlowGlyph.bookmark,
  'installed' => GlowGlyph.download,
  'transfers' => GlowGlyph.transfer,
  'wishlist' => GlowGlyph.heart,
  'want' => GlowGlyph.star,
  'backlog' => GlowGlyph.list,
  'links' => GlowGlyph.link,
  'whats-on' => GlowGlyph.layers,
  'health' => GlowGlyph.pulse,
  _ => GlowGlyph.controller,
};

/// A title without the emoji it used to start with ("💾 Storage" →
/// "Storage").
String plainTitle(String t) {
  final i = t.indexOf(' ');
  if (i <= 0 || i > 4) return t;
  final head = t.substring(0, i);
  return head.runes.any((r) => r > 0x2000) ? t.substring(i + 1) : t;
}

class GlowIcon extends StatelessWidget {
  const GlowIcon(
    this.glyph, {
    super.key,
    this.size = 22,
    this.color = const Color(0xFF4FD8FF),
    this.accent = const Color(0xFFFF4FD8),
  });
  final GlowGlyph glyph;
  final double size;
  final Color color;
  final Color accent;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      key: ValueKey('glow-${glyph.name}'),
      painter: _GlowPainter(glyph, color, accent),
    ),
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.glyph, this.color, this.accent);
  final GlowGlyph glyph;
  final Color color;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 24 x 24 grid.
    canvas.scale(size.width / 24, size.height / 24);
    final paths = _paths();
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final p in paths.$1) {
      canvas.drawPath(p, glow);
      canvas.drawPath(p, line);
    }
    final fill = Paint()..color = accent;
    for (final (c, r) in paths.$2) {
      canvas.drawCircle(c, r, fill);
    }
  }

  (List<Path>, List<(Offset, double)>) _paths() => switch (glyph) {
    GlowGlyph.controller => (
      [
        Path()
          ..moveTo(6.5, 8)
          ..lineTo(17.5, 8)
          ..cubicTo(19.4, 8, 21, 9.3, 21.4, 11.1)
          ..lineTo(22.4, 15.7)
          ..cubicTo(22.9, 17.9, 20.2, 19.4, 18.3, 17.8)
          ..lineTo(16, 15.5)
          ..lineTo(8, 15.5)
          ..lineTo(5.7, 17.8)
          ..cubicTo(3.8, 19.4, 1.1, 17.9, 1.6, 15.7)
          ..lineTo(2.6, 11.1)
          ..cubicTo(3, 9.3, 4.6, 8, 6.5, 8)
          ..close(),
        Path()
          ..moveTo(7.5, 10.5)
          ..lineTo(7.5, 13.5)
          ..moveTo(6, 12)
          ..lineTo(9, 12),
      ],
      [(const Offset(16.5, 11), 0.9), (const Offset(18.2, 13), 0.9)],
    ),
    GlowGlyph.play => (
      [
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9)),
        Path()
          ..moveTo(10, 8.5)
          ..lineTo(10, 15.5)
          ..lineTo(15.5, 12)
          ..close(),
      ],
      const [],
    ),
    GlowGlyph.handheld => (
      [
        Path()
          ..addRRect(RRect.fromLTRBR(2, 6, 22, 18, const Radius.circular(4))),
        Path()..addRRect(
          RRect.fromLTRBR(7, 8.5, 17, 15.5, const Radius.circular(1.2)),
        ),
        Path()
          ..moveTo(4, 11)
          ..lineTo(4, 13)
          ..moveTo(3, 12)
          ..lineTo(5, 12),
      ],
      [(const Offset(19.5, 11), 0.7)],
    ),
    // A phone with a little 2 x 2 grid of apps.
    GlowGlyph.apps => (
      [
        Path()
          ..addRRect(RRect.fromLTRBR(6, 2, 18, 22, const Radius.circular(3.2))),
        for (final (x, y) in const [(8.8, 6.0), (13.2, 6.0), (8.8, 10.4)])
          Path()..addRRect(
            RRect.fromLTRBR(x, y, x + 2.4, y + 2.4, const Radius.circular(0.8)),
          ),
        Path()
          ..moveTo(10.5, 19)
          ..lineTo(13.5, 19),
      ],
      [(const Offset(14.4, 11.6), 1.2)],
    ),

    GlowGlyph.joystick => (
      [
        Path()..addRRect(
          RRect.fromLTRBR(4, 15, 20, 21, const Radius.circular(2.5)),
        ),
        Path()
          ..moveTo(12, 15)
          ..lineTo(12, 9),
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 6.5), radius: 3)),
      ],
      [(const Offset(16.5, 18), 1)],
    ),
    GlowGlyph.disk => (
      [
        Path()
          ..moveTo(4, 3)
          ..lineTo(17, 3)
          ..lineTo(21, 7)
          ..lineTo(21, 21)
          ..lineTo(4, 21)
          ..close(),
        Path()..addRect(const Rect.fromLTRB(8, 3, 15, 8)),
        Path()
          ..addRRect(RRect.fromLTRBR(7, 13, 17, 21, const Radius.circular(1))),
      ],
      const [],
    ),
    GlowGlyph.signal => (
      [
        Path()
          ..moveTo(12, 13)
          ..lineTo(12, 21),
        Path()..addArc(
          Rect.fromCircle(center: const Offset(12, 11), radius: 4.5),
          3.6,
          2.2,
        ),
        Path()..addArc(
          Rect.fromCircle(center: const Offset(12, 11), radius: 8.5),
          3.6,
          2.2,
        ),
      ],
      [(const Offset(12, 11), 1.6)],
    ),
    GlowGlyph.toolbox => (
      [
        Path()
          ..addRRect(RRect.fromLTRBR(3, 8, 21, 20, const Radius.circular(2.5))),
        Path()
          ..moveTo(9, 8)
          ..lineTo(9, 5)
          ..lineTo(15, 5)
          ..lineTo(15, 8),
        Path()
          ..moveTo(3, 13)
          ..lineTo(21, 13),
      ],
      [(const Offset(12, 13), 1.3)],
    ),
    GlowGlyph.library => (
      [
        for (final x in const [4.0, 9.0])
          Path()..addRRect(
            RRect.fromLTRBR(x, 4, x + 4, 20, const Radius.circular(1)),
          ),
        Path()
          ..moveTo(14.5, 5.5)
          ..lineTo(18, 4.6)
          ..lineTo(21.5, 19)
          ..lineTo(18, 19.9)
          ..close(),
      ],
      const [],
    ),
    GlowGlyph.gear => (
      [
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3)),
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 7.5)),
        for (var k = 0; k < 8; k++)
          Path()
            ..moveTo(
              12 + 7.5 * math.cos(k * math.pi / 4),
              12 + 7.5 * math.sin(k * math.pi / 4),
            )
            ..lineTo(
              12 + 10 * math.cos(k * math.pi / 4),
              12 + 10 * math.sin(k * math.pi / 4),
            ),
      ],
      const [],
    ),
    GlowGlyph.refresh => (
      [
        Path()..addArc(
          Rect.fromCircle(center: const Offset(12, 12), radius: 8),
          -0.4,
          4.6,
        ),
        Path()
          ..moveTo(20.5, 4.5)
          ..lineTo(20, 9.4)
          ..lineTo(15.2, 8.6),
      ],
      const [],
    ),
    GlowGlyph.headset => (
      [
        Path()..addArc(
          Rect.fromCircle(center: const Offset(12, 13), radius: 8),
          math.pi,
          math.pi,
        ),
        Path()
          ..addRRect(RRect.fromLTRBR(3, 13, 7.5, 20, const Radius.circular(2))),
        Path()..addRRect(
          RRect.fromLTRBR(16.5, 13, 21, 20, const Radius.circular(2)),
        ),
      ],
      const [],
    ),
    GlowGlyph.note => (
      [
        Path()
          ..addRRect(RRect.fromLTRBR(5, 3, 19, 21, const Radius.circular(2.5))),
        for (final y in const [8.0, 12.0, 16.0])
          Path()
            ..moveTo(8.5, y)
            ..lineTo(15.5, y),
      ],
      const [],
    ),
    GlowGlyph.medal => (
      [
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 15), radius: 5.5)),
        Path()
          ..moveTo(8, 2.5)
          ..lineTo(10.5, 9.8)
          ..moveTo(16, 2.5)
          ..lineTo(13.5, 9.8),
      ],
      [(const Offset(12, 15), 1.8)],
    ),
    GlowGlyph.buttons => (
      [
        for (final c in const [
          Offset(12, 5.5),
          Offset(5.5, 12),
          Offset(18.5, 12),
          Offset(12, 18.5),
        ])
          Path()..addOval(Rect.fromCircle(center: c, radius: 2.8)),
      ],
      const [],
    ),
    GlowGlyph.bookmark => (
      [
        Path()
          ..moveTo(6, 3)
          ..lineTo(18, 3)
          ..lineTo(18, 21)
          ..lineTo(12, 16.5)
          ..lineTo(6, 21)
          ..close(),
      ],
      const [],
    ),
    GlowGlyph.download => (
      [
        Path()
          ..moveTo(12, 3)
          ..lineTo(12, 15)
          ..moveTo(7, 10.5)
          ..lineTo(12, 15.5)
          ..lineTo(17, 10.5),
        Path()
          ..moveTo(4, 17)
          ..lineTo(4, 20.5)
          ..lineTo(20, 20.5)
          ..lineTo(20, 17),
      ],
      const [],
    ),
    GlowGlyph.transfer => (
      [
        Path()
          ..moveTo(4, 8)
          ..lineTo(19, 8)
          ..moveTo(15.5, 4.5)
          ..lineTo(19, 8)
          ..lineTo(15.5, 11.5),
        Path()
          ..moveTo(20, 16)
          ..lineTo(5, 16)
          ..moveTo(8.5, 12.5)
          ..lineTo(5, 16)
          ..lineTo(8.5, 19.5),
      ],
      const [],
    ),
    GlowGlyph.heart => (
      [
        Path()
          ..moveTo(12, 20)
          ..cubicTo(4, 14.5, 2.5, 10.5, 3.5, 7.5)
          ..cubicTo(4.8, 3.8, 10, 3.5, 12, 7.5)
          ..cubicTo(14, 3.5, 19.2, 3.8, 20.5, 7.5)
          ..cubicTo(21.5, 10.5, 20, 14.5, 12, 20)
          ..close(),
      ],
      const [],
    ),
    GlowGlyph.star => (
      [
        Path()..addPolygon([
          for (var k = 0; k < 10; k++)
            Offset(
              12 +
                  (k.isEven ? 9 : 4) * math.cos(-math.pi / 2 + k * math.pi / 5),
              12.5 +
                  (k.isEven ? 9 : 4) * math.sin(-math.pi / 2 + k * math.pi / 5),
            ),
        ], true),
      ],
      const [],
    ),
    GlowGlyph.list => (
      [
        for (final y in const [6.0, 12.0, 18.0])
          Path()
            ..moveTo(9, y)
            ..lineTo(20, y),
      ],
      [
        for (final y in const [6.0, 12.0, 18.0]) (Offset(4.5, y), 1.3),
      ],
    ),
    GlowGlyph.link => (
      [
        Path()..addRRect(
          RRect.fromLTRBR(2.5, 8.5, 13, 15.5, const Radius.circular(3.5)),
        ),
        Path()..addRRect(
          RRect.fromLTRBR(11, 8.5, 21.5, 15.5, const Radius.circular(3.5)),
        ),
      ],
      const [],
    ),
    GlowGlyph.layers => (
      [
        Path()..addPolygon(const [
          Offset(12, 3),
          Offset(21, 8),
          Offset(12, 13),
          Offset(3, 8),
        ], true),
        Path()
          ..moveTo(3, 12.5)
          ..lineTo(12, 17.5)
          ..lineTo(21, 12.5)
          ..moveTo(3, 16.5)
          ..lineTo(12, 21.5)
          ..lineTo(21, 16.5),
      ],
      const [],
    ),
    GlowGlyph.pulse => (
      [
        Path()
          ..moveTo(2, 12.5)
          ..lineTo(7, 12.5)
          ..lineTo(9.5, 6)
          ..lineTo(13, 19)
          ..lineTo(15.5, 10)
          ..lineTo(17, 12.5)
          ..lineTo(22, 12.5),
      ],
      const [],
    ),
    GlowGlyph.hammer => (
      [
        Path()
          ..moveTo(13, 4)
          ..lineTo(20, 11)
          ..lineTo(17.5, 13.5)
          ..lineTo(10.5, 6.5)
          ..close(),
        Path()
          ..moveTo(14, 10)
          ..lineTo(4, 20),
      ],
      const [],
    ),
    GlowGlyph.flask => (
      [
        Path()
          ..moveTo(9, 3)
          ..lineTo(15, 3)
          ..moveTo(10, 3)
          ..lineTo(10, 9.5)
          ..lineTo(4.8, 18.4)
          ..cubicTo(4.1, 19.6, 5, 21, 6.4, 21)
          ..lineTo(17.6, 21)
          ..cubicTo(19, 21, 19.9, 19.6, 19.2, 18.4)
          ..lineTo(14, 9.5)
          ..lineTo(14, 3),
        Path()
          ..moveTo(7.5, 15)
          ..lineTo(16.5, 15),
      ],
      const [],
    ),
    GlowGlyph.question => (
      [
        Path()
          ..addRRect(RRect.fromLTRBR(3, 4, 21, 17, const Radius.circular(2.5))),
        Path()
          ..moveTo(8, 17)
          ..lineTo(8, 21)
          ..lineTo(12, 17),
        Path()
          ..moveTo(9.8, 8.6)
          ..cubicTo(10.2, 6.6, 13.8, 6.6, 14.2, 8.6)
          ..cubicTo(14.5, 10.2, 12, 10.6, 12, 12.2),
      ],
      const [(Offset(12, 14.4), 1.1)],
    ),
    GlowGlyph.failed => (
      [
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 9)),
        Path()
          ..moveTo(8.8, 8.8)
          ..lineTo(15.2, 15.2)
          ..moveTo(15.2, 8.8)
          ..lineTo(8.8, 15.2),
      ],
      const [],
    ),
    GlowGlyph.rocket => (
      [
        Path()
          ..moveTo(12, 2.5)
          ..cubicTo(16, 5.5, 17, 10, 15.5, 15.5)
          ..lineTo(8.5, 15.5)
          ..cubicTo(7, 10, 8, 5.5, 12, 2.5)
          ..close(),
        Path()
          ..moveTo(8.5, 12)
          ..lineTo(5.5, 15)
          ..lineTo(6.5, 18.5)
          ..lineTo(9.5, 15.5)
          ..moveTo(15.5, 12)
          ..lineTo(18.5, 15)
          ..lineTo(17.5, 18.5)
          ..lineTo(14.5, 15.5),
        Path()
          ..moveTo(10.5, 18.5)
          ..lineTo(12, 21.5)
          ..lineTo(13.5, 18.5),
      ],
      const [(Offset(12, 9), 1.6)],
    ),
    GlowGlyph.branch => (
      [
        Path()
          ..moveTo(7, 6)
          ..lineTo(7, 18),
        Path()
          ..moveTo(17, 8)
          ..cubicTo(17, 13, 7, 11, 7, 16),
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(7, 4.5), radius: 2)),
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(17, 6), radius: 2)),
        Path()
          ..addOval(Rect.fromCircle(center: const Offset(7, 19.5), radius: 2)),
      ],
      const [],
    ),
    GlowGlyph.terminal => (
      [
        Path()..addRRect(
          RRect.fromLTRBR(2.5, 4, 21.5, 20, const Radius.circular(3)),
        ),
        Path()
          ..moveTo(7, 9)
          ..lineTo(10.5, 12)
          ..lineTo(7, 15),
        Path()
          ..moveTo(12.5, 15.5)
          ..lineTo(17, 15.5),
      ],
      const [],
    ),
    GlowGlyph.code => (
      [
        Path()
          ..moveTo(8.5, 4)
          ..cubicTo(6, 4, 6.5, 6.5, 6.5, 8.5)
          ..cubicTo(6.5, 10.5, 5.5, 12, 3.5, 12)
          ..cubicTo(5.5, 12, 6.5, 13.5, 6.5, 15.5)
          ..cubicTo(6.5, 17.5, 6, 20, 8.5, 20),
        Path()
          ..moveTo(15.5, 4)
          ..cubicTo(18, 4, 17.5, 6.5, 17.5, 8.5)
          ..cubicTo(17.5, 10.5, 18.5, 12, 20.5, 12)
          ..cubicTo(18.5, 12, 17.5, 13.5, 17.5, 15.5)
          ..cubicTo(17.5, 17.5, 18, 20, 15.5, 20),
      ],
      const [],
    ),
  };

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.glyph != glyph || old.color != color || old.accent != accent;
}
