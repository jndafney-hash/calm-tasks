/// The Clay page (build 251): what a clay hobby keeps track of, in two
/// modes. Molding (polymer clay): pieces, a bake timer, the clay stash,
/// color recipes, molds and cutters. Pottery (wheel): pieces, wheel
/// skills, classes and glazes. Stored as one JSON pref `clay.<listId>`.
library;

import 'dart:math' as math;

import 'clay_catalog.dart';
import 'clay_shapes.dart';

export 'clay_catalog.dart';
export 'clay_shapes.dart';
export 'clay_stash.dart';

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
    this.kind = PieceKind.other,
    this.size = '',
    this.basedOn = '',
    this.inspo = const {},
    this.parts = const [],
    this.tools = const [],
    this.blurb = '',
    this.techniques = const [],
    this.finishedLook = const [],
    this.found = const {},
    this.planned = false,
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

  /// Build 355: what kind of piece, how big, who it's of.
  final PieceKind kind;
  final String size;
  final String basedOn;

  /// The model sheet: angle (see [inspoAngles]) → picture path.
  final Map<String, String> inspo;

  /// What it's made of, in build order.
  final List<ClayPart> parts;

  /// Tools it needs (or that are nice to have).
  final List<ClayTool> tools;

  /// Build 359: ✨ "How to make it" from Claude ('' = not asked yet).
  final String blurb;

  /// Techniques to try (✨ plan, or built in for the kind).
  final List<ClayTechnique> techniques;

  /// ✨ A drawing of the finished piece.
  final List<ClayShape> finishedLook;

  /// ✨ Pages with pictures for each inspo angle (links only).
  final Map<String, List<FoundLink>> found;

  /// Whether a ✨ plan filled it in.
  final bool planned;

  /// The piece's picture: the newest step photo, else an inspo picture
  /// (the front first), else null.
  String? get picture {
    for (final s in steps.reversed) {
      if (s.photos.isNotEmpty) return s.photos.last;
    }
    for (final a in inspoAngles(kind)) {
      if (inspo[a] case final p?) return p;
    }
    return inspo.values.firstOrNull;
  }

  /// The step you're on (the first not done), or null when all are.
  int? get currentStep {
    for (final (i, s) in steps.indexed) {
      if (!s.done) return i;
    }
    return null;
  }

  int get stepsDone => steps.where((s) => s.done).length;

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
    Map<String, String>? inspo,
    List<ClayPart>? parts,
    List<ClayTool>? tools,
    PieceKind? kind,
    String? size,
    String? basedOn,
    String? blurb,
    List<ClayTechnique>? techniques,
    List<ClayShape>? finishedLook,
    Map<String, List<FoundLink>>? found,
    bool? planned,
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
    kind: kind ?? this.kind,
    size: size ?? this.size,
    basedOn: basedOn ?? this.basedOn,
    inspo: inspo ?? this.inspo,
    parts: parts ?? this.parts,
    tools: tools ?? this.tools,
    blurb: blurb ?? this.blurb,
    techniques: techniques ?? this.techniques,
    finishedLook: finishedLook ?? this.finishedLook,
    found: found ?? this.found,
    planned: planned ?? this.planned,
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
    if (kind != PieceKind.other) 'kd': kind.name,
    if (size.isNotEmpty) 'sz': size,
    if (basedOn.isNotEmpty) 'bo': basedOn,
    if (inspo.isNotEmpty) 'in': inspo,
    if (parts.isNotEmpty) 'pt': [for (final x in parts) x.toJson()],
    if (tools.isNotEmpty) 'tl': [for (final x in tools) x.toJson()],
    if (blurb.isNotEmpty) 'bl': blurb,
    if (techniques.isNotEmpty) 'tq': [for (final x in techniques) x.toJson()],
    if (finishedLook.isNotEmpty) 'fl': shapesToJson(finishedLook),
    if (found.isNotEmpty)
      'fd': {
        for (final e in found.entries)
          e.key: [for (final l in e.value) l.toJson()],
      },
    if (planned) 'pl': true,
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
      kind:
          PieceKind.values.where((k) => k.name == j['kd']).firstOrNull ??
          PieceKind.other,
      size: j['sz'] is String ? j['sz'] as String : '',
      basedOn: j['bo'] is String ? j['bo'] as String : '',
      inspo: {
        if (j['in'] is Map)
          for (final e in (j['in'] as Map).entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
      parts: [
        if (j['pt'] is List)
          for (final x in j['pt'] as List) ?ClayPart.fromJson(x),
      ],
      tools: [
        if (j['tl'] is List)
          for (final x in j['tl'] as List) ?ClayTool.fromJson(x),
      ],
      blurb: j['bl'] is String ? j['bl'] as String : '',
      techniques: [
        if (j['tq'] is List)
          for (final x in j['tq'] as List) ?ClayTechnique.fromJson(x),
      ],
      finishedLook: shapesFromJson(j['fl']),
      found: {
        if (j['fd'] is Map)
          for (final e in (j['fd'] as Map).entries)
            if (e.key is String && e.value is List)
              e.key as String: [
                for (final l in e.value as List) ?FoundLink.fromJson(l),
              ],
      },
      planned: j['pl'] == true,
    );
  }
}

