import 'dart:convert';

/// A saved address for the appointment Where pills ("Home", "Work",
/// "Mom's"). Stored as JSON in pref `saved_places`.
class SavedPlace {
  const SavedPlace({
    required this.id,
    required this.name,
    this.address = '',
    this.icon = 'place',
    this.color = 0xFFE07B5F,
  });

  /// `home` and `work` are always there (they can be renamed and get an
  /// address, not deleted); others get a time-based id.
  final String id;
  final String name;
  final String address;

  /// Key into the app's place icon set.
  final String icon;
  final int color;

  bool get builtIn => id == 'home' || id == 'work';
  bool get hasAddress => address.trim().isNotEmpty;

  SavedPlace copyWith({
    String? name,
    String? address,
    String? icon,
    int? color,
  }) => SavedPlace(
    id: id,
    name: name ?? this.name,
    address: address ?? this.address,
    icon: icon ?? this.icon,
    color: color ?? this.color,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    if (address.isNotEmpty) 'a': address,
    'i': icon,
    'c': color,
  };

  static SavedPlace? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['n'];
    if (id is! String || name is! String || id.isEmpty) return null;
    return SavedPlace(
      id: id,
      name: name,
      address: j['a'] is String ? j['a'] as String : '',
      icon: j['i'] is String ? j['i'] as String : 'place',
      color: j['c'] is int ? j['c'] as int : 0xFFE07B5F,
    );
  }
}

const defaultPlaces = [
  SavedPlace(id: 'home', name: 'Home', icon: 'home', color: 0xFF4A7FC1),
  SavedPlace(id: 'work', name: 'Work', icon: 'work', color: 0xFF8A6CC8),
];

/// Saved places from [raw] (pref text); Home and Work always first.
List<SavedPlace> parsePlaces(String? raw) {
  final list = <SavedPlace>[];
  try {
    final j = raw == null || raw.isEmpty ? const [] : jsonDecode(raw);
    for (final e in j as List) {
      final p = SavedPlace.fromJson(e);
      if (p != null && list.every((x) => x.id != p.id)) list.add(p);
    }
  } on Object {
    // Broken text: start from the defaults.
  }
  return [
    for (final d in defaultPlaces)
      list.firstWhere((p) => p.id == d.id, orElse: () => d),
    for (final p in list)
      if (!p.builtIn) p,
  ];
}

String encodePlaces(List<SavedPlace> places) =>
    jsonEncode([for (final p in places) p.toJson()]);
