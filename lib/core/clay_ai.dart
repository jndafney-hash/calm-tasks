import 'dart:convert';

import 'clay.dart';

/// Build 359: ✨ Clay with your own Anthropic key (render
/// r-clay-shape-pictures). "Plan it" sends only the piece's name, kind,
/// size, who it's based on, your stash's color names and the pictures you
/// pick; "Find pictures" sends the piece's name and the angles and gets
/// back links to pages (opened in the browser, never downloaded).

/// The model ✨ Clay asks (the same one ✨ hints use).
const clayModel = 'claude-opus-5-6';

const _shape = {
  'type': 'object',
  'additionalProperties': false,
  'required': ['kind', 'color', 'x', 'y', 'w', 'h', 'rot'],
  'properties': {
    'kind': {'type': 'string', 'enum': clayShapeKinds},
    'color': {'type': 'string'},
    'x': {'type': 'number'},
    'y': {'type': 'number'},
    'w': {'type': 'number'},
    'h': {'type': 'number'},
    'rot': {'type': 'number'},
  },
};

const _shapes = {'type': 'array', 'items': _shape};

const _planSchema = {
  'type': 'object',
  'additionalProperties': false,
  'required': [
    'name',
    'blurb',
    'parts',
    'steps',
    'tools',
    'techniques',
    'finished',
  ],
  'properties': {
    'name': {'type': 'string'},
    'blurb': {'type': 'string'},
    'parts': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['name', 'count', 'shape', 'size', 'color', 'shapes'],
        'properties': {
          'name': {'type': 'string'},
          'count': {'type': 'integer'},
          'shape': {'type': 'string'},
          'size': {'type': 'string'},
          'color': {'type': 'string'},
          'shapes': _shapes,
        },
      },
    },
    'steps': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['text', 'tip', 'roll', 'after'],
        'properties': {
          'text': {'type': 'string'},
          'tip': {'type': 'string'},
          'roll': {
            'type': 'array',
            'items': {'type': 'integer'},
          },
          'after': _shapes,
        },
      },
    },
    'tools': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['name', 'use', 'nice'],
        'properties': {
          'name': {'type': 'string'},
          'use': {'type': 'string'},
          'nice': {'type': 'boolean'},
        },
      },
    },
    'techniques': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': ['name', 'how'],
        'properties': {
          'name': {'type': 'string'},
          'how': {'type': 'string'},
        },
      },
    },
    'finished': _shapes,
  },
};

const _planSystem =
    'You help a hobbyist plan a polymer clay piece. From the details and '
    'any reference pictures, give: name (a short name for the piece; keep '
    'the given one if there is one), blurb (2-3 friendly sentences on how '
    'to make it), parts (at most 8, in build order: count, the shape to '
    'roll first, size in inches, the clay color as #RRGGBB, and a drawing '
    'of the loose shapes to roll), steps (at most 10, each under 8 words, '
    'a one-sentence tip, roll = indexes of the parts rolled for that step, '
    'after = a drawing of the whole piece after the step), tools (nice = '
    'only nice to have), techniques (3-5, how = under 12 words) and '
    'finished (a drawing of the finished piece). Drawings: clay shapes in '
    'a unit square seen from the front, x and y are the center (0-1, y '
    'down), w and h the size (0-1), rot in degrees, at most 14 shapes, '
    'later shapes on top. Use the real colors of the character; pick from '
    'the stash colors when one is close. Plain American English.';

/// The Messages API request for ✨ "Plan it". [images] = media type and
/// base64 data, up to 3.
Map<String, Object?> clayPlanRequest(
  ClayPiece p, {
  List<(String, String)> images = const [],
  List<String> stash = const [],
}) {
  final details = [
    if (p.name.isNotEmpty) 'Piece: ${_short(p.name, 80)}',
    'Kind: ${pieceKindLabel(p.kind)} (${pieceKindHint(p.kind)})',
    if (p.size.isNotEmpty) 'Size: ${_short(p.size, 40)}',
    if (p.basedOn.isNotEmpty) 'Based on: ${_short(p.basedOn, 80)}',
    if (stash.isNotEmpty) 'Stash colors: ${stash.take(40).join(', ')}',
    if (images.isEmpty) 'No pictures.',
  ].join('\n');
  return {
    'model': clayModel,
    'max_tokens': 16000,
    'output_config': {
      'effort': 'medium',
      'format': {'type': 'json_schema', 'schema': _planSchema},
    },
    'fallbacks': 'default',
    'system': _planSystem,
    'messages': [
      {
        'role': 'user',
        'content': [
          for (final (type, data) in images.take(3))
            {
              'type': 'image',
              'source': {'type': 'base64', 'media_type': type, 'data': data},
            },
          {'type': 'text', 'text': details},
        ],
      },
    ],
  };
}

