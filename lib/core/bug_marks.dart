/// Build 378: the pure parts of the new Bug report page: touch points,
/// the nested section list, and what an eraser hits.
library;

import 'dart:math' as math;

/// What you did (or want to do) at a touch point. You can add your own.
const touchGestures = [
  'Single tap',
  'Double tap',
  'Hold',
  'Swipe',
  'Scroll',
  'Animate',
];

/// The one that means "I want this animated".
const animateGesture = 'Animate';

/// A numbered spot on the screenshot: what you did there, what you
/// wanted, and what happened.
class TouchPoint {
  const TouchPoint({
    this.gesture = 'Single tap',
    this.want = '',
    this.got = '',
  });
  final String gesture;
  final String want;
  final String got;

  bool get animate => gesture == animateGesture;

  TouchPoint copyWith({String? gesture, String? want, String? got}) =>
      TouchPoint(
        gesture: gesture ?? this.gesture,
        want: want ?? this.want,
        got: got ?? this.got,
      );

  Map<String, Object?> toJson() => {'g': gesture, 'w': want, 'h': got};

  static TouchPoint fromJson(Object? j) => j is Map
      ? TouchPoint(
          gesture: '${j['g'] ?? touchGestures.first}',
          want: '${j['w'] ?? ''}',
          got: '${j['h'] ?? ''}',
        )
      : const TouchPoint();
}

/// The touch points as Claude reads them.
List<String> touchLines(List<TouchPoint> points) => [
  if (points.isNotEmpty) 'Touch points on the picture:',
  for (final (i, p) in points.indexed) ...[
    '${i + 1}. ${p.animate ? 'Animate this' : p.gesture}',
    if (p.want.trim().isNotEmpty) '   Expected: ${p.want.trim()}',
    if (p.got.trim().isNotEmpty) '   Happened: ${p.got.trim()}',
  ],
];

/// Is ([x], [y]) within [r] of the line through [pts]?
bool nearLine(List<(double, double)> pts, double x, double y, double r) {
  if (pts.isEmpty) return false;
  double dist((double, double) a, (double, double) b) {
    final dx = b.$1 - a.$1, dy = b.$2 - a.$2;
    final len = dx * dx + dy * dy;
    final t = len == 0
        ? 0.0
        : (((x - a.$1) * dx + (y - a.$2) * dy) / len).clamp(0.0, 1.0);
    final px = a.$1 + t * dx - x, py = a.$2 + t * dy - y;
    return math.sqrt(px * px + py * py);
  }

  if (pts.length == 1) return dist(pts.first, pts.first) <= r;
  for (var i = 1; i < pts.length; i++) {
    if (dist(pts[i - 1], pts[i]) <= r) return true;
  }
  return false;
}

/// A place in the app, with the places inside it ("Projects › Clay ›
/// Clay Stash"), like folders.
class SectionNode {
  const SectionNode(this.name, [this.children = const []]);
  final String name;
  final List<SectionNode> children;
}

const sectionArrow = ' › ';

String joinSection(List<String> path) => path.join(sectionArrow);

List<String> splitSection(String s) => [
  for (final p in s.split('›'))
    if (p.trim().isNotEmpty) p.trim(),
];

/// Every path in [roots] whose last name (or whole path) has [query].
List<List<String>> findSections(List<SectionNode> roots, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final out = <List<String>>[];
  void walk(SectionNode n, List<String> above) {
    final path = [...above, n.name];
    if (joinSection(path).toLowerCase().contains(q)) out.add(path);
    for (final c in n.children) {
      walk(c, path);
    }
  }

  for (final r in roots) {
    walk(r, const []);
  }
  // The ones named like it come first.
  final named = [
    for (final p in out)
      if (p.last.toLowerCase().contains(q)) p,
  ];
  return [
    ...named,
    for (final p in out)
      if (!named.contains(p)) p,
  ];
}

/// The path to the place called [name], if there is one.
List<String>? pathTo(List<SectionNode> roots, String name) {
  final n = name.trim().toLowerCase();
  for (final p in findSections(roots, name)) {
    if (p.last.toLowerCase() == n) return p;
  }
  return null;
}

/// "Gaming device page" → "Gaming device"; a project's own page → ''.
String placeName(String screen) {
  final s = screen.trim();
  if (s == 'Project screen') return '';
  final named = switch (s) {
    'Clay library page' => 'Clay Stash',
    'Clay piece page' => 'Clay piece',
    'Gaming device page' => 'Device page',
    'Gaming game page' => 'Game page',
    'Game shelf page' => 'Game shelf',
    'Test run screen' => 'Tests',
    _ => null,
  };
  if (named != null) return named;
  // Short names ("Device page") read better whole.
  if (s.split(' ').length <= 2 && s.endsWith(' page')) return s;
  return s.replaceFirst(RegExp(r' (screen|page)$'), '');
}
