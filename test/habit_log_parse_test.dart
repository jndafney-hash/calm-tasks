import 'package:calm_tasks/core/habit_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('times as people type them', () {
    expect(parseDuration('30'), 30 * 60);
    expect(parseDuration('30 min'), 30 * 60);
    expect(parseDuration('30m'), 30 * 60);
    expect(parseDuration('1h 20m'), 80 * 60);
    expect(parseDuration('1 hr 20 min'), 80 * 60);
    expect(parseDuration('1.5 hours'), 90 * 60);
    expect(parseDuration('45 sec'), 45);
    expect(parseDuration('25:30'), 25 * 60 + 30);
    expect(parseDuration('1:02:30'), 3600 + 150);
    expect(parseDuration('soon'), isNull);
    expect(parseDuration('5 parsecs'), isNull);
  });

  test('numbers with units', () {
    expect(parseLooseNumber('3.1 mi'), 3.1);
    expect(parseLooseNumber('3,5'), 3.5);
    expect(parseLooseNumber('about 5 km'), 5);
    expect(parseLooseNumber('far'), isNull);
  });
}
