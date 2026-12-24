/// Hobby kits (build 261): pages built from a few kinds of cards, so the
/// 3D printing and Plants pages (and later ones) share one engine. Each
/// kit has two modes; each mode is a list of cards. Stored as one JSON
/// pref `kit.<listId>`: card id → items. Pure Dart.
library;

enum CardKind {
  /// Things moving through stages (print queue, terrariums).
  stages,

  /// Repeating care: "every N days", tap when done (care, maintenance).
  reminders,

  /// Things with an amount that runs low (filament grams).
  amounts,

  /// Tags; hold one to mark it low (plants & critters, supplies).
  chips,

  /// Label → value lines (print settings, fails & fixes, light spots).
  pairs,

  /// Saved links (model links).
  links,

  /// Colored bands, top to bottom (a terrarium's layers).
  layers,
}

class KitCard {
  const KitCard(
    this.id,
    this.title,
    this.kind, {
    this.add = 'Add',
    this.hint = '',
    this.stages = const [],
    this.unit = '',
    this.lowBelow = 0,
    this.everyDays = 7,
    this.valueHint = '',
  });
  final String id;
  final String title;
  final CardKind kind;
  final String add;
  final String hint;
  final List<String> stages;

  /// Amounts: "g"; low when at or below [lowBelow].
  final String unit;
  final double lowBelow;

  /// Reminders: the default repeat.
  final int everyDays;

  /// Pairs: what the value looks like.
  final String valueHint;
}

class KitMode {
  const KitMode(this.label, this.cards);
  final String label;
  final List<KitCard> cards;
}

class HobbyKit {
  const HobbyKit(this.id, this.modes);
  final String id;
  final List<KitMode> modes;
}

class KitItem {
  const KitItem({
    required this.id,
    required this.name,
    this.stage = 0,
    this.value = '',
    this.amount = 0,
    this.every = 0,
    this.lastDone,
    this.color = 0,
    this.low = false,
  });
  final String id;
  final String name;
  final int stage;
  final String value;
  final double amount;
  final int every;
  final DateTime? lastDone;
  final int color;
  final bool low;

  KitItem copyWith({
    String? name,
    int? stage,
    String? value,
    double? amount,
    int? every,
    DateTime? lastDone,
    int? color,
    bool? low,
  }) => KitItem(
    id: id,
    name: name ?? this.name,
    stage: stage ?? this.stage,
    value: value ?? this.value,
    amount: amount ?? this.amount,
    every: every ?? this.every,
    lastDone: lastDone ?? this.lastDone,
    color: color ?? this.color,
    low: low ?? this.low,
  );

  /// Days until due (0 = today, negative = late). Never done = due today.
  int dueIn(DateTime now) {
    if (lastDone == null || every <= 0) return 0;
    final d0 = DateTime(lastDone!.year, lastDone!.month, lastDone!.day);
    final today = DateTime(now.year, now.month, now.day);
    return d0.add(Duration(days: every)).difference(today).inDays;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    if (stage != 0) 's': stage,
    if (value.isNotEmpty) 'v': value,
    if (amount != 0) 'q': amount,
    if (every != 0) 'e': every,
    if (lastDone != null) 'd': lastDone!.toIso8601String(),
    if (color != 0) 'c': color,
    if (low) 'l': true,
  };

  static KitItem? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['n'] is! String) return null;
    return KitItem(
      id: j['id'] as String,
      name: j['n'] as String,
      stage: (j['s'] as num?)?.toInt() ?? 0,
      value: j['v'] is String ? j['v'] as String : '',
      amount: (j['q'] as num?)?.toDouble() ?? 0,
      every: (j['e'] as num?)?.toInt() ?? 0,
      lastDone: DateTime.tryParse('${j['d']}'),
      color: (j['c'] as num?)?.toInt() ?? 0,
      low: j['l'] == true,
    );
  }
}

/// A kit's saved items, card by card.
class KitData {
  const KitData([this.cards = const {}]);
  final Map<String, List<KitItem>> cards;

  List<KitItem> of(String card) => cards[card] ?? const [];

  KitData put(String card, List<KitItem> items) =>
      KitData({...cards, card: items});

  KitData upsert(String card, KitItem item) {
    final l = of(card);
    return put(
      card,
      l.any((x) => x.id == item.id)
          ? [for (final x in l) x.id == item.id ? item : x]
          : [...l, item],
    );
  }

  KitData remove(String card, String id) => put(card, [
    for (final x in of(card))
      if (x.id != id) x,
  ]);

  /// Reminders due today or late, across every card (Today card line).
  List<KitItem> dueNow(HobbyKit kit, DateTime now) => [
    for (final m in kit.modes)
      for (final c in m.cards)
        if (c.kind == CardKind.reminders)
          for (final i in of(c.id))
            if (i.dueIn(now) <= 0) i,
  ];

  Map<String, Object?> toJson() => {
    for (final e in cards.entries)
      if (e.value.isNotEmpty) e.key: [for (final i in e.value) i.toJson()],
  };

