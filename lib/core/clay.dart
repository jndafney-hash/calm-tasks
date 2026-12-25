/// The Clay page (build 251): what a clay hobby keeps track of, in two
/// modes. Molding (polymer clay): pieces, a bake timer, the clay stash,
/// color recipes, molds and cutters. Pottery (wheel): pieces, wheel
/// skills, classes and glazes. Stored as one JSON pref `clay.<listId>`.
library;

import 'clay_catalog.dart';

export 'clay_catalog.dart';

const moldingStages = ['Idea', 'Shaped', 'Baking', 'Sanding', 'Glazed'];
const potteryStages = ['Thrown', 'Drying', 'Bisque', 'Glazed', 'Fired'];

class ClayPiece {
  const ClayPiece({
    required this.id,
    required this.name,
    this.emoji = '🧩',
    this.stage = 0,
    this.pottery = false,
    this.colors = const [],
    this.started,
    this.steps = const [],
    this.log = const [],
  });
  final String id;
  final String name;
  final String emoji;
  final int stage;

  /// A wheel piece (pottery stages) or a polymer one.
  final bool pottery;

  /// Clay Library keys ([ClayStock.key]) this piece needs.
  final List<String> colors;

  /// When it was added (build 353; older pieces don't know).
  final DateTime? started;

  /// The piece page's checklist (build 353).
  final List<ClayStep> steps;

  /// What happened to it, oldest first (build 353): stage moves, steps.
  final List<ClayLogEntry> log;

  List<String> get stages => pottery ? potteryStages : moldingStages;

  /// How far along it is, 0 (just started) to 1 (finished).
  double get progress => stages.length < 2
      ? 1
      : stage.clamp(0, stages.length - 1) / (stages.length - 1);
  String get stageLabel => stages[stage.clamp(0, stages.length - 1)];
  bool get finished => stage >= stages.length - 1;

  ClayPiece copyWith({
    String? name,
    String? emoji,
    int? stage,
    List<String>? colors,
    List<ClayStep>? steps,
    List<ClayLogEntry>? log,
  }) => ClayPiece(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    stage: stage ?? this.stage,
    pottery: pottery,
    colors: colors ?? this.colors,
    started: started,
    steps: steps ?? this.steps,
    log: log ?? this.log,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'n': name,
    'e': emoji,
    's': stage,
    if (pottery) 'p': true,
    if (colors.isNotEmpty) 'k': colors,
    if (started != null) 'st': started!.millisecondsSinceEpoch,
    if (steps.isNotEmpty) 'sp': [for (final x in steps) x.toJson()],
    if (log.isNotEmpty) 'lg': [for (final x in log) x.toJson()],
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
      colors: [
        if (j['k'] is List)
          for (final k in j['k'] as List)
            if (k is String) k,
      ],
      started: j['st'] is num
          ? DateTime.fromMillisecondsSinceEpoch((j['st'] as num).toInt())
          : null,
      steps: [
        if (j['sp'] is List)
          for (final x in j['sp'] as List) ?ClayStep.fromJson(x),
      ],
      log: [
        if (j['lg'] is List)
          for (final x in j['lg'] as List) ?ClayLogEntry.fromJson(x),
      ],
    );
  }
}

/// One line of a piece's checklist ("Sand the edges").
class ClayStep {
  const ClayStep(this.text, {this.done = false});
  final String text;
  final bool done;

  Map<String, Object?> toJson() => {'t': text, if (done) 'd': true};

  static ClayStep? fromJson(Object? j) => j is Map && j['t'] is String
      ? ClayStep(j['t'] as String, done: j['d'] == true)
      : null;
}

/// One line of a piece's log ("Moved to Baking").
class ClayLogEntry {
  const ClayLogEntry(this.at, this.text);
  final DateTime at;
  final String text;

  Map<String, Object?> toJson() => {'a': at.millisecondsSinceEpoch, 't': text};

  static ClayLogEntry? fromJson(Object? j) =>
      j is Map && j['a'] is num && j['t'] is String
      ? ClayLogEntry(
          DateTime.fromMillisecondsSinceEpoch((j['a'] as num).toInt()),
          j['t'] as String,
        )
      : null;
}

/// The Mat board's columns (build 353): a label and the stages it holds.
List<(String, List<int>)> boardColumns({required bool pottery}) => pottery
    ? const [
        ('THROW', [0, 1]),
        ('BISQUE', [2]),
        ('GLAZE', [3]),
        ('DONE', [4]),
      ]
    : const [
        ('SHAPE', [0, 1]),
        ('BAKE', [2]),
        ('FINISH', [3]),
        ('DONE', [4]),
      ];