/// One line of a piece's checklist ("Sand the edges").
class ClayStep {
  const ClayStep(
    this.text, {
    this.done = false,
    this.photos = const [],
    this.tip = '',
    this.roll = const [],
    this.after = const [],
  });
  final String text;
  final bool done;

  /// Photos taken at this step (build 355), oldest first.
  final List<String> photos;

  /// Build 359 (✨ plan): a one-line tip, the parts (indexes into
  /// [ClayPiece.parts]) to roll for it, and a drawing of the piece after.
  final String tip;
  final List<int> roll;
  final List<ClayShape> after;

  ClayStep copyWith({bool? done, List<String>? photos}) => ClayStep(
    text,
    done: done ?? this.done,
    photos: photos ?? this.photos,
    tip: tip,
    roll: roll,
    after: after,
  );

  Map<String, Object?> toJson() => {
    't': text,
    if (done) 'd': true,
    if (photos.isNotEmpty) 'ph': photos,
    if (tip.isNotEmpty) 'tp': tip,
    if (roll.isNotEmpty) 'ro': roll,
    if (after.isNotEmpty) 'af': shapesToJson(after),
  };

  static ClayStep? fromJson(Object? j) => j is Map && j['t'] is String
      ? ClayStep(
          j['t'] as String,
          done: j['d'] == true,
          photos: [
            if (j['ph'] is List)
              for (final p in j['ph'] as List)
                if (p is String) p,
          ],
          tip: j['tp'] is String ? j['tp'] as String : '',
          roll: [
            if (j['ro'] is List)
              for (final r in j['ro'] as List)
                if (r is num) r.toInt(),
          ],
          after: shapesFromJson(j['af']),
        )
      : null;
}

/// A technique to try on a piece ("Skin texture: dab with a toothbrush").
class ClayTechnique {
  const ClayTechnique(this.name, this.how);
  final String name;
  final String how;

  Map<String, Object?> toJson() => {'n': name, 'h': how};

  static ClayTechnique? fromJson(Object? j) =>
      j is Map && j['n'] is String && j['h'] is String
      ? ClayTechnique(j['n'] as String, j['h'] as String)
      : null;
}

/// A page with pictures for an inspo angle (✨ find). Only https links
/// are kept; the app opens them in the browser and never downloads them.
class FoundLink {
  const FoundLink(this.title, this.url);
  final String title;
  final String url;

  Map<String, Object?> toJson() => {'t': title, 'u': url};

  static FoundLink? fromJson(Object? j) =>
      j is Map && j['t'] is String && j['u'] is String
      ? safeLink(j['t'] as String, j['u'] as String)
      : null;
}

/// [url] as a [FoundLink] if it is a plain https web address.
FoundLink? safeLink(String title, String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.scheme != 'https' || u.host.isEmpty) return null;
  if (u.userInfo.isNotEmpty) return null;
  final t = title.trim().isEmpty ? u.host : title.trim();
  return FoundLink(t.length > 80 ? '${t.substring(0, 79)}…' : t, u.toString());
}

/// What kind of piece it is (build 355).
enum PieceKind { worryStone, head, full, other }

