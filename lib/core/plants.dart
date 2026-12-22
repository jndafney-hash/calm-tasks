import 'dart:convert';

/// One entry of the built-in care guide (`assets/plants/guide.json`).
class PlantGuide {
  const PlantGuide({
    required this.key,
    required this.name,
    this.latin = '',
    this.light = '',
    this.waterDays = 7,
    this.waterTip = '',
    this.humidity = '',
    this.temp = '',
    this.pets = '',
    this.level = '',
    this.tips = const [],
    this.about = '',
    this.also = const [],
  });

  final String key;
  final String name;
  final String latin;
  final String light;
  final int waterDays;
  final String waterTip;
  final String humidity;
  final String temp;
  final String pets;
  final String level;
  final List<String> tips;
  final String about;

  /// Other names people search by.
  final List<String> also;

  bool get petSafe => pets.startsWith('safe');

  bool matches(String q) {
    final t = q.trim().toLowerCase();
    if (t.isEmpty) return true;
    return name.toLowerCase().contains(t) ||
        latin.toLowerCase().contains(t) ||
        also.any((a) => a.toLowerCase().contains(t));
  }

  static PlantGuide? fromJson(Object? j) {
    if (j is! Map || j['k'] is! String || j['name'] is! String) return null;
    List<String> strs(Object? v) => v is List ? [for (final e in v) '$e'] : [];
    String s(Object? v) => v is String ? v : '';
    return PlantGuide(
      key: j['k'] as String,
      name: j['name'] as String,
      latin: s(j['latin']),
      light: s(j['light']),
      waterDays: (j['water'] as num?)?.toInt().clamp(1, 60) ?? 7,
      waterTip: s(j['waterTip']),
      humidity: s(j['humidity']),
      temp: s(j['temp']),
      pets: s(j['pets']),
      level: s(j['level']),
      tips: strs(j['tips']),
      about: s(j['about']),
      also: strs(j['also']),
    );
  }
}

List<PlantGuide> parseGuide(String raw) {
  try {
    final j = jsonDecode(raw);
    final l = j is Map ? j['plants'] : null;
    return l is List ? [for (final e in l) ?PlantGuide.fromJson(e)] : [];
  } on FormatException {
    return [];
  }
}

/// One of the user's plants.
class Plant {
  const Plant({
    required this.id,
    required this.name,
    this.guideKey,
    this.photo,
    this.waterDays = 7,
    this.watered = const [],
    this.place = '',
    this.notes = '',
    this.added,
  });

  final String id;

  /// What the user calls it ("Kitchen pothos").
  final String name;

  /// Its entry in the care guide, if any.
  final String? guideKey;

  /// Picture file (under `<files>/plant_photos/`).
  final String? photo;
  final int waterDays;

  /// When it was watered, newest first (last 30).
  final List<DateTime> watered;
  final String place;
  final String notes;
  final DateTime? added;

  DateTime? get lastWatered => watered.isEmpty ? null : watered.first;

  /// The day it next needs water (today if it has never been watered).
  DateTime nextWater(DateTime now) {
    final l = lastWatered;
    final today = DateTime(now.year, now.month, now.day);
    if (l == null) return today;
    return DateTime(l.year, l.month, l.day + waterDays);
  }

  /// Days until it needs water: negative = overdue, 0 = today.
  int daysLeft(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return nextWater(now).difference(today).inHours ~/ 24;
  }

  bool thirsty(DateTime now) => daysLeft(now) <= 0;

  /// How full its "water level" is, 1 = just watered, 0 = due.
  double level(DateTime now) {
    final l = lastWatered;
    if (l == null) return 0;
    final spent = now.difference(l).inMinutes / (waterDays * 24 * 60);
    return (1 - spent).clamp(0.0, 1.0);
  }

  Plant copyWith({
    String? name,
    String? guideKey,
    bool clearGuide = false,
    String? photo,
    bool clearPhoto = false,
    int? waterDays,
    List<DateTime>? watered,
    String? place,
    String? notes,
  }) => Plant(
    id: id,
    name: name ?? this.name,
    guideKey: clearGuide ? null : guideKey ?? this.guideKey,
    photo: clearPhoto ? null : photo ?? this.photo,
    waterDays: waterDays ?? this.waterDays,
    watered: watered ?? this.watered,
    place: place ?? this.place,
    notes: notes ?? this.notes,
    added: added,
  );

  Plant wateredAt(DateTime t) => copyWith(
    watered: ([
      t,
      ...watered,
    ]..sort((a, b) => b.compareTo(a))).take(30).toList(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'guide': ?guideKey,
    'photo': ?photo,
    'days': waterDays,
    'watered': [for (final w in watered) w.millisecondsSinceEpoch],
    if (place.isNotEmpty) 'place': place,
    if (notes.isNotEmpty) 'notes': notes,
    if (added != null) 'added': added!.millisecondsSinceEpoch,
  };

  static Plant? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    final w = j['watered'];
    final added = j['added'];
    String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
    return Plant(
      id: j['id'] as String,
      name: j['name'] as String,
      guideKey: s(j['guide']),
      photo: s(j['photo']),
      waterDays: (j['days'] as num?)?.toInt().clamp(1, 90) ?? 7,
      watered: w is List
          ? [
              for (final e in w)
                if (e is int) DateTime.fromMillisecondsSinceEpoch(e),
            ]
          : const [],
      place: s(j['place']) ?? '',
      notes: s(j['notes']) ?? '',
      added: added is int ? DateTime.fromMillisecondsSinceEpoch(added) : null,
    );
  }
}

List<Plant> parsePlants(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final j = jsonDecode(raw);
    return j is List ? [for (final e in j) ?Plant.fromJson(e)] : [];
  } on FormatException {
    return [];
  }
}

String encodePlants(List<Plant> l) =>
    jsonEncode([for (final p in l) p.toJson()]);

/// Waterings the home screen widget recorded (pref `plants_watered`,
/// id → [ms…]), folded into the plants. Returns null if nothing new.
List<Plant>? mergeWidgetWaterings(List<Plant> plants, String? raw) {
  if (raw == null || raw.isEmpty) return null;
  Map<String, Object?> m;
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return null;
    m = j.cast<String, Object?>();
  } on FormatException {
    return null;
  }
  var changed = false;
  final out = [
    for (final p in plants)
      () {
        final v = m[p.id];
        final times = v is List ? v : (v is int ? [v] : const []);
        var q = p;
        for (final t in times) {
          if (t is! int) continue;
          final at = DateTime.fromMillisecondsSinceEpoch(t);
          if (q.watered.any((w) => w.difference(at).abs().inSeconds < 5)) {
            continue;
          }
          q = q.wateredAt(at);
          changed = true;
        }
        return q;
      }(),
  ];
  return changed ? out : null;
}

/// "Water today", "Water in 3 days", "2 days overdue", "Water tomorrow".
String waterLabel(Plant p, DateTime now) {
  final d = p.daysLeft(now);
  if (p.lastWatered == null) return 'Water today';
  return switch (d) {
    < -1 => '${-d} days overdue',
    -1 => '1 day overdue',
    0 => 'Water today',
    1 => 'Water tomorrow',
    _ => 'Water in $d days',
  };
}

/// Plants in the order they need water (most overdue first).
List<Plant> byThirst(List<Plant> l, DateTime now) =>
    [...l]..sort((a, b) => a.daysLeft(now).compareTo(b.daysLeft(now)));
