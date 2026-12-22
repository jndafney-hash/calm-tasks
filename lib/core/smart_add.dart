/// Quick add that understands dates, times and repeats typed into the
/// title: "pay rent every 1st 9am", "dentist tue 3:30pm", "call mom
/// tomorrow", "standup every weekday at 9". Pure Dart.
library;

import 'dates.dart';
import 'repeat.dart';

/// What was found in the text. [spans] are the matched parts (start, end)
/// so the field can highlight them; [title] is the text without them.
class SmartParse {
  const SmartParse({
    required this.title,
    this.due,
    this.minutes,
    this.repeat,
    this.spans = const [],
  });

  final String title;
  final DateTime? due;
  final int? minutes;
  final Repeat? repeat;
  final List<(int, int)> spans;

  bool get found => due != null || minutes != null || repeat != null;
}

const _weekdays = {
  'monday': 1,
  'mon': 1,
  'tuesday': 2,
  'tues': 2,
  'tue': 2,
  'wednesday': 3,
  'wed': 3,
  'thursday': 4,
  'thurs': 4,
  'thur': 4,
  'thu': 4,
  'friday': 5,
  'fri': 5,
  'saturday': 6,
  'sat': 6,
  'sunday': 7,
  'sun': 7,
};
const _months = {
  'january': 1,
  'jan': 1,
  'february': 2,
  'feb': 2,
  'march': 3,
  'mar': 3,
  'april': 4,
  'apr': 4,
  'may': 5,
  'june': 6,
  'jun': 6,
  'july': 7,
  'jul': 7,
  'august': 8,
  'aug': 8,
  'september': 9,
  'sept': 9,
  'sep': 9,
  'october': 10,
  'oct': 10,
  'november': 11,
  'nov': 11,
  'december': 12,
  'dec': 12,
};
const _numbers = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'other': 2,
};

String _alt(Iterable<String> words) =>
    (words.toList()..sort((a, b) => b.length - a.length)).join('|');

final _wd = _alt(_weekdays.keys);
final _mo = _alt(_months.keys);

/// Weekdays that count without "on" / "next": not "sun" or "sat", which
/// are everyday words ("enjoy the sun").
final _wdBare = _alt(_weekdays.keys.where((w) => w != 'sun' && w != 'sat'));
final _num = '(?:\\d{1,2}|${_alt(_numbers.keys)})';
const _ord = r'(\d{1,2})(?:st|nd|rd|th)';

int _n(String s) => int.tryParse(s) ?? _numbers[s.toLowerCase()] ?? 1;

