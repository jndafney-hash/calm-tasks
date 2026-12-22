import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/ink.dart';

/// Drawings sit on paper that is always light, in dark mode too, so the
/// ink keeps its colours (black ink stays readable).
const paperColor = Color(0xFFFDFCF8);

/// Ticks each time a drawing is saved, so previews redraw.
final inkEdits = ValueNotifier<int>(0);
const _ruleColor = Color(0x1F3A5A80);

/// Paints an [InkPage] scaled to the canvas width. [top] and [height] (in
/// page units) choose the part shown; [live] is the stroke being drawn.
class InkPainter extends CustomPainter {
  InkPainter({
    required this.page,
    this.live,
    this.background,
    this.top = 0,
    this.paper = true,
    this.eraser,
  });

  final InkPage page;
  final Stroke? live;

  /// A PDF page under the ink.
  final ui.Image? background;
  final double top;
  final bool paper;

  /// Where the eraser is (page units), to show its circle.
  final Offset? eraser;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / InkPage.pageWidth;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (paper) canvas.drawRect(Offset.zero & size, Paint()..color = paperColor);
    canvas.scale(scale);
    canvas.translate(0, -top);
    final visible = size.height / scale;
    if (background != null) {
      final b = background!;
      final h = InkPage.pageWidth * b.height / b.width;
      canvas.drawImageRect(
        b,
        Rect.fromLTWH(0, 0, b.width.toDouble(), b.height.toDouble()),
        Rect.fromLTWH(0, 0, InkPage.pageWidth, h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else if (paper) {
      _rules(canvas, top, top + visible, 1 / scale);
    }
    for (final s in page.strokes) {
      final b = s.bounds;
      if (b.bottom < top || b.top > top + visible) continue;
      paintStroke(canvas, s);
    }
    if (live != null) paintStroke(canvas, live!);
    if (eraser != null) {
      canvas.drawCircle(
        eraser!,
        eraserRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x88000000),
      );
    }
    canvas.restore();
  }

  void _rules(Canvas canvas, double from, double to, double hair) {
    final p = Paint()
      ..color = _ruleColor
      ..strokeWidth = math.max(1.5, hair * 1.2);
    const gap = 56.0;
    switch (page.paper) {
      case Paper.plain:
        return;
      case Paper.lined:
        for (var y = (from / gap).ceil() * gap; y <= to; y += gap) {
          canvas.drawLine(Offset(0, y), Offset(InkPage.pageWidth, y), p);
        }
      case Paper.grid:
        for (var y = (from / gap).ceil() * gap; y <= to; y += gap) {
          canvas.drawLine(Offset(0, y), Offset(InkPage.pageWidth, y), p);
        }
        for (var x = gap; x < InkPage.pageWidth; x += gap) {
          canvas.drawLine(Offset(x, from), Offset(x, to), p);
        }
      case Paper.dots:
        final d = Paint()..color = _ruleColor.withValues(alpha: 0.3);
        for (var y = (from / gap).ceil() * gap; y <= to; y += gap) {
          for (var x = gap; x < InkPage.pageWidth; x += gap) {
            canvas.drawCircle(Offset(x, y), 3, d);
          }
        }
    }
  }

  @override
  bool shouldRepaint(InkPainter o) =>
      !identical(o.page, page) ||
      !identical(o.live, live) ||
      o.background != background ||
      o.top != top ||
      o.eraser != eraser;
}

/// Eraser size, in page units.
const eraserRadius = 22.0;

/// One stroke: pen and pencil get thicker with pressure, the highlighter
/// is a flat see-through band.
void paintStroke(Canvas canvas, Stroke s) {
  final color = Color(s.color);
  final pts = s.points;
  if (pts.isEmpty) return;
  if (s.tool == InkTool.highlighter) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_smooth(pts), paint);
    return;
  }
  final pencil = s.tool == InkTool.pencil;
  final paint = Paint()
    ..color = pencil ? color.withValues(alpha: 0.8) : color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  if (pts.length == 1) {
    canvas.drawCircle(
      Offset(pts[0].x, pts[0].y),
      _w(s, pts[0].p) / 2,
      Paint()..color = paint.color,
    );
    return;
  }
  // Segments from midpoint to midpoint as curves: smooth, and each can
  // have its own width for pressure.
  var prevMid = Offset(pts[0].x, pts[0].y);
  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    final mid = Offset((a.x + b.x) / 2, (a.y + b.y) / 2);
    final last = i == pts.length - 1;
    final end = last ? Offset(b.x, b.y) : mid;
    paint.strokeWidth = _w(s, (a.p + b.p) / 2);
    canvas.drawPath(
      Path()
        ..moveTo(prevMid.dx, prevMid.dy)
        ..quadraticBezierTo(a.x, a.y, end.dx, end.dy),
      paint,
    );
    prevMid = mid;
  }
}

double _w(Stroke s, double p) {
  final k = s.tool == InkTool.pencil ? 0.45 + 0.7 * p : 0.55 + 0.9 * p;
  return math.max(1, s.width * k);
}

Path _smooth(List<InkPoint> pts) {
  final path = Path()..moveTo(pts[0].x, pts[0].y);
  if (pts.length == 1) return path..lineTo(pts[0].x + 0.1, pts[0].y);
  for (var i = 1; i < pts.length - 1; i++) {
    final a = pts[i], b = pts[i + 1];
    path.quadraticBezierTo(a.x, a.y, (a.x + b.x) / 2, (a.y + b.y) / 2);
  }
  return path..lineTo(pts.last.x, pts.last.y);
}

/// A saved drawing, shown at the width it's given and as tall as its ink
/// reaches (at least [minHeight] page units). Reads the file each build:
/// files are small and this keeps it right after editing.
class InkPreview extends StatelessWidget {
  const InkPreview({
    super.key,
    required this.path,
    this.minHeight = 260,
    this.maxHeight,
  });

  final String path;
  final double minHeight;
  final double? maxHeight;

  static InkPage read(String path) {
    try {
      final f = File(path);
      return f.existsSync()
          ? InkPage.parse(f.readAsStringSync())
          : const InkPage();
    } catch (_) {
      return const InkPage();
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: inkEdits,
    builder: (context, _, _) {
      final page = read(path);
      var h = math.max(minHeight, page.inkBottom + 40);
      if (maxHeight != null) h = math.min(h, maxHeight!);
      return AspectRatio(
        aspectRatio: InkPage.pageWidth / h,
        child: CustomPaint(painter: InkPainter(page: page)),
      );
    },
  );
}
