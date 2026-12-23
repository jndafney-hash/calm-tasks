/// Habit categories, the fields a habit logs (distance, time, pages…), and
/// log entries (one per glass, run, reading session…, each with a note).
/// Pure Dart.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'dates.dart';

/// What a field holds. Stored by name in JSON.
enum MeasureType {
  /// A number with a unit ("12 reps", "350 kcal").
  number,

  /// A distance in [Measure.unit] (mi or km). Pace comes from it.
  distance,

  /// A time, stored as seconds, typed as 32:10 or 1:02:03.
  duration,

  /// Free text ("What did you read?").
  text,
}

/// One field a habit asks for when you log it.
class Measure {
  const Measure({
    required this.id,
    required this.name,
    required this.type,
    this.unit = '',
  });

  /// Stable key into [HabitEntry.values] (renaming keeps history).
  final String id;
  final String name;
  final MeasureType type;
  final String unit;

  bool get isNumeric => type != MeasureType.text;

  Measure copyWith({String? name, MeasureType? type, String? unit}) => Measure(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    unit: unit ?? this.unit,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    if (unit.isNotEmpty) 'unit': unit,
  };

  static Measure? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['name'];
    if (id is! String || name is! String) return null;
    final type = MeasureType.values.firstWhere(
      (t) => t.name == j['type'],
      orElse: () => MeasureType.number,
    );
    return Measure(
      id: id,
      name: name,
      type: type,
      unit: (j['unit'] as String?) ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Measure &&
      other.id == id &&
      other.name == name &&
      other.type == type &&
      other.unit == unit;

  @override
  int get hashCode => Object.hash(id, name, type, unit);
}

String encodeMeasures(List<Measure> m) =>
    m.isEmpty ? '' : jsonEncode([for (final x in m) x.toJson()]);

List<Measure> decodeMeasures(String? s) {
  if (s == null || s.isEmpty) return const [];
  try {
    final list = jsonDecode(s);
    if (list is! List) return const [];
    return [for (final j in list) ?Measure.fromJson(j)];
  } on FormatException {
    return const [];
  }
}

/// A fresh id not used by [existing].
String newMeasureId(Iterable<Measure> existing) {
  final used = existing.map((m) => m.id).toSet();
  for (var i = 1; ; i++) {
    if (!used.contains('f$i')) return 'f$i';
  }
}

/// A group of habits that also says what new habits in it log.
class HabitCategory {
  const HabitCategory({
    required this.id,
    required this.name,
    required this.color,
    this.icon = 0,
    this.amount = false,
    this.unit = '',
    this.measures = const [],
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final int color;
  final int icon;

  /// New habits count an amount (glasses, kcal) rather than done / not.
  final bool amount;
  final String unit;

  /// Fields new habits in this category ask for.
  final List<Measure> measures;
  final int sortOrder;

  HabitCategory copyWith({
    int? id,
    String? name,
    int? color,
    int? icon,
    bool? amount,
    String? unit,
    List<Measure>? measures,
    int? sortOrder,
  }) => HabitCategory(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color ?? this.color,
    icon: icon ?? this.icon,
    amount: amount ?? this.amount,
    unit: unit ?? this.unit,
    measures: measures ?? this.measures,
    sortOrder: sortOrder ?? this.sortOrder,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'amount': amount ? 1 : 0,
    'unit': unit,
    'measures': encodeMeasures(measures),
    'sort_order': sortOrder,
  };

  static HabitCategory fromRow(Map<String, Object?> r) => HabitCategory(
    id: r['id']! as int,
    name: r['name']! as String,
    color: r['color']! as int,
    icon: (r['icon'] as int?) ?? 0,
    amount: (r['amount'] as int?) == 1,
    unit: (r['unit'] as String?) ?? '',
    measures: decodeMeasures(r['measures'] as String?),
    sortOrder: (r['sort_order'] as int?) ?? 0,
  );
}

/// The categories a new install starts with (the user can change them).
/// Icons index ui/habits/habit_style.dart's list.
List<HabitCategory> defaultCategories() => const [
  HabitCategory(id: 0, name: 'Hygiene', color: 0xFF5FB3B3, icon: 5),
  HabitCategory(
    id: 0,
    name: 'Fitness',
    color: 0xFF7DB38A,
    icon: 3,
    sortOrder: 1,
    measures: [
      Measure(
        id: 'f1',
        name: 'Distance',
        type: MeasureType.distance,
        unit: 'mi',
      ),
      Measure(id: 'f2', name: 'Time', type: MeasureType.duration),
    ],
  ),
  HabitCategory(
    id: 0,
    name: 'Nutrition',
    color: 0xFF5B8DB8,
    icon: 9,
    sortOrder: 2,
    amount: true,
  ),
  HabitCategory(
    id: 0,
    name: 'Education',
    color: 0xFF8C7FC9,
    icon: 2,
    sortOrder: 3,
    measures: [
      Measure(id: 'f1', name: 'What', type: MeasureType.text),
      Measure(id: 'f2', name: 'Minutes', type: MeasureType.number, unit: 'min'),
    ],
  ),
  HabitCategory(
    id: 0,
    name: 'Mind',
    color: 0xFF7FA7CF,
    icon: 4,
    sortOrder: 4,
    measures: [
      Measure(id: 'f1', name: 'Minutes', type: MeasureType.number, unit: 'min'),
    ],
  ),
];

/// One log: a glass of water, a run, a reading session. [amount] counts
/// towards an amount habit's goal; [values] holds the habit's fields by
/// [Measure.id] (numbers, seconds for times, text).
class HabitEntry {
  const HabitEntry({
    required this.id,
    required this.habitId,
    required this.day,
    required this.at,
    this.amount = 0,
    this.values = const {},
    this.note = '',
  });

  final int id;
  final int habitId;
  final DateTime day;
  final DateTime at;
  final double amount;
  final Map<String, Object> values;
  final String note;

  double? number(String measureId) {
    final v = values[measureId];
    return v is num ? v.toDouble() : null;
  }

  String? text(String measureId) {
    final v = values[measureId];
    return v is String && v.isNotEmpty ? v : null;
  }

  bool get isEmpty => amount == 0 && values.isEmpty && note.trim().isEmpty;

  HabitEntry copyWith({
    int? id,
    DateTime? day,
    double? amount,
    Map<String, Object>? values,
    String? note,
  }) => HabitEntry(
    id: id ?? this.id,
    habitId: habitId,
    day: day ?? this.day,
    at: at,
    amount: amount ?? this.amount,
    values: values ?? this.values,
    note: note ?? this.note,
  );

  Map<String, Object?> toRow() => {
    if (id != 0) 'id': id,
    'habit_id': habitId,
    'day': dateKey(day),
    'at': at.millisecondsSinceEpoch,
    'amount': amount,
    'data': values.isEmpty ? '' : jsonEncode(values),
    'note': note,
  };

  static HabitEntry fromRow(Map<String, Object?> r) {
    var values = const <String, Object>{};
    final data = r['data'] as String?;
    if (data != null && data.isNotEmpty) {
      try {
        final m = jsonDecode(data);
        if (m is Map) {
          values = {
            for (final MapEntry(:key, :value) in m.entries)
              if (key is String && (value is num || value is String))
                key: value as Object,
          };
        }
      } on FormatException {
        // Keep the entry, lose the unreadable fields.
      }
    }
    return HabitEntry(
      id: r['id']! as int,
      habitId: r['habit_id']! as int,
      day: parseDateKey(r['day']! as String) ?? DateTime(2000),
      at: DateTime.fromMillisecondsSinceEpoch((r['at'] as int?) ?? 0),
      amount: ((r['amount'] as num?) ?? 0).toDouble(),
      values: values,
      note: (r['note'] as String?) ?? '',
    );
  }
}

// ------------------------------------------------------------ formatting

/// 1930 → "32:10", 3723 → "1:02:03".
String formatDuration(num seconds) {
  final s = seconds.round();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// "32:10" → 1930, "1:02:03" → 3723, "45" → 45 minutes. Null if unreadable.
int? parseDuration(String text) {
  final t = text.trim().toLowerCase().replaceAll(',', '.');
  if (t.isEmpty) return null;
  // "1:30" (min:sec) or "1:02:30" (h:min:sec).
  if (t.contains(':')) {
    final parts = t.split(':');
    if (parts.length > 3) return null;
    final nums = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p.trim());
      if (n == null || n < 0) return null;
      nums.add(n);
    }
    return switch (nums.length) {
      1 => nums[0] * 60,
      2 => nums[0] * 60 + nums[1],
      _ => nums[0] * 3600 + nums[1] * 60 + nums[2],
    };
  }
  // "30", "30 min", "1h 20m", "1.5 hours", "45 sec": a bare number is
  // minutes.
  final re = RegExp(r'(\d+(?:\.\d+)?)\s*([a-z]*)');
  final matches = re.allMatches(t).toList();
  if (matches.isEmpty) return null;
  // Nothing but numbers, units and spaces.
  if (t.replaceAll(re, '').replaceAll(RegExp(r'[\s&and]'), '').isNotEmpty) {
    return null;
  }
  var seconds = 0.0;
  for (final m in matches) {
    final n = double.parse(m.group(1)!);
    final u = m.group(2)!;
    final mult = switch (u) {
      '' || 'm' || 'min' || 'mins' || 'minute' || 'minutes' => 60,
      'h' || 'hr' || 'hrs' || 'hour' || 'hours' => 3600,
      's' || 'sec' || 'secs' || 'second' || 'seconds' => 1,
      _ => -1,
    };
    if (mult < 0) return null;
    seconds += n * mult;
  }
  return seconds.round();
}

/// The number in "3.1", "3,1", "3.1 mi", "about 5 km": the first one, or
/// null if there is none.
double? parseLooseNumber(String text) {
  final m = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(text);
  return m == null ? null : double.tryParse(m.group(0)!.replaceAll(',', '.'));
}

/// "1.2", "12": numbers without a pointless ".0", at most 2 decimals.
String formatNumber(double v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  final s = v.toStringAsFixed(2);
  return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
}

/// [unit] for exactly one: "glasses" → "glass", "pages" → "page".
String unitFor(double amount, String unit) {
  if (amount != 1 || unit.length < 3) return unit;
  for (final end in ['sses', 'ches', 'shes', 'xes']) {
    if (unit.endsWith(end)) return unit.substring(0, unit.length - 2);
  }
  if (unit.endsWith('s') && !unit.endsWith('ss')) {
    return unit.substring(0, unit.length - 1);
  }
  return unit;
}

/// A value as shown: "1.2 mi", "32:10", "350 kcal", "Atomic Habits".
String formatMeasure(Measure m, Object? v) {
  if (v == null) return '';
  if (m.type == MeasureType.text) return v.toString();
  final n = (v as num).toDouble();
  if (m.type == MeasureType.duration) return formatDuration(n);
  return m.unit.isEmpty ? formatNumber(n) : '${formatNumber(n)} ${m.unit}';
}

/// Workout maths: the first distance and time fields of a habit.
class Pace {
  Pace._(this.distance, this.time);