/// Parses [text] typed on [now]'s day. Only whole words match, and only
/// one of each kind (the first) is used.
SmartParse smartParse(String text, DateTime now) {
  final today = dayOf(now);
  final spans = <(int, int)>[];
  DateTime? due;
  int? minutes;
  Repeat? repeat;

  // Finds [pattern] as whole words, not overlapping an earlier match.
  RegExpMatch? take(String pattern) {
    final re = RegExp('(?<![\\w#])(?:$pattern)(?![\\w])', caseSensitive: false);
    for (final m in re.allMatches(text)) {
      if (spans.any((s) => m.start < s.$2 && m.end > s.$1)) continue;
      spans.add((m.start, m.end));
      return m;
    }
    return null;
  }

  // ---- repeats ("every …", "daily")
  RegExpMatch? m;
  if ((m = take('every\\s+weekday|on\\s+weekdays|weekdays')) != null) {
    repeat = const Repeat.weekdaysOnly();
  } else if ((m = take('every\\s+weekend|on\\s+weekends|weekends')) != null) {
    repeat = const Repeat(RepeatUnit.week, weekdays: {6, 7});
  } else if ((m = take(
        'every\\s+(?:($_num)\\s+)?($_wd)'
        '((?:\\s*(?:,|and|&)\\s*(?:$_wd))*)',
      )) !=
      null) {
    final days = {
      for (final w in RegExp(
        _wd,
        caseSensitive: false,
      ).allMatches(m!.group(0)!.substring(5)))
        _weekdays[w.group(0)!.toLowerCase()]!,
    };
    repeat = Repeat(
      RepeatUnit.week,
      every: m.group(1) == null ? 1 : _n(m.group(1)!),
      weekdays: days,
    );
  } else if ((m = take(
        'every\\s+(?:month\\s+on\\s+the\\s+)?(?:$_ord|last\\s+day)(?:\\s+of\\s+the\\s+month)?',
      )) !=
      null) {
    final d = m!.group(1);
    repeat = Repeat(
      RepeatUnit.month,
      day: d == null ? -1 : int.parse(d).clamp(1, 31),
    );
  } else if ((m = take(
        'every\\s+(?:($_num)\\s+)?(days?|weeks?|months?|years?)',
      )) !=
      null) {
    final unit = switch (m!.group(2)!.toLowerCase()[0]) {
      'd' => RepeatUnit.day,
      'w' => RepeatUnit.week,
      'm' => RepeatUnit.month,
      _ => RepeatUnit.year,
    };
    repeat = Repeat(unit, every: m.group(1) == null ? 1 : _n(m.group(1)!));
  } else if ((m = take('daily|everyday')) != null) {
    repeat = const Repeat.daily();
  } else if ((m = take('weekly')) != null) {
    repeat = const Repeat(RepeatUnit.week);
  } else if ((m = take('monthly')) != null) {
    repeat = const Repeat(RepeatUnit.month);
  } else if ((m = take('yearly|annually')) != null) {
    repeat = const Repeat(RepeatUnit.year);
  }

  // ---- times ("9am", "9:30 pm", "at 9", "21:00", "noon")
  if ((m = take(
        '(?:at\\s+)?(\\d{1,2})(?::(\\d{2}))?\\s*(am|pm|a\\.m\\.|p\\.m\\.)',
      )) !=
      null) {
    var h = int.parse(m!.group(1)!) % 12;
    if (m.group(3)!.toLowerCase().startsWith('p')) h += 12;
    final mm = int.parse(m.group(2) ?? '0');
    if (h < 24 && mm < 60) minutes = h * 60 + mm;
  } else if ((m = take('(?:at\\s+)?([01]?\\d|2[0-3]):([0-5]\\d)')) != null) {
    minutes = int.parse(m!.group(1)!) * 60 + int.parse(m.group(2)!);
  } else if ((m = take('(?:at\\s+)?(noon|midday)')) != null) {
    minutes = 12 * 60;
  } else if ((m = take('at\\s+(\\d{1,2})')) != null) {
    // "at 9": a bare hour, daytime guess (1–6 → afternoon).
    final h = int.parse(m!.group(1)!);
    if (h >= 1 && h <= 12) minutes = (h <= 6 ? h + 12 : h) * 60;
    if (h == 0 || h > 12 && h < 24) minutes = h * 60;
  }

  // ---- dates
  if ((m = take('today|tonight')) != null) {
    due = today;
    if (m!.group(0)!.toLowerCase() == 'tonight') minutes ??= 20 * 60;
  } else if ((m = take('tomorrow|tmrw|tmr')) != null) {
    due = addDays(today, 1);
  } else if ((m = take('in\\s+($_num)\\s+(days?|weeks?|months?)')) != null) {
    final n = _n(m!.group(1)!);
    due = switch (m.group(2)!.toLowerCase()[0]) {
      'd' => addDays(today, n),
      'w' => addDays(today, 7 * n),
      _ => DateTime(today.year, today.month + n, today.day),
    };
  } else if ((m = take('next\\s+week')) != null) {
    due = addDays(today, 8 - today.weekday);
  } else if ((m = take('(?:next|this|on)\\s+($_wd)|($_wdBare)')) != null) {
    final w = _weekdays[(m!.group(1) ?? m.group(2))!.toLowerCase()]!;
    var ahead = (w - today.weekday + 7) % 7;
    if (ahead == 0) ahead = 7;
    due = addDays(today, ahead);
  } else if ((m = take(
        '(?:on\\s+)?($_mo)\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?',
      )) !=
      null) {
    due = _upcoming(
      today,
      _months[m!.group(1)!.toLowerCase()]!,
      int.parse(m.group(2)!),
    );
  } else if ((m = take(
        '(?:on\\s+)?(?:the\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?($_mo)',
      )) !=
      null) {
    due = _upcoming(
      today,
      _months[m!.group(2)!.toLowerCase()]!,
      int.parse(m.group(1)!),
    );
  } else if ((m = take('(\\d{1,2})/(\\d{1,2})')) != null) {
    // US order: month/day.
    final mo = int.parse(m!.group(1)!), d = int.parse(m.group(2)!);
    if (mo >= 1 && mo <= 12) due = _upcoming(today, mo, d);
  } else if ((m = take('on\\s+the\\s+$_ord')) != null) {
    final d = int.parse(m!.group(1)!);
    var c = DateTime(today.year, today.month, d);
    if (c.isBefore(today) || c.month != today.month) {
      c = DateTime(today.year, today.month + 1, d);
    }
    due = c;
  }

  // A time with no date: today, or tomorrow if that time has passed.
  if (due == null && minutes != null && repeat == null) {
    due = now.hour * 60 + now.minute < minutes ? today : addDays(today, 1);
  }
  if (repeat != null) due = repeat.firstOnOrAfter(due ?? today);

  spans.sort((a, b) => a.$1 - b.$1);
  var title = text;
  for (final s in spans.reversed) {
    title = title.substring(0, s.$1) + title.substring(s.$2);
  }
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Words left dangling by the cut ("call mom at" → "call mom").
  title = title
      .replaceAll(RegExp(r'\s+(at|on|by|due)$', caseSensitive: false), '')
      .trim();
  return SmartParse(
    title: title,
    due: due,
    minutes: minutes,
    repeat: repeat,
    spans: spans,
  );
}

