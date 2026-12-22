import 'dart:convert';
import 'dart:math' as math;

/// Handwriting and drawings: plain data, no Flutter. A drawing is a list
/// of strokes on a page of a fixed logical width ([InkPage.pageWidth]), so it
/// looks the same on any screen; the canvas scales it to fit.

enum InkTool { pen, pencil, highlighter }

enum Paper { plain, lined, grid, dots }

class InkPoint {
  const InkPoint(this.x, this.y, [this.p = 0.5]);

  final double x;
  final double y;

  /// Pressure 0–1 (0.5 when the screen doesn't report it).
  final double p;
}

class Stroke {
  const Stroke({
    required this.tool,
    required this.color,
    required this.width,
    required this.points,
  });

  final InkTool tool;
  final int color;
  final double width;
  final List<InkPoint> points;

  Stroke withPoints(List<InkPoint> points) =>
      Stroke(tool: tool, color: color, width: width, points: points);

  /// Bounds, padded by half the width.
  ({double left, double top, double right, double bottom}) get bounds {
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final q in points) {
      l = math.min(l, q.x);
      t = math.min(t, q.y);
      r = math.max(r, q.x);
      b = math.max(b, q.y);
    }
    final h = width / 2 + 1;
    return (left: l - h, top: t - h, right: r + h, bottom: b + h);
  }

  /// Whether a circle at ([x], [y]) of [radius] touches this stroke.
  bool hits(double x, double y, double radius) {
    final reach = radius + width / 2;
    if (points.length == 1) {
      final q = points.first;
      return _dist2(q.x, q.y, x, y) <= reach * reach;
    }
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      if (_segDist2(x, y, a.x, a.y, b.x, b.y) <= reach * reach) return true;
    }
    return false;
  }

  Map<String, Object> toJson() => {
    't': tool.name,
    'c': color,
    'w': _round(width),
    // Flat [x, y, p, x, y, p, ...], rounded: small files.
    'p': [
      for (final q in points) ...[_round(q.x), _round(q.y), _round(q.p, 100)],
    ],
  };

  static Stroke? fromJson(Object? j) {
    if (j is! Map) return null;
    final flat = j['p'];
    if (flat is! List || flat.length < 3) return null;
    final pts = <InkPoint>[];
    for (var i = 0; i + 2 < flat.length; i += 3) {
      final x = flat[i], y = flat[i + 1], p = flat[i + 2];
      if (x is! num || y is! num || p is! num) return null;
      pts.add(InkPoint(x.toDouble(), y.toDouble(), p.toDouble()));
    }
    return Stroke(
      tool: InkTool.values.firstWhere(
        (t) => t.name == j['t'],
        orElse: () => InkTool.pen,
      ),
      color: (j['c'] as num?)?.toInt() ?? 0xFF000000,
      width: (j['w'] as num?)?.toDouble() ?? 3,
      points: pts,
    );
  }
}

class InkPage {
  const InkPage({
    this.strokes = const [],
    this.height = InkPage.pageWidth * 1.3,
    this.paper = Paper.plain,
  });

  /// Every drawing is this many units wide.
  static const pageWidth = 1000.0;

  final List<Stroke> strokes;

  /// Page height in the same units; grows as you write further down.
  final double height;
  final Paper paper;

  bool get isEmpty => strokes.isEmpty;

  InkPage copyWith({List<Stroke>? strokes, double? height, Paper? paper}) =>
      InkPage(
        strokes: strokes ?? this.strokes,
        height: height ?? this.height,
        paper: paper ?? this.paper,
      );

  /// Removes every stroke the eraser at ([x], [y]) touches; the same InkPage
  /// if none.
  InkPage erase(double x, double y, double radius) {
    final kept = [
      for (final s in strokes)
        if (!s.hits(x, y, radius)) s,
    ];
    return kept.length == strokes.length ? this : copyWith(strokes: kept);
  }

  /// Bottom of the lowest stroke (0 if empty).
  double get inkBottom => strokes.isEmpty
      ? 0
      : strokes.map((s) => s.bounds.bottom).reduce(math.max);

  String toJsonString() => jsonEncode({
    'v': 1,
    'h': _round(height),
    'paper': paper.name,
    's': [for (final s in strokes) s.toJson()],
  });

  /// Broken or empty input gives an empty page rather than an error.
  static InkPage parse(String? text) {
    if (text == null || text.trim().isEmpty) return const InkPage();
    try {
      final j = jsonDecode(text);
      if (j is! Map) return const InkPage();
      return InkPage(
        strokes: [
          for (final s in (j['s'] as List? ?? const [])) ?Stroke.fromJson(s),
        ],
        height: (j['h'] as num?)?.toDouble() ?? InkPage.pageWidth * 1.3,
        paper: Paper.values.firstWhere(
          (p) => p.name == j['paper'],
          orElse: () => Paper.plain,
        ),
      );
    } on FormatException {
      return const InkPage();
    }
  }
}

/// Drops points closer than [minGap] to the last kept one (a finger
/// resting still sends many), always keeping the last.
List<InkPoint> thinPoints(List<InkPoint> pts, {double minGap = 1.5}) {
  if (pts.length < 3) return pts;
  final out = [pts.first];
  for (var i = 1; i < pts.length - 1; i++) {
    final l = out.last;
    if (_dist2(l.x, l.y, pts[i].x, pts[i].y) >= minGap * minGap) {
      out.add(pts[i]);
    }
  }
  out.add(pts.last);
  return out;
}

double _round(double v, [int by = 10]) => (v * by).roundToDouble() / by;

double _dist2(double ax, double ay, double bx, double by) =>
    (ax - bx) * (ax - bx) + (ay - by) * (ay - by);

double _segDist2(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  if (len2 == 0) return _dist2(px, py, ax, ay);
  final t = (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0);
  return _dist2(px, py, ax + t * dx, ay + t * dy);
}
