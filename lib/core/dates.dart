/// Small date helpers (no intl dependency). Pure Dart.
library;

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Whole days from [from] to [to], by calendar date (DST-safe).
int daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// `yyyy-MM-dd`, the format stored in the database.
String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

DateTime? parseDateKey(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

String _two(int n) => n.toString().padLeft(2, '0');

String weekdayName(DateTime d) => _weekdays[d.weekday - 1];
String weekdayShort(DateTime d) => weekdayName(d).substring(0, 3);
String monthName(DateTime d) => _months[d.month - 1];
String monthShort(DateTime d) => monthName(d).substring(0, 3);

/// "MONDAY, DEC 21".
String headerDate(DateTime d) =>
    '${weekdayName(d)}, ${monthShort(d)} ${d.day}'.toUpperCase();

/// Short, relative label for a due date: Today, Tomorrow, Yesterday,
/// a weekday within the next week, else "Dec 28" (plus the year if
/// it isn't this year).
String relativeDay(DateTime d, DateTime now) {
  final diff = daysBetween(now, d);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (diff > 1 && diff < 7) return weekdayName(d);
  final base = '${monthShort(d)} ${d.day}';
  return d.year == now.year ? base : '$base, ${d.year}';
}

/// 14:05 → "2:05 PM" or "14:05".
String formatMinutes(int minutes, {bool use24h = false}) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (use24h) return '${_two(h)}:${_two(m)}';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${_two(m)} ${h < 12 ? 'AM' : 'PM'}';
}

String greeting(DateTime now) {
  if (now.hour < 5) return 'Good night';
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 18) return 'Good afternoon';
  return 'Good evening';
}