/// [month]/[day] this year, or next year if that's passed.
DateTime? _upcoming(DateTime today, int month, int day) {
  if (day < 1 || day > 31) return null;
  var d = DateTime(today.year, month, day);
  if (d.month != month) return null;
  if (d.isBefore(today)) d = DateTime(today.year + 1, month, day);
  return d;
}

/// A date typed into a date field: "12/28", "12/28/27", "2027-01-05",
/// "Dec 28", "28 dec", "fri", "tomorrow", "in 3 days". A date with no
/// year that has passed means next year. Null if it isn't one.
DateTime? parseTypedDate(String text, DateTime now) {
  final s = text.trim().toLowerCase();
  if (s.isEmpty) return null;
  final today = dayOf(now);
  DateTime? valid(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final out = DateTime(y, m, d);
    return out.month == m ? out : null;
  }

  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(s);
  if (iso != null) {
    return valid(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  }
  final us = RegExp(r'^(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{2,4}))?$')
      .firstMatch(s);
  if (us != null) {
    final m = int.parse(us[1]!), d = int.parse(us[2]!);
    if (us[3] != null) {
      var y = int.parse(us[3]!);
      if (y < 100) y += 2000;
      return valid(y, m, d);
    }
    final d0 = valid(today.year, m, d);
    if (d0 == null) return null;
    return d0.isBefore(today) ? valid(today.year + 1, m, d) : d0;
  }
  final p = smartParse(s, now);
  if (p.due == null) return null;
  // Everything typed should be the date (not "dec 28 buy milk").
  final rest = p.title.replaceAll(RegExp(r'[\s,]+|\bon\b'), '');
  return rest.isEmpty ? p.due : null;
}