  final Measure distance;
  final Measure time;

  /// Null unless the habit logs both a distance and a time.
  static Pace? of(List<Measure> measures) {
    Measure? d, t;
    for (final m in measures) {
      if (m.type == MeasureType.distance) d ??= m;
      if (m.type == MeasureType.duration) t ??= m;
    }
    return d == null || t == null ? null : Pace._(d, t);
  }

  String get unit => distance.unit.isEmpty ? 'mi' : distance.unit;

  /// Seconds per distance unit.
  double? secondsPer(HabitEntry e) {
    final dist = e.number(distance.id), secs = e.number(time.id);
    if (dist == null || secs == null || dist <= 0 || secs <= 0) return null;
    return secs / dist;
  }

  /// Distance units per hour.
  double? speed(HabitEntry e) {
    final p = secondsPer(e);
    return p == null ? null : 3600 / p;
  }

  String format(double secondsPer) => '${formatDuration(secondsPer)} /$unit';
  String formatSpeed(double s) =>
      '${s.toStringAsFixed(1)} ${unit == 'km' ? 'km/h' : 'mph'}';
}

/// Summary of one numeric field over some entries.
class MeasureSummary {
  const MeasureSummary({
    required this.total,
    required this.best,
    required this.average,
    required this.count,
  });
  final double total;
  final double best;
  final double average;
  final int count;
}

MeasureSummary? summarize(Iterable<HabitEntry> entries, Measure m) {
  var total = 0.0, best = -double.infinity;
  var n = 0;
  for (final e in entries) {
    final v = e.number(m.id);
    if (v == null) continue;
    total += v;
    best = math.max(best, v);
    n++;
  }
  if (n == 0) return null;
  return MeasureSummary(total: total, best: best, average: total / n, count: n);
}