String pieceKindLabel(PieceKind k) => switch (k) {
  PieceKind.worryStone => 'Worry stone',
  PieceKind.head => 'Head piece',
  PieceKind.full => 'Full model',
  PieceKind.other => 'Other',
};

String pieceKindEmoji(PieceKind k) => switch (k) {
  PieceKind.worryStone => '🪨',
  PieceKind.head => '🙂',
  PieceKind.full => '🧍',
  PieceKind.other => '✳️',
};

String pieceKindHint(PieceKind k) => switch (k) {
  PieceKind.worryStone => 'flat, thumb dip',
  PieceKind.head => 'just the head/face',
  PieceKind.full => 'with body',
  PieceKind.other => 'you name it',
};

const pieceSizes = ['tiny · charm', 'small · 1–2 in', 'medium', 'large'];

/// The model sheet's angles for each kind of piece.
List<String> inspoAngles(PieceKind k) => switch (k) {
  PieceKind.worryStone => const ['front', 'edge', 'thumb dip', 'back'],
  PieceKind.head => const ['front', '¾ view', 'side', 'back', 'top', 'face'],
  PieceKind.full => const [
    'front',
    '¾ view',
    'side',
    'back',
    'full body',
    'face',
  ],
  PieceKind.other => const ['front', 'side', 'back', 'detail'],
};

/// What to look for at each angle (shown under its slot).
String inspoHint(String angle) => switch (angle) {
  'front' => 'main look',
  '¾ view' => 'depth',
  'side' => 'profile',
  'back' => 'the far side',
  'top' => 'from above',
  'face' => 'eyes, mouth',
  'edge' => 'how thick',
  'thumb dip' => 'where it sits',
  'full body' => 'proportions',
  _ => 'close-up',
};

/// One part of a piece ("Eyes ×2", a ⅛ in oval in White).
class ClayPart {
  const ClayPart(
    this.name, {
    this.count = 1,
    this.shape = '',
    this.size = '',
    this.color = '',
    this.mix = '',
    this.drawing = const [],
  });
  final String name;
  final int count;

  /// What to roll first ("ball", "teardrop", "snake"…).
  final String shape;
  final String size;

  /// A Clay Stash key ([ClayStock.key]), or '' (not picked yet).
  final String color;

  /// The mix you chose for it when you don't have [color]
  /// ("2 Burnt Umber + 1 Ultramarine Blue Hue"), or ''.
  final String mix;

  /// Build 359: ✨ what to roll, drawn as clay ([] = drawn from [shape]).
  final List<ClayShape> drawing;

  ClayPart copyWith({String? color, String? mix}) => ClayPart(
    name,
    count: count,
    shape: shape,
    size: size,
    color: color ?? this.color,
    mix: mix ?? this.mix,
    drawing: drawing,
  );

  Map<String, Object?> toJson() => {
    'n': name,
    if (count != 1) 'c': count,
    if (shape.isNotEmpty) 's': shape,
    if (size.isNotEmpty) 'z': size,
    if (color.isNotEmpty) 'k': color,
    if (mix.isNotEmpty) 'm': mix,
    if (drawing.isNotEmpty) 'dr': shapesToJson(drawing),
  };

  static ClayPart? fromJson(Object? j) => j is Map && j['n'] is String
      ? ClayPart(
          j['n'] as String,
          count: (j['c'] as num?)?.toInt() ?? 1,
          shape: j['s'] is String ? j['s'] as String : '',
          size: j['z'] is String ? j['z'] as String : '',
          color: j['k'] is String ? j['k'] as String : '',
          mix: j['m'] is String ? j['m'] as String : '',
          drawing: shapesFromJson(j['dr']),
        )
      : null;
}

/// A tool a piece uses: needed, or just nice to have.
class ClayTool {
  const ClayTool(this.name, {this.use = '', this.nice = false});
  final String name;
  final String use;
  final bool nice;

  Map<String, Object?> toJson() => {
    'n': name,
    if (use.isNotEmpty) 'u': use,
    if (nice) 'x': true,
  };

  static ClayTool? fromJson(Object? j) => j is Map && j['n'] is String
      ? ClayTool(
          j['n'] as String,
          use: j['u'] is String ? j['u'] as String : '',
          nice: j['x'] == true,
        )
      : null;
}