/// What a ✨ plan says, ready to put on the piece.
class ClayPlan {
  const ClayPlan({
    required this.name,
    required this.blurb,
    required this.parts,
    required this.partColors,
    required this.steps,
    required this.tools,
    required this.techniques,
    required this.finished,
  });
  final String name;
  final String blurb;
  final List<ClayPart> parts;

  /// Each part's color (#RRGGBB from Claude), matched to the stash later.
  final List<int?> partColors;
  final List<ClayStep> steps;
  final List<ClayTool> tools;
  final List<ClayTechnique> techniques;
  final List<ClayShape> finished;
}

/// The JSON text of a Messages API reply that ended normally, else null.
String? replyText(Object? j) {
  if (j is! Map || j['stop_reason'] != 'end_turn') return null;
  final content = j['content'];
  if (content is! List) return null;
  String? last;
  for (final b in content) {
    if (b is Map && b['type'] == 'text' && b['text'] is String) {
      last = b['text'] as String;
    }
  }
  return last;
}

ClayPlan? parseClayPlan(Object? reply) {
  final t = replyText(reply);
  if (t == null) return null;
  Object? o;
  try {
    o = jsonDecode(t);
  } on FormatException {
    return null;
  }
  if (o is! Map) return null;
  String str(Object? v, int max) => v is String ? _short(v.trim(), max) : '';
  List<ClayShape> shapes(Object? v) => [
    if (v is List)
      for (final x in v.take(14)) ?ClayShape.fromPlan(x),
  ];
  final parts = <ClayPart>[], colors = <int?>[];
  for (final x in (o['parts'] is List ? o['parts'] as List : const []).take(
    8,
  )) {
    if (x is! Map) continue;
    final name = str(x['name'], 40);
    if (name.isEmpty) continue;
    final c = hexColor(x['color']);
    parts.add(
      ClayPart(
        name,
        count: x['count'] is num ? (x['count'] as num).toInt().clamp(1, 99) : 1,
        shape: str(x['shape'], 30),
        size: str(x['size'], 20),
        drawing: shapes(x['shapes']),
      ),
    );
    colors.add(c);
  }
  final steps = <ClayStep>[];
  for (final x in (o['steps'] is List ? o['steps'] as List : const []).take(
    10,
  )) {
    if (x is! Map) continue;
    final text = str(x['text'], 60);
    if (text.isEmpty) continue;
    steps.add(
      ClayStep(
        text,
        tip: str(x['tip'], 200),
        roll: [
          if (x['roll'] is List)
            for (final r in x['roll'] as List)
              if (r is num && r.toInt() >= 0 && r.toInt() < parts.length)
                r.toInt(),
        ],
        after: shapes(x['after']),
      ),
    );
  }
  if (parts.isEmpty && steps.isEmpty) return null;
  return ClayPlan(
    name: str(o['name'], 60),
    blurb: str(o['blurb'], 500),
    parts: parts,
    partColors: colors,
    steps: steps,
    tools: [
      if (o['tools'] is List)
        for (final x in (o['tools'] as List).take(8))
          if (x is Map && str(x['name'], 40).isNotEmpty)
            ClayTool(
              str(x['name'], 40),
              use: str(x['use'], 40),
              nice: x['nice'] == true,
            ),
    ],
    techniques: [
      if (o['techniques'] is List)
        for (final x in (o['techniques'] as List).take(6))
          if (x is Map && str(x['name'], 40).isNotEmpty)
            ClayTechnique(str(x['name'], 40), str(x['how'], 90)),
    ],
    finished: shapes(o['finished']),
  );
}

/// [p] with the plan in: its parts (colors matched to your stash), steps
/// (photos and ticks of steps with the same words are kept), tools,
/// techniques, blurb and the finished look. A name is only taken when
/// the piece has none.
ClayPiece applyPlan(ClayPiece p, ClayPlan plan, ClayData d, DateTime now) {
  final parts = [
    for (final (i, x) in plan.parts.indexed)
      switch (plan.partColors[i]) {
        final c? => () {
          final k = nearestClay(d, c) ?? '';
          // Draw in the stash color so the drawing matches your clay.
          final stashColor = clayColor(d, k)?.color;
          return ClayPart(
            x.name,
            count: x.count,
            shape: x.shape,
            size: x.size,
            color: k,
            drawing: stashColor == null
                ? x.drawing
                : [
                    for (final s in x.drawing)
                      ClayShape(
                        s.kind,
                        color: s.color == c ? stashColor : s.color,
                        x: s.x,
                        y: s.y,
                        w: s.w,
                        h: s.h,
                        rot: s.rot,
                      ),
                  ],
          );
        }(),
        null => x,
      },
  ];
  final old = {for (final s in p.steps) s.text.toLowerCase(): s};
  final steps = [
    for (final s in plan.steps)
      switch (old[s.text.toLowerCase()]) {
        final o? => ClayStep(
          s.text,
          done: o.done,
          photos: o.photos,
          tip: s.tip,
          roll: s.roll,
          after: s.after,
        ),
        null => s,
      },
    // Steps you already took photos of stay, at the end.
    for (final o in p.steps)
      if (o.photos.isNotEmpty &&
          !plan.steps.any((s) => s.text.toLowerCase() == o.text.toLowerCase()))
        o,
  ];
  final colors = {
    ...p.colors,
    for (final x in parts)
      if (x.color.isNotEmpty) x.color,
  }.toList();
  return p.copyWith(
    name: p.name.trim().isEmpty && plan.name.isNotEmpty ? plan.name : null,
    blurb: plan.blurb,
    parts: parts.isEmpty ? null : parts,
    steps: steps.isEmpty ? null : steps,
    tools: plan.tools.isEmpty ? null : plan.tools,
    techniques: plan.techniques.isEmpty ? null : plan.techniques,
    finishedLook: plan.finished,
    colors: colors,
    planned: true,
    log: [...p.log, ClayLogEntry(now, '✨ Planned with Claude')],
  );
}

