/// Build 359: clay drawn as simple shapes (balls, teardrops, snakes…) in
/// a unit square, so ✨ plans can show what to roll and how a piece looks
/// after each step. Pure data; `ClayDrawing` (clay_drawing.dart) paints it.
library;

/// The shapes a drawing can use.
const clayShapeKinds = [
  'ball',
  'oval',
  'teardrop',
  'snake',
  'disc',
  'cone',
  'log',
  'sheet',
  'cube',
];

/// One shape: [kind] from [clayShapeKinds], centered at ([x], [y]) with
/// size [w] × [h] (all 0–1, y down), turned [rot] degrees.
class ClayShape {
  const ClayShape(
    this.kind, {
    required this.color,
    this.x = 0.5,
    this.y = 0.5,
    this.w = 0.3,
    this.h = 0.3,
    this.rot = 0,
  });
  final String kind;
  final int color;
  final double x, y, w, h, rot;

  Map<String, Object?> toJson() => {
    's': kind,
    'c': color,
    'x': _r(x),
    'y': _r(y),
    'w': _r(w),
    'h': _r(h),
    if (rot != 0) 'r': rot.round(),
  };

  static double _r(double v) => (v * 1000).round() / 1000;

  static ClayShape? fromJson(Object? j) {
    if (j is! Map || j['s'] is! String || j['c'] is! num) return null;
    double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    return ClayShape(
      j['s'] as String,
      color: (j['c'] as num).toInt(),
      x: n('x', 0.5),
      y: n('y', 0.5),
      w: n('w', 0.3),
      h: n('h', 0.3),
      rot: n('r', 0),
    );
  }

  /// From a ✨ plan's shape (`{"kind","color":"#RRGGBB","x",…}`): unknown
  /// kinds become balls, numbers are kept inside the square.
  static ClayShape? fromPlan(Object? j) {
    if (j is! Map) return null;
    final c = hexColor(j['color']);
    if (c == null) return null;
    double n(String k, double d, double lo, double hi) {
      final v = j[k];
      final x = v is num && v.isFinite ? v.toDouble() : d;
      return x.clamp(lo, hi);
    }

    final kind = j['kind'] is String && clayShapeKinds.contains(j['kind'])
        ? j['kind'] as String
        : 'ball';
    return ClayShape(
      kind,
      color: c,
      x: n('x', 0.5, 0, 1),
      y: n('y', 0.5, 0, 1),
      w: n('w', 0.3, 0.02, 1),
      h: n('h', 0.3, 0.02, 1),
      rot: n('rot', 0, -360, 360),
    );
  }
}

/// "#RRGGBB" (or "RRGGBB") → an opaque ARGB int; null if it isn't one.
int? hexColor(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(v.trim());
  return m == null ? null : 0xFF000000 | int.parse(m[1]!, radix: 16);
}

String hexOf(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

List<ClayShape> shapesFromJson(Object? j) => [
  if (j is List)
    for (final x in j) ?ClayShape.fromJson(x),
];

List<Map<String, Object?>> shapesToJson(List<ClayShape> s) => [
  for (final x in s) x.toJson(),
];

/// A drawing of a single loose shape, for a part without its own drawing:
/// [count] of them side by side.
List<ClayShape> looseShapes(String shape, int color, int count) {
  final k = _kindFor(shape);
  final n = count.clamp(1, 5);
  final (w, h) = switch (k) {
    'snake' => (0.7, 0.12),
    'log' => (0.5, 0.2),
    'teardrop' => (0.22, 0.34),
    'oval' => (0.28, 0.2),
    'sheet' => (0.6, 0.4),
    'disc' => (0.4, 0.3),
    'cone' => (0.3, 0.38),
    _ => (0.36, 0.36),
  };
  final scale = n == 1 ? 1.6 : 1.0;
  final step = 0.9 / n;
  return [
    for (var i = 0; i < n; i++)
      ClayShape(
        k,
        color: color,
        x: n == 1 ? 0.5 : 0.05 + step * (i + 0.5),
        y: 0.5,
        w: (n == 1 ? w * scale : (w).clamp(0.05, step * 0.95)).clamp(0.05, 0.9),
        h: (n == 1 ? h * scale : h).clamp(0.05, 0.9),
        rot: k == 'snake' && n > 1 ? 90 : 0,
      ),
  ];
}

/// The closest drawable kind for a part's shape words ("thick oval" →
/// oval, "egg over foil" → oval, "small pieces" → ball).
String _kindFor(String shape) {
  final s = shape.toLowerCase();
  for (final k in clayShapeKinds) {
    if (s.contains(k)) return k;
  }
  if (s.contains('egg')) return 'oval';
  if (s.contains('rope') || s.contains('coil')) return 'snake';
  if (s.contains('flat') || s.contains('slab')) return 'sheet';
  if (s.contains('drop')) return 'teardrop';
  return 'ball';
}
