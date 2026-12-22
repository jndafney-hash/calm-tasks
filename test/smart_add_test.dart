import 'package:calm_tasks/core/repeat.dart';
import 'package:calm_tasks/core/smart_add.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Monday Dec 21 2026, 10:00.
  final now = DateTime(2026, 12, 21, 10);
  DateTime d(int m, int day, [int y = 2026]) => DateTime(y, m, day);

  void check(
    String text,
    String title, {
    DateTime? due,
    int? min,
    Repeat? repeat,
  }) {
    final p = smartParse(text, now);
    expect(p.title, title, reason: text);
    expect(p.due, due, reason: '$text: due');
    expect(p.minutes, min, reason: '$text: time');
    expect(p.repeat, repeat, reason: '$text: repeat');
  }

  test('dates', () {
    check('Call mom tomorrow', 'Call mom', due: d(12, 22));
    check('call mom today', 'call mom', due: d(12, 21));
    check('dentist tue', 'dentist', due: d(12, 22));
    check('dentist on Monday', 'dentist', due: d(12, 28));
    check('review next friday', 'review', due: d(12, 25));
    check('taxes jan 15', 'taxes', due: DateTime(2027, 1, 15));
    check('party 31st Dec', 'party', due: d(12, 31));
    check('dinner 12/24', 'dinner', due: d(12, 24));
    check('pack in 3 days', 'pack', due: d(12, 24));
    check('plan next week', 'plan', due: d(12, 28));
    check('bills on the 5th', 'bills', due: DateTime(2027, 1, 5));
  });

  test('times', () {
    check('dentist tue 3:30pm', 'dentist', due: d(12, 22), min: 15 * 60 + 30);
    check('standup 9am', 'standup', due: d(12, 22), min: 9 * 60);
    check('lunch at noon', 'lunch', due: d(12, 21), min: 12 * 60);
    check('call at 5', 'call', due: d(12, 21), min: 17 * 60);
    check('gym 18:15 tomorrow', 'gym', due: d(12, 22), min: 18 * 60 + 15);
    check('movie tonight', 'movie', due: d(12, 21), min: 20 * 60);
  });

  test('repeats', () {
    check(
      'pay rent every 1st 9am',
      'pay rent',
      due: DateTime(2027, 1, 1),
      min: 9 * 60,
      repeat: const Repeat(RepeatUnit.month, day: 1),
    );
    check(
      'standup every weekday at 9am',
      'standup',
      due: d(12, 21),
      min: 9 * 60,
      repeat: const Repeat.weekdaysOnly(),
    );
    check(
      'bins every tue and fri',
      'bins',
      due: d(12, 22),
      repeat: const Repeat(RepeatUnit.week, weekdays: {2, 5}),
    );
    check(
      'water plants every 3 days',
      'water plants',
      due: d(12, 21),
      repeat: const Repeat(RepeatUnit.day, every: 3),
    );
    check(
      'vitamins daily',
      'vitamins',
      due: d(12, 21),
      repeat: const Repeat.daily(),
    );
    check(
      'payday every other friday',
      'payday',
      due: d(12, 25),
      repeat: const Repeat(RepeatUnit.week, every: 2, weekdays: {5}),
    );
    check(
      'budget every last day of the month',
      'budget',
      due: d(12, 31),
      repeat: const Repeat(RepeatUnit.month, day: -1),
    );
  });

  test('leaves ordinary words and tags alone', () {
    check('enjoy the sun', 'enjoy the sun');
    check('buy #mon stickers', 'buy #mon stickers');
    check('read chapter 3', 'read chapter 3');
    expect(smartParse('Call mom tomorrow', now).spans, [(9, 17)]);
  });
}
