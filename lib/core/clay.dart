/// The Clay page (build 251): what a clay hobby keeps track of, in two
/// modes. Molding (polymer clay): pieces, a bake timer, the clay stash,
/// color recipes, molds and cutters. Pottery (wheel): pieces, wheel
/// skills, classes and glazes. Stored as one JSON pref `clay.<listId>`.
library;

const moldingStages = ['Idea', 'Shaped', 'Baking', 'Sanding', 'Glazed'];
const potteryStages = ['Thrown', 'Drying', 'Bisque', 'Glazed', 'Fired'];

class ClayPiece {
  const ClayPiece({
    required this.id,
    required this.name,
    this.emoji = '🧩',
    this.stage = 0,
    this.pottery = false,
  });
  final String id;
  final String name;
  final String emoji;
  final int stage;

  /// A wheel piece (pottery stages) or a polymer one.
  final bool pottery;

  List<String> get stages => pottery ? potteryStages : moldingStages;
  String get stageLabel => stages[stage.clamp(0, stages.length - 1)];
  bool get finished => stage >= stages.length - 1;

  ClayPiece copyWith({String? name, String? emoji, int? stage}) => ClayPiece(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    stage: stage ?? this.stage,
    pottery: pottery,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'e': emoji,
    's': stage,
    if (pottery) 'p': true,
  };

  static ClayPiece? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], n = j['n'];
    if (id is! String || n is! String) return null;
    return ClayPiece(
      id: id,
      name: n,
      emoji: j['e'] is String ? j['e'] as String : '🧩',
      stage: (j['s'] as num?)?.toInt() ?? 0,
      pottery: j['p'] == true,
    );
  }
}

/// A clay color in the stash (or a glaze, with [note]).
class ClayColor {
  const ClayColor(this.name, this.color, {this.low = false, this.note = ''});
  final String name;
  final int color;
  final bool low;
  final String note;

  ClayColor copyWith({bool? low, String? note}) =>
      ClayColor(name, color, low: low ?? this.low, note: note ?? this.note);

  Map<String, Object?> toJson() => {
    'n': name,
    'c': color,
    if (low) 'l': true,
    if (note.isNotEmpty) 't': note,
  };

  static ClayColor? fromJson(Object? j) {
    if (j is! Map || j['n'] is! String) return null;
    return ClayColor(
      j['n'] as String,
      (j['c'] as num?)?.toInt() ?? 0xFFB07CD6,
      low: j['l'] == true,
      note: j['t'] is String ? j['t'] as String : '',
    );
  }
}

/// "2 Mustard + 1 Mint = Sage".
class ColorRecipe {
  const ColorRecipe(this.mix, this.result);
  final String mix;
  final String result;

  Map<String, Object?> toJson() => {'m': mix, 'r': result};

  static ColorRecipe? fromJson(Object? j) =>
      j is Map && j['m'] is String && j['r'] is String
      ? ColorRecipe(j['m'] as String, j['r'] as String)
      : null;
}

class ClayClass {
  const ClayClass(this.title, this.when, {this.note = ''});
  final String title;
  final DateTime when;
  final String note;

  Map<String, Object?> toJson() => {
    't': title,
    'w': when.millisecondsSinceEpoch,
    if (note.isNotEmpty) 'n': note,
  };

  static ClayClass? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String || j['w'] is! num) return null;
    return ClayClass(
      j['t'] as String,
      DateTime.fromMillisecondsSinceEpoch((j['w'] as num).toInt()),
      note: j['n'] is String ? j['n'] as String : '',
    );
  }
}

/// A running (or paused) bake.
class BakeTimer {
  const BakeTimer({
    required this.label,
    required this.total,
    this.endsAt,
    this.left,
  });
  final String label;
  final Duration total;

  /// Running: when it rings. Paused: null, with [left].
  final DateTime? endsAt;
  final Duration? left;

  bool get running => endsAt != null;

  Duration remaining(DateTime now) {
    final e = endsAt;
    if (e == null) return left ?? total;
    final r = e.difference(now);
    return r.isNegative ? Duration.zero : r;
  }

  BakeTimer pause(DateTime now) =>
      BakeTimer(label: label, total: total, left: remaining(now));

  BakeTimer resume(DateTime now) =>
      BakeTimer(label: label, total: total, endsAt: now.add(left ?? total));

  BakeTimer plus(Duration d, DateTime now) => running
      ? BakeTimer(label: label, total: total + d, endsAt: endsAt!.add(d))
      : BakeTimer(label: label, total: total + d, left: remaining(now) + d);

  Map<String, Object?> toJson() => {
    'l': label,
    't': total.inSeconds,
    if (endsAt != null) 'e': endsAt!.millisecondsSinceEpoch,
    if (left != null) 'r': left!.inSeconds,
  };

