import 'package:calm_tasks/core/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 21, 9, 30); // a Monday

  test('dateKey round-trips', () {
    expect(dateKey(DateTime(2026, 3, 7)), '2026-03-07');
    expect(parseDateKey('2026-03-07'), DateTime(2026, 3, 7));
    expect(parseDateKey('nope'), isNull);
  });

  test('daysBetween ignores the time of day', () {
    expect(daysBetween(now, DateTime(2026, 12, 21, 23, 59)), 0);
    expect(daysBetween(now, DateTime(2026, 12, 22)), 1);
    expect(daysBetween(now, DateTime(2026, 12, 20, 23)), -1);
    expect(daysBetween(DateTime(2026, 3, 28), DateTime(2026, 3, 30)), 2);
  });

  test('relativeDay', () {
    expect(relativeDay(DateTime(2026, 12, 21), now), 'Today');
    expect(relativeDay(DateTime(2026, 12, 22), now), 'Tomorrow');
    expect(relativeDay(DateTime(2026, 12, 20), now), 'Yesterday');
    expect(relativeDay(DateTime(2026, 12, 24), now), 'Thursday');
    expect(relativeDay(DateTime(2026, 12, 30), now), 'Dec 30');
    expect(relativeDay(DateTime(2027, 1, 5), now), 'Jan 5, 2027');
  });

  test('formatMinutes', () {
    expect(formatMinutes(0), '12:00 AM');
    expect(formatMinutes(14 * 60 + 5), '2:05 PM');
    expect(formatMinutes(12 * 60), '12:00 PM');
    expect(formatMinutes(14 * 60 + 5, use24h: true), '14:05');
  });

  test('headerDate and greeting', () {
    expect(headerDate(now), 'MONDAY, DEC 21');
    expect(greeting(now), 'Good morning');
    expect(greeting(DateTime(2026, 1, 1, 15)), 'Good afternoon');
    expect(greeting(DateTime(2026, 1, 1, 20)), 'Good evening');
  });
}