/// The built-in starting point for a new piece of [kind]: its steps,
/// parts and tools. You can change all of it.
({List<String> steps, List<ClayPart> parts, List<ClayTool> tools})
pieceTemplate(PieceKind kind) => switch (kind) {
  PieceKind.worryStone => (
    steps: const [
      'Condition the clay',
      'Roll a thick oval',
      'Press the thumb dip',
      'Add the design on top',
      'Smooth the edges',
      'Bake',
      'Sand and buff',
    ],
    parts: const [
      ClayPart('Stone', shape: 'thick oval', size: '2 in'),
      ClayPart('Design', shape: 'thin pieces', size: 'small'),
    ],
    tools: const [
      ClayTool('Acrylic roller', use: 'even oval'),
      ClayTool('Sanding pads', use: 'smooth finish'),
      ClayTool('Cornstarch', use: 'no fingerprints', nice: true),
    ],
  ),
  PieceKind.head => (
    steps: const [
      'Condition the clay',
      'Roll the head ball',
      'Shape the face',
      'Add the eyes',
      'Add the mouth',
      'Add the details',
      'Bake',
      'Sand and glaze',
    ],
    parts: const [
      ClayPart('Head', shape: 'ball', size: '¾ in'),
      ClayPart('Eyes', count: 2, shape: 'oval', size: '⅛ in'),
      ClayPart('Mouth', shape: 'snake', size: 'thin'),
      ClayPart('Details', shape: 'small pieces'),
    ],
    tools: const [
      ClayTool('Ball stylus', use: 'eye sockets'),
      ClayTool('Needle tool', use: 'fine lines'),
      ClayTool('Tissue blade', use: 'clean cuts'),
      ClayTool('Gloss glaze', use: 'shiny eyes', nice: true),
    ],
  ),
  PieceKind.full => (
    steps: const [
      'Condition the clay',
      'Make a foil core',
      'Cover the body',
      'Add the legs',
      'Add the arms',
      'Add the head',
      'Add the face',
      'Add the details',
      'Bake',
      'Sand and glaze',
    ],
    parts: const [
      ClayPart('Body', shape: 'egg over foil', size: '1½ in'),
      ClayPart('Head', shape: 'ball', size: '¾ in'),
      ClayPart('Arms', count: 2, shape: 'snake', size: '½ in'),
      ClayPart('Legs', count: 2, shape: 'log', size: '½ in'),
      ClayPart('Eyes', count: 2, shape: 'oval', size: '⅛ in'),
    ],
    tools: const [
      ClayTool('Aluminum foil', use: 'light, strong core'),
      ClayTool('Ball stylus', use: 'eye sockets'),
      ClayTool('Needle tool', use: 'fine lines'),
      ClayTool('Tissue blade', use: 'clean cuts'),
      ClayTool('Liquid clay', use: 'joins hold', nice: true),
    ],
  ),
  PieceKind.other => (
    steps: const ['Condition the clay', 'Shape it', 'Add details', 'Bake'],
    parts: const [ClayPart('Main shape')],
    tools: const [ClayTool('Tissue blade', use: 'clean cuts')],
  ),
};

/// A mix of clay you have that comes close to a color you don't.
class ClayMix {
  const ClayMix(this.parts, this.color, this.match);

  /// Clay Stash key and how many parts of it.
  final List<(String, int)> parts;
  final int color;

  /// How close it gets, 0–100.
  final int match;

  String describe(ClayData d) =>
      [for (final (k, n) in parts) '$n ${clayColor(d, k)?.name ?? k}']
          .join(' + ');
}