  static KitData fromJson(Object? j) {
    if (j is! Map) return const KitData();
    return KitData({
      for (final e in j.entries)
        if (e.value is List)
          '${e.key}': [for (final x in e.value as List) ?KitItem.fromJson(x)],
    });
  }
}

// ----------------------------------------------------------------- kits

const printingKit = HobbyKit('printer', [
  KitMode('🧩 Prints', [
    KitCard(
      'queue',
      'Print queue',
      CardKind.stages,
      add: 'Print',
      hint: 'Idea → Sliced → Printing → Cleanup → Done',
      stages: ['Idea', 'Sliced', 'Printing', 'Cleanup', 'Done'],
    ),
    KitCard(
      'filament',
      'Filament',
      CardKind.amounts,
      add: 'Spool',
      hint: 'Grams left; low at 150 g',
      unit: 'g',
      lowBelow: 150,
    ),
    KitCard(
      'settings',
      'Print settings',
      CardKind.pairs,
      add: 'Profile',
      valueHint: '215° / 60° · 0.2 mm',
    ),
    KitCard(
      'fixes',
      'Fails & fixes',
      CardKind.pairs,
      add: 'Fail',
      valueHint: 'What fixed it: glue stick, brim…',
    ),
    KitCard('models', 'Model links', CardKind.links, add: 'Link'),
  ]),
  KitMode('🛠️ Printer', [
    KitCard(
      'maintenance',
      'Maintenance',
      CardKind.reminders,
      add: 'Task',
      hint: 'Clean the bed, check belts, swap the nozzle…',
      everyDays: 14,
    ),
    KitCard(
      'specs',
      'My printer',
      CardKind.pairs,
      add: 'Detail',
      valueHint: 'Bambu A1 · 0.4 mm nozzle',
    ),
    KitCard(
      'parts',
      'Spare parts & upgrades',
      CardKind.chips,
      add: 'Part',
      hint: 'Hold one to mark it low',
    ),
  ]),
]);

const plantsKit = HobbyKit('plants', [
  KitMode('🫙 Terrarium', [
    KitCard(
      'terrariums',
      'My terrariums',
      CardKind.stages,
      add: 'Terrarium',
      hint: 'Plan → Layers → Planted → Settling → Thriving',
      stages: ['Plan', 'Layers', 'Planted', 'Settling', 'Thriving'],
    ),
    KitCard(
      'care',
      'Care',
      CardKind.reminders,
      add: 'Care',
      hint: 'Air it out, mist, check for mold…',
      everyDays: 5,
    ),
    KitCard(
      'layers',
      'Layers',
      CardKind.layers,
      add: 'Layer',
      hint: 'Top to bottom',
    ),
    KitCard(
      'critters',
      'Plants & critters',
      CardKind.chips,
      add: 'Add',
      hint: 'Fittonia, cushion moss, springtails…',
    ),
    KitCard(
      'supplies',
      'Supplies',
      CardKind.chips,
      add: 'Supply',
      hint: 'Hold one to mark it low',
    ),
  ]),
  KitMode('🪴 Houseplants', [
    KitCard(
      'watering',
      'Watering',
      CardKind.reminders,
      add: 'Plant',
      hint: 'Tap when you water it',
      everyDays: 7,
    ),
    KitCard(
      'light',
      'Light spots',
      CardKind.pairs,
      add: 'Plant',
      valueHint: 'East window, bright indirect…',
    ),
    KitCard(
      'repot',
      'Repotting & feeding',
      CardKind.reminders,
      add: 'Task',
      everyDays: 30,
    ),
    KitCard(
      'house-supplies',
      'Supplies',
      CardKind.chips,
      add: 'Supply',
      hint: 'Hold one to mark it low',
    ),
  ]),
]);

/// Layer presets for a terrarium (name, color).
const layerPresets = <(String, int)>[
  ('Moss', 0xFF7DB46C),
  ('Soil mix', 0xFF6B4A2F),
  ('Activated charcoal', 0xFF2E2E2E),
  ('Barrier mesh', 0xFFB9A57E),
  ('Drainage · LECA', 0xFF9AA5AE),
  ('Sand', 0xFFE3CF9B),
  ('Pebbles', 0xFFB7B2AA),
];

/// Filament colors to pick from.
const filamentColors = <(String, int)>[
  ('White', 0xFFF2F2F2),
  ('Black', 0xFF262626),
  ('Gray', 0xFF8E9399),
  ('Red', 0xFFD8432F),
  ('Orange', 0xFFE8743B),
  ('Yellow', 0xFFF2C14E),
  ('Green', 0xFF4FB37A),
  ('Teal', 0xFF4FB3A9),
  ('Blue', 0xFF3E7CC9),
  ('Purple', 0xFF8C6FE0),
  ('Pink', 0xFFE987B4),
  ('Brown', 0xFF8A5A3B),
];
