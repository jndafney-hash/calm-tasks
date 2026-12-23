import 'package:calm_tasks/core/fill_level.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a glass wider at the top fills higher than half by half the goal', () {
    expect(trapezoidHeightFor(0, 0.66, 1), 0);
    expect(trapezoidHeightFor(1, 0.66, 1), 1);
    final h = trapezoidHeightFor(0.5, 0.66, 1);
    expect(h, greaterThan(0.5));
    // The area below h really is half.
    final area = 0.66 * h + (1 - 0.66) * h * h / 2;
    expect(area / ((0.66 + 1) / 2), closeTo(0.5, 1e-9));
    expect(trapezoidHeightFor(0.3, 1, 1), closeTo(0.3, 1e-9));
  });

  test('an orb: half is half; a quarter sits higher than a quarter', () {
    expect(circleHeightFor(0.5), closeTo(0.5, 1e-6));
    expect(circleHeightFor(0.25), greaterThan(0.25));
    expect(circleHeightFor(0.25), closeTo(0.298, 0.002));
    expect(circleHeightFor(1.2), 1);
  });
}