/// Which board column [p] sits in.
int boardColumnOf(ClayPiece p) {
  final cols = boardColumns(pottery: p.pottery);
  for (final (i, (_, stages)) in cols.indexed) {
    if (stages.contains(p.stage)) return i;
  }
  return cols.length - 1;
}

/// A piece's stage color: pink while shaping/throwing, orange in the
/// oven or kiln, blue while finishing, green when done.
int stageColorOf(ClayPiece p) =>
    const [0xFFFF9FBE, 0xFFFFB347, 0xFF7FB8FF, 0xFF39C48A][boardColumnOf(p)];

/// [d] with piece [id] moved to [stage], logged at [now].
ClayData movePiece(ClayData d, String id, int stage, DateTime now) =>
    d.copyWith(
      pieces: [
        for (final p in d.pieces)
          if (p.id != id || p.stage == stage)
            p
          else
            p.copyWith(
              stage: stage.clamp(0, p.stages.length - 1),
              log: [
                ...p.log,
                ClayLogEntry(
                  now,
                  'Moved to ${p.stages[stage.clamp(0, p.stages.length - 1)]}',
                ),
              ],
            ),
      ],
    );

/// [d] with piece [id] changed by [f].
ClayData updatePiece(ClayData d, String id, ClayPiece Function(ClayPiece) f) =>
    d.copyWith(pieces: [for (final p in d.pieces) p.id == id ? f(p) : p]);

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

/// One color in the Clay Library: from the catalog or one you added,
/// with how many blocks you have.
class ClayStock {
  const ClayStock({
    required this.brand,
    required this.line,
    required this.name,
    required this.color,
    this.finish = ClayFinish.solid,
    this.count = 0,
    this.low = false,
    this.wish = false,
    this.custom = false,
  });
  final String brand;
  final String line;
  final String name;
  final int color;
  final ClayFinish finish;

  /// Blocks you have.
  final int count;
  final bool low;

  /// On your wishlist (want to try it).
  final bool wish;

  /// Added by you (not in the catalog).
  final bool custom;

  String get key => clayKey(brand, line, name);

  ColorStatus get status => count <= 0
      ? ColorStatus.out
      : low
      ? ColorStatus.low
      : ColorStatus.have;

  ClayStock copyWith({int? count, bool? low, bool? wish}) => ClayStock(
    brand: brand,
    line: line,
    name: name,
    color: color,
    finish: finish,
    count: count ?? this.count,
    low: low ?? this.low,
    wish: wish ?? this.wish,
    custom: custom,
  );

  Map<String, Object?> toJson() => {
    'b': brand,
    'l': line,
    'n': name,
    'c': color,
    if (finish != ClayFinish.solid) 'f': finish.name,
    if (count != 0) 'k': count,
    if (low) 'lo': true,
    if (wish) 'w': true,
    if (custom) 'cu': true,
  };

  static ClayStock? fromJson(Object? j) {
    if (j is! Map || j['b'] is! String || j['l'] is! String) return null;
    if (j['n'] is! String) return null;
    return ClayStock(
      brand: j['b'] as String,
      line: j['l'] as String,
      name: j['n'] as String,
      color: (j['c'] as num?)?.toInt() ?? 0xFFC9A0DC,
      finish:
          ClayFinish.values.where((f) => f.name == j['f']).firstOrNull ??
          ClayFinish.solid,
      count: (j['k'] as num?)?.toInt() ?? 0,
      low: j['lo'] == true,
      wish: j['w'] == true,
      custom: j['cu'] == true,
    );
  }
}

enum ColorStatus { have, low, out }

String clayKey(String brand, String line, String name) => '$brand|$line|$name';

