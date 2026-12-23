/// How high to draw a fill so the *amount* shown matches a fraction of a
/// goal. A glass that widens upward, or a round orb, holds more or less
/// per unit of height, so "half the goal" isn't half the height.
library;

import 'dart:math' as math;

/// Height (0..1 of the inside) at which a shape that is [bottom] wide at
/// the base and [top] wide at the brim holds [fraction] of its area.
double trapezoidHeightFor(double fraction, double bottom, double top) {
  final f = fraction.clamp(0.0, 1.0);
  if (f == 0 || f == 1) return f;
  // Area to height h (0..1): bottom*h + (top-bottom)*h²/2, total (b+t)/2.
  final a = (top - bottom) / 2, b = bottom, c = -f * (bottom + top) / 2;
  if (a.abs() < 1e-9) return f;
  return (-b + math.sqrt(b * b - 4 * a * c)) / (2 * a);
}

/// Height (0..1 of the diameter) at which a circle is [fraction] full.
double circleHeightFor(double fraction) {
  final f = fraction.clamp(0.0, 1.0);
  if (f == 0 || f == 1) return f;
  // Segment area of a unit circle filled to height h (0..2), over π.
  double area(double h) {
    final d = 1 - h; // distance from the center to the surface
    return (math.acos(d) - d * math.sqrt(1 - d * d)) / math.pi;
  }

  var lo = 0.0, hi = 2.0;
  for (var i = 0; i < 40; i++) {
    final mid = (lo + hi) / 2;
    if (area(mid) < f) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 4;
}