/// Built-in techniques for each kind, shown when there's no ✨ plan.
List<ClayTechnique> basicTechniques(PieceKind k) => switch (k) {
  PieceKind.worryStone => const [
    ClayTechnique('Smooth dip', 'press with a damp thumb, then rest 10 min'),
    ClayTechnique('No fingerprints', 'dust with cornstarch before shaping'),
    ClayTechnique('Glassy finish', 'wet-sand 400 → 2000 grit, then buff'),
  ],
  PieceKind.head => const [
    ClayTechnique('Eye sockets', 'press with a ball stylus before eyes go in'),
    ClayTechnique('Clean joins', 'a dab of liquid clay where parts meet'),
    ClayTechnique('Glossy eyes', 'gloss glaze on the eyes after the bake'),
    ClayTechnique('Rest first', 'let it sit 10 min before detail work'),
  ],
  PieceKind.full => const [
    ClayTechnique('Foil core', 'keeps thick parts light and bakes evenly'),
    ClayTechnique('Strong limbs', 'a toothpick or wire inside each joint'),
    ClayTechnique('Clean joins', 'a dab of liquid clay where parts meet'),
    ClayTechnique('No shine', 'bake on cardstock, tented with foil'),
  ],
  PieceKind.other => const [
    ClayTechnique('Condition well', 'knead until it bends without cracking'),
    ClayTechnique('Clean cuts', 'a tissue blade, wiped between cuts'),
    ClayTechnique('No shine', 'bake on cardstock, tented with foil'),
  ],
};

/// The Messages API request for ✨ "Find pictures": web search for pages
/// that show [p] from each angle. Only the name, who it's based on and
/// the angles are sent.
Map<String, Object?> clayFindRequest(ClayPiece p, List<String> angles) => {
  'model': clayModel,
  'max_tokens': 4000,
  'output_config': {'effort': 'low'},
  'fallbacks': 'default',
  'tools': [
    {'type': 'web_search_20260318', 'name': 'web_search', 'max_uses': 4},
  ],
  'system':
      'You find reference pictures for a clay artist. Search the web for '
      'pages that clearly show the subject from each angle asked. Reply '
      'with only JSON, no other text: {"angles":[{"angle":"front","links":'
      '[{"title":"...","url":"https://..."}]}]} with at most 2 links per '
      'angle. Prefer official art, model sheets and wikis. No links you '
      'did not see in a search result.',
  'messages': [
    {
      'role': 'user',
      'content':
          'Subject: ${_short(p.basedOn.isEmpty ? p.name : p.basedOn, 80)}'
          '${p.basedOn.isEmpty ? '' : ' (for a clay piece: ${_short(p.name, 60)})'}\n'
          'Angles: ${angles.take(8).join(', ')}',
    },
  ],
};

/// The links per angle in a ✨ find reply (https only, at most 3 each).
Map<String, List<FoundLink>> parseClayFind(Object? reply, List<String> angles) {
  final t = replyText(reply);
  if (t == null) return const {};
  final a = t.indexOf('{'), b = t.lastIndexOf('}');
  if (a < 0 || b <= a) return const {};
  Object? o;
  try {
    o = jsonDecode(t.substring(a, b + 1));
  } on FormatException {
    return const {};
  }
  final list = o is Map ? o['angles'] : null;
  if (list is! List) return const {};
  final out = <String, List<FoundLink>>{};
  for (final x in list) {
    if (x is! Map || x['angle'] is! String || x['links'] is! List) continue;
    final angle = (x['angle'] as String).trim();
    if (!angles.contains(angle)) continue;
    final links = [
      for (final l in (x['links'] as List).take(3))
        if (l is Map && l['url'] is String)
          ?safeLink(
            l['title'] is String ? l['title'] as String : '',
            l['url'] as String,
          ),
    ];
    if (links.isNotEmpty) out[angle] = links;
  }
  return out;
}

String _short(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max - 1)}…';