/// Where the old Clay stash's colors go.
const myClayBrand = 'My clay';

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
    this.library = const [],
    this.primary = 'Sculpey',
    this.extraLines = const {},
  });

  /// The Clay Library: colors you have, are low on or want.
  final List<ClayStock> library;

  /// Your main brand: opens first in the Library and the picker.
  final String primary;

  /// Brands and lines you added (brand → lines).
  final Map<String, List<String>> extraLines;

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
    List<ClayStock>? library,
    String? primary,
    Map<String, List<String>>? extraLines,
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
    library: library ?? this.library,
    primary: primary ?? this.primary,
    extraLines: extraLines ?? this.extraLines,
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
    'lib': [for (final c in library) c.toJson()],
    'primary': primary,
    if (extraLines.isNotEmpty) 'xl': extraLines,
  };

  static List<T> _list<T>(Object? j, T? Function(Object?) f) => [
    if (j is List)
      for (final e in j) ?f(e),
  ];

  static ClayData fromJson(Object? j) {
    if (j is! Map) return const ClayData();
    final skills = j['skills'];
    final stash = _list(j['stash'], ClayColor.fromJson);
    final xl = j['xl'];
    return ClayData(
      library: j['lib'] is List
          ? _list(j['lib'], ClayStock.fromJson)
          // Before the Library: the stash's colors, one block each.
          : [
              for (final c in stash)
                ClayStock(
                  brand: myClayBrand,
                  line: 'Colors',
                  name: c.name,
                  color: c.color,
                  count: 1,
                  low: c.low,
                  custom: true,
                ),
            ],
      primary: j['primary'] is String ? j['primary'] as String : 'Sculpey',
      extraLines: {
        if (xl is Map)
          for (final e in xl.entries)
            if (e.key is String && e.value is List)
              e.key as String: [
                for (final l in e.value as List)
                  if (l is String) l,
              ],
      },
      pieces: _list(j['pieces'], ClayPiece.fromJson),
      stash: stash,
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

// ── Clay Library ──────────────────────────────────────────────────────

/// Brands to offer: your primary first, then the catalog's, then yours.
List<String> clayBrands(ClayData d) {
  final out = <String>[d.primary];
  void add(String b) {
    if (b.isNotEmpty && !out.contains(b)) out.add(b);
  }

  clayCatalog.keys.forEach(add);
  d.extraLines.keys.forEach(add);
  for (final s in d.library) {
    add(s.brand);
  }
  return out;
}

/// A brand's lines: the catalog's, then ones you added.
List<String> clayLines(ClayData d, String brand) {
  final out = <String>[...?clayCatalog[brand]?.keys];
  void add(String l) {
    if (!out.contains(l)) out.add(l);
  }

  d.extraLines[brand]?.forEach(add);
  for (final s in d.library) {
    if (s.brand == brand) add(s.line);
  }
  return out;
}

/// Every color in a line (catalog + yours), with what you have.
List<ClayStock> lineColors(ClayData d, String brand, String line) {
  final mine = {
    for (final s in d.library)
      if (s.brand == brand && s.line == line) s.name: s,
  };
  final out = <ClayStock>[];
  for (final c in clayCatalog[brand]?[line] ?? const <CatalogColor>[]) {
    out.add(
      mine.remove(c.name) ??
          ClayStock(
            brand: brand,
            line: line,
            name: c.name,
            color: c.color,
            finish: c.finish,
          ),
    );
  }
  return [...out, ...mine.values];
}

/// A color by its key: yours, else the catalog's (none owned).
ClayStock? clayColor(ClayData d, String key) {
  for (final s in d.library) {
    if (s.key == key) return s;
  }
  final p = key.split('|');
  if (p.length != 3) return null;
  for (final c in clayCatalog[p[0]]?[p[1]] ?? const <CatalogColor>[]) {
    if (c.name == p[2]) {
      return ClayStock(
        brand: p[0],
        line: p[1],
        name: c.name,
        color: c.color,
        finish: c.finish,
      );
    }
  }
  return null;
}

/// Saves [s] into the Library (replacing the same color). A catalog
/// color you no longer have or want is dropped.
ClayData putStock(ClayData d, ClayStock s) {
  final keep = s.custom || s.count > 0 || s.low || s.wish;
  final lib = [
    for (final x in d.library)
      if (x.key != s.key) x,
  ];
  final at = d.library.indexWhere((x) => x.key == s.key);
  if (keep) lib.insert(at < 0 ? lib.length : at, s);
  return d.copyWith(library: lib);
}

/// (blocks, colors you have, running low) for a brand, a line or all.
({int blocks, int colors, int low}) librarySummary(
  ClayData d, {
  String? brand,
  String? line,
}) {
  var blocks = 0, colors = 0, low = 0;
  for (final s in d.library) {
    if (brand != null && s.brand != brand) continue;
    if (line != null && s.line != line) continue;
    if (s.count > 0) {
      blocks += s.count;
      colors++;
    }
    if (s.status == ColorStatus.low) low++;
  }
  return (blocks: blocks, colors: colors, low: low);
}

/// Colors running low (or out but still wanted on a piece) by name.
List<String> lowClay(ClayData d) => [
  for (final s in d.library)
    if (s.status == ColorStatus.low) s.name,
];