  static BakeTimer? fromJson(Object? j) {
    if (j is! Map || j['t'] is! num) return null;
    return BakeTimer(
      label: j['l'] is String ? j['l'] as String : '',
      total: Duration(seconds: (j['t'] as num).toInt()),
      endsAt: j['e'] is num
          ? DateTime.fromMillisecondsSinceEpoch((j['e'] as num).toInt())
          : null,
      left: j['r'] is num ? Duration(seconds: (j['r'] as num).toInt()) : null,
    );
  }
}

/// Polymer clay bakes about 15 minutes per quarter inch of thickness.
Duration bakeTimeFor(double quarterInches) =>
    Duration(minutes: (15 * quarterInches.clamp(1, 8)).round());

/// Skill bars fill with practice: 20 logged sessions = full.
const skillFull = 20;

String skillLabel(int practice) => switch (practice) {
  0 => 'Not yet',
  < 4 => 'New',
  < 10 => 'Getting there',
  < skillFull => 'Solid',
  _ => 'Got it',
};

const defaultSkills = ['Centering', 'Pulling walls', 'Trimming', 'Handles'];

class ClayData {
  const ClayData({
    this.pieces = const [],
    this.stash = const [],
    this.recipes = const [],
    this.molds = const [],
    this.skills = const {},
    this.classes = const [],
    this.glazes = const [],
    this.bake,
    this.brand = 'Sculpey · 275°F',
  });

  final List<ClayPiece> pieces;
  final List<ClayColor> stash;
  final List<ColorRecipe> recipes;
  final List<String> molds;

  /// Wheel skill → sessions practiced.
  final Map<String, int> skills;
  final List<ClayClass> classes;
  final List<ClayColor> glazes;
  final BakeTimer? bake;
  final String brand;

  List<ClayPiece> piecesFor({required bool pottery}) => [
    for (final p in pieces)
      if (p.pottery == pottery) p,
  ];

  /// Skills to show: the defaults, then any you added.
  List<String> get skillNames => [
    ...defaultSkills,
    for (final s in skills.keys)
      if (!defaultSkills.contains(s)) s,
  ];

  List<ClayClass> upcoming(DateTime now) => [
    for (final c in classes)
      if (!c.when.isBefore(now.subtract(const Duration(hours: 3)))) c,
  ]..sort((a, b) => a.when.compareTo(b.when));

  ClayData copyWith({
    List<ClayPiece>? pieces,
    List<ClayColor>? stash,
    List<ColorRecipe>? recipes,
    List<String>? molds,
    Map<String, int>? skills,
    List<ClayClass>? classes,
    List<ClayColor>? glazes,
    BakeTimer? Function()? bake,
    String? brand,
  }) => ClayData(
    pieces: pieces ?? this.pieces,
    stash: stash ?? this.stash,
    recipes: recipes ?? this.recipes,
    molds: molds ?? this.molds,
    skills: skills ?? this.skills,
    classes: classes ?? this.classes,
    glazes: glazes ?? this.glazes,
    bake: bake == null ? this.bake : bake(),
    brand: brand ?? this.brand,
  );

  Map<String, Object?> toJson() => {
    'pieces': [for (final p in pieces) p.toJson()],
    'stash': [for (final c in stash) c.toJson()],
    'recipes': [for (final r in recipes) r.toJson()],
    'molds': molds,
    'skills': skills,
    'classes': [for (final c in classes) c.toJson()],
    'glazes': [for (final g in glazes) g.toJson()],
    if (bake != null) 'bake': bake!.toJson(),
    'brand': brand,
  };

  static List<T> _list<T>(Object? j, T? Function(Object?) f) => [
    if (j is List)
      for (final e in j) ?f(e),
  ];

  static ClayData fromJson(Object? j) {
    if (j is! Map) return const ClayData();
    final skills = j['skills'];
    return ClayData(
      pieces: _list(j['pieces'], ClayPiece.fromJson),
      stash: _list(j['stash'], ClayColor.fromJson),
      recipes: _list(j['recipes'], ColorRecipe.fromJson),
      molds: _list(j['molds'], (e) => e is String ? e : null),
      skills: {
        if (skills is Map)
          for (final e in skills.entries)
            if (e.key is String && e.value is num)
              e.key as String: (e.value as num).toInt(),
      },
      classes: _list(j['classes'], ClayClass.fromJson),
      glazes: _list(j['glazes'], ClayColor.fromJson),
      bake: BakeTimer.fromJson(j['bake']),
      brand: j['brand'] is String ? j['brand'] as String : 'Sculpey · 275°F',
    );
  }
}