/// The closest mix of one or two colors you have (count > 0) to
/// [target], or null if nothing gets within 55%. Mixing is modeled like
/// pigments: a weighted geometric mean of each channel's light.
ClayMix? suggestMix(ClayData d, int target, {String except = ''}) {
  final have = [
    for (final s in d.library)
      if (s.count > 0 && s.key != except) s,
  ];
  if (have.isEmpty) return null;
  final t = _lab(target);
  ClayMix? best;
  var bestE = double.infinity;
  void consider(List<(String, int)> parts, List<int> colors) {
    final c = _blend(colors, [for (final p in parts) p.$2]);
    final e = _deltaE(_lab(c), t);
    if (e < bestE) {
      bestE = e;
      best = ClayMix(parts, c, 0);
    }
  }

  for (final a in have) {
    consider([(a.key, 1)], [a.color]);
  }
  const ratios = [(1, 1), (2, 1), (3, 1), (1, 2), (1, 3)];
  for (var i = 0; i < have.length; i++) {
    for (var j = i + 1; j < have.length; j++) {
      for (final (x, y) in ratios) {
        consider(
          [(have[i].key, x), (have[j].key, y)],
          [have[i].color, have[j].color],
        );
      }
    }
  }
  final b = best;
  if (b == null) return null;
  final match = (100 - bestE * 1.6).round().clamp(0, 100);
  if (match < 55) return null;
  // Bigger share first ("3 Wasabi + 1 Turquoise").
  final parts = [...b.parts]..sort((p, q) => q.$2.compareTo(p.$2));
  return ClayMix(parts, b.color, match);
}

double _lin(int c8) {
  final c = c8 / 255;
  return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4) * 1.0;
}

int _blend(List<int> colors, List<int> weights) {
  final total = weights.fold(0, (a, b) => a + b);
  int ch(int shift) {
    var lg = 0.0;
    for (var i = 0; i < colors.length; i++) {
      final v = math.max(_lin((colors[i] >> shift) & 0xFF), 0.002);
      lg += weights[i] / total * math.log(v);
    }
    final l = math.exp(lg);
    final s = l <= 0.0031308 ? l * 12.92 : 1.055 * math.pow(l, 1 / 2.4) - 0.055;
    return (s * 255).round().clamp(0, 255);
  }

  return 0xFF000000 | ch(16) << 16 | ch(8) << 8 | ch(0);
}

(double, double, double) _lab(int argb) {
  final r = _lin((argb >> 16) & 0xFF),
      g = _lin((argb >> 8) & 0xFF),
      b = _lin(argb & 0xFF);
  final x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
  final y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  final z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
  double f(double v) =>
      v > 0.008856 ? math.pow(v, 1 / 3) * 1.0 : 7.787 * v + 16 / 116;
  return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)));
}

double _deltaE((double, double, double) a, (double, double, double) b) {
  final dl = a.$1 - b.$1, da = a.$2 - b.$2, db = a.$3 - b.$3;
  return math.sqrt(dl * dl + da * da + db * db);
}

/// "Sculpey Premo · Cadmium Red Hue": the name on the package.
String storeName(ClayStock c) {
  if (c.brand == myClayBrand) return c.name;
  final line = c.line.startsWith(c.brand) ? c.line : '${c.brand} ${c.line}';
  return '$line · ${c.name}';
}

/// One line of a piece's log ("Moved to Baking").
class ClayLogEntry {
  const ClayLogEntry(this.at, this.text, {this.photo = ''});
  final DateTime at;
  final String text;

  /// A photo it was about (build 355), or ''.
  final String photo;

  Map<String, Object?> toJson() => {
    'a': at.millisecondsSinceEpoch,
    't': text,
    if (photo.isNotEmpty) 'p': photo,
  };

  static ClayLogEntry? fromJson(Object? j) =>
      j is Map && j['a'] is num && j['t'] is String
      ? ClayLogEntry(
          DateTime.fromMillisecondsSinceEpoch((j['a'] as num).toInt()),
          j['t'] as String,
          photo: j['p'] is String ? j['p'] as String : '',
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
    this.matched = false,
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

  /// Build 361: [color]/[finish] come from your photo of the block
  /// (📷 Match my block), not the brand's chart.
  final bool matched;

  String get key => clayKey(brand, line, name);

  ColorStatus get status => count <= 0
      ? ColorStatus.out
      : low
      ? ColorStatus.low
      : ColorStatus.have;

  ClayStock copyWith({
    int? count,
    bool? low,
    bool? wish,
    int? color,
    ClayFinish? finish,
    bool? matched,
  }) => ClayStock(
    brand: brand,
    line: line,
    name: name,
    color: color ?? this.color,
    finish: finish ?? this.finish,
    count: count ?? this.count,
    low: low ?? this.low,
    wish: wish ?? this.wish,
    custom: custom,
    matched: matched ?? this.matched,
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
    if (matched) 'mt': true,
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
      matched: j['mt'] == true,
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
    this.tools = const {},
    this.barcodes = const {},
  });

  /// Build 361: packet barcodes you scanned → the color's key.
  final Map<String, String> barcodes;

  /// Tools you own (build 355), remembered for every piece.
  final Set<String> tools;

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
    Set<String>? tools,
    Map<String, String>? barcodes,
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
    tools: tools ?? this.tools,
    barcodes: barcodes ?? this.barcodes,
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
    if (tools.isNotEmpty) 'tools': tools.toList(),
    'primary': primary,
    if (extraLines.isNotEmpty) 'xl': extraLines,
    if (barcodes.isNotEmpty) 'bc': barcodes,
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
      barcodes: {
        if (j['bc'] is Map)
          for (final e in (j['bc'] as Map).entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
      tools: {
        if (j['tools'] is List)
          for (final t in j['tools'] as List)
            if (t is String) t,
      },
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
  final keep = s.custom || s.count > 0 || s.low || s.wish || s.matched;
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

/// [p] with [kind]'s starter steps, parts and tools filled in where it
/// has none yet (build 355).
ClayPiece withTemplate(ClayPiece p, PieceKind kind) {
  final t = pieceTemplate(kind);
  return p.copyWith(
    kind: kind,
    steps: p.steps.isEmpty ? [for (final s in t.steps) ClayStep(s)] : null,
    parts: p.parts.isEmpty ? t.parts : null,
    tools: p.tools.isEmpty ? t.tools : null,
  );
}

/// Adds [photo] to step [i] of piece [id]; [next] also ticks the step.
/// The log notes it with the photo (it becomes the piece's picture).
ClayData addStepPhoto(
  ClayData d,
  String id,
  int i,
  String photo,
  DateTime now, {
  bool next = false,
}) => updatePiece(d, id, (x) {
  if (i < 0 || i >= x.steps.length) return x;
  final s = x.steps[i];
  return x.copyWith(
    steps: [
      for (final (j, y) in x.steps.indexed)
        j == i
            ? y.copyWith(photos: [...y.photos, photo], done: next || y.done)
            : y,
    ],
    log: [
      ...x.log,
      ClayLogEntry(
        now,
        next && !s.done
            ? 'Step ${i + 1} done: ${s.text} 📷'
            : 'Photo · step ${i + 1}: ${s.text}',
        photo: photo,
      ),
    ],
  );
});

/// Whether you have the tool [name] (any piece's tools list).
bool hasTool(ClayData d, String name) =>
    d.tools.any((t) => t.toLowerCase() == name.trim().toLowerCase());

/// Needed tools of [p] you don't have.
List<ClayTool> missingTools(ClayData d, ClayPiece p) => [
  for (final t in p.tools)
    if (!t.nice && !hasTool(d, t.name)) t,
];

/// Parts of [p] whose color you don't have and haven't chosen a mix for.
List<ClayPart> partsToMix(ClayData d, ClayPiece p) => [
  for (final x in p.parts)
    if (x.color.isNotEmpty &&
        x.mix.isEmpty &&
        (clayColor(d, x.color)?.count ?? 0) <= 0)
      x,
];

/// The Clay Stash key closest to [argb]: a color you have if one is
/// close (ΔE under 12), else the closest in the catalog or your stash.
String? nearestClay(ClayData d, int argb) {
  final t = _lab(argb);
  String? best;
  var bestE = double.infinity;
  for (final s in d.library) {
    if (s.count <= 0) continue;
    final e = _deltaE(_lab(s.color), t);
    if (e < bestE) (bestE, best) = (e, s.key);
  }
  if (best != null && bestE < 12) return best;
  for (final b in clayCatalog.entries) {
    for (final l in b.value.entries) {
      for (final c in l.value) {
        final e = _deltaE(_lab(c.color), t);
        if (e < bestE) (bestE, best) = (e, clayKey(b.key, l.key, c.name));
      }
    }
  }
  for (final s in d.library) {
    final e = _deltaE(_lab(s.color), t);
    if (e < bestE) (bestE, best) = (e, s.key);
  }
  return best;
}
