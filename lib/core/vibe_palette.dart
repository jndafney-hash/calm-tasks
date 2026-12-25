import 'dart:convert';
import 'dart:math' as math;

/// Build 344: a Vibe Code theme (colors only). The look (Terminal, Neon
/// IDE, Classic) keeps its fonts, words and motion; a palette repaints it
/// on the Today card, the Vibe Code page and every app page.
class VibePalette {
  const VibePalette({
    required this.name,
    required this.top,
    required this.bottom,
    required this.ink,
    required this.ink2,
    required this.text,
    required this.sub,
    this.blurb = '',
  });
  final String name;
  final int top;
  final int bottom;

  /// Headings, rings and the selected things.
  final int ink;

  /// Second accent.
  final int ink2;
  final int text;
  final int sub;
  final String blurb;

  Map<String, Object?> toJson() => {
    'name': name,
    'top': _hex(top),
    'bottom': _hex(bottom),
    'ink': _hex(ink),
    'ink2': _hex(ink2),
    'text': _hex(text),
    'sub': _hex(sub),
    if (blurb.isNotEmpty) 'blurb': blurb,
  };

  /// Null when a color is missing or not a hex color.
  static VibePalette? fromJson(Object? j) {
    if (j is! Map) return null;
    int? c(String k) => parseHexColor(j[k]);
    final top = c('top'), bottom = c('bottom'), ink = c('ink');
    if (top == null || bottom == null || ink == null) return null;
    final name = j['name'];
    final blurb = j['blurb'];
    return VibePalette(
      name: name is String && name.trim().isNotEmpty
          ? _short(name.trim(), 24)
          : 'My vibe',
      top: top,
      bottom: bottom,
      ink: ink,
      ink2: c('ink2') ?? ink,
      text: c('text') ?? 0xFFFFFFFF,
      sub: c('sub') ?? 0xFFB0B8C8,
      blurb: blurb is String ? _short(blurb.trim(), 80) : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VibePalette && jsonEncode(other) == jsonEncode(this);

  @override
  int get hashCode => jsonEncode(this).hashCode;
}

String _short(String s, int n) => s.length <= n ? s : s.substring(0, n);

String _hex(int c) =>
    '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// '#1A2B3C' or '1a2b3c' → 0xFF1A2B3C; anything else → null.
int? parseHexColor(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(v.trim());
  if (m == null) return null;
  return 0xFF000000 | int.parse(m.group(1)!, radix: 16);
}

/// The presets in the 🎨 Themes sheet (the user's picks from the render).
const vibePresets = <VibePalette>[
  VibePalette(
    name: 'Matrix',
    top: 0xFF0B1F17,
    bottom: 0xFF06110C,
    ink: 0xFF39FF9A,
    ink2: 0xFF8BE9FD,
    text: 0xFFD9FBE8,
    sub: 0xFF7FB89A,
    blurb: 'Green phosphor on black',
  ),
  VibePalette(
    name: 'Cyberpunk',
    top: 0xFF2A1046,
    bottom: 0xFF0F0820,
    ink: 0xFFFF4FD8,
    ink2: 0xFF00E5FF,
    text: 0xFFF6EDFF,
    sub: 0xFFB59BD6,
    blurb: 'Hot pink and cyan neon',
  ),
  VibePalette(
    name: 'Retro tech',
    top: 0xFF2A1D08,
    bottom: 0xFF120C03,
    ink: 0xFFFFB347,
    ink2: 0xFFFFD27A,
    text: 0xFFFFF1D9,
    sub: 0xFFC9A877,
    blurb: 'Amber monitor, warm glow',
  ),
  VibePalette(
    name: 'Ice',
    top: 0xFF0B1E2E,
    bottom: 0xFF06101A,
    ink: 0xFF7FDBFF,
    ink2: 0xFFB8F1FF,
    text: 0xFFE6F7FF,
    sub: 0xFF86A9C2,
    blurb: 'Cool blues, frosty',
  ),
];

/// Pref `vibe.palette.<hobby id>`: the palette's JSON, or '' for the
/// look's own colors.
String vibePaletteKey(int hobbyId) => 'vibe.palette.$hobbyId';

VibePalette? decodePalette(String? s) {
  if (s == null || s.isEmpty) return null;
  try {
    return VibePalette.fromJson(jsonDecode(s));
  } on FormatException {
    return null;
  }
}

double _lum(int c) {
  double ch(int v) {
    final s = v / 255;
    return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4) * 1.0;
  }

  return 0.2126 * ch((c >> 16) & 0xFF) +
      0.7152 * ch((c >> 8) & 0xFF) +
      0.0722 * ch(c & 0xFF);
}

/// WCAG contrast ratio, 1 to 21.
double contrast(int a, int b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

int _mix(int a, int b, double t) {
  int ch(int s) => (((a >> s) & 0xFF) * (1 - t) + ((b >> s) & 0xFF) * t)
      .round()
      .clamp(0, 255);
  return 0xFF000000 | (ch(16) << 16) | (ch(8) << 8) | ch(0);
}

/// Moves [fg] toward white or black (whichever is further from [bg])
/// until it reaches [min] contrast.
int _lift(int fg, int bg, double min) {
  if (contrast(fg, bg) >= min) return fg;
  final to = _lum(bg) < 0.4 ? 0xFFFFFFFF : 0xFF000000;
  for (var t = 0.1; t <= 1.0; t += 0.1) {
    final c = _mix(fg, to, t);
    if (contrast(c, bg) >= min) return c;
  }
  return to;
}

/// Readable in every look: the pages are dark, so a light background is
/// darkened first; then text reaches 4.5:1 and accents 3:1 on both ends
/// of the gradient.
VibePalette readable(VibePalette p) {
  var top = p.top, bottom = p.bottom;
  if (_lum(top) > 0.18) top = _mix(top, 0xFF000000, 0.75);
  if (_lum(bottom) > 0.18) bottom = _mix(bottom, 0xFF000000, 0.8);
  int both(int c, double min) => _lift(_lift(c, top, min), bottom, min);
  return VibePalette(
    name: p.name,
    top: top,
    bottom: bottom,
    ink: both(p.ink, 3),
    ink2: both(p.ink2, 3),
    text: both(p.text, 4.5),
    sub: both(p.sub, 3),
    blurb: p.blurb,
  );
}

/// The model the theme maker asks (the same one ✨ hints use).
const paletteModel = 'claude-opus-5-6';

const _schema = {
  'type': 'object',
  'additionalProperties': false,
  'required': ['options'],
  'properties': {
    'options': {
      'type': 'array',
      'items': {
        'type': 'object',
        'additionalProperties': false,
        'required': [
          'name',
          'blurb',
          'top',
          'bottom',
          'ink',
          'ink2',
          'text',
          'sub',
        ],
        'properties': {
          'name': {'type': 'string'},
          'blurb': {'type': 'string'},
          'top': {'type': 'string'},
          'bottom': {'type': 'string'},
          'ink': {'type': 'string'},
          'ink2': {'type': 'string'},
          'text': {'type': 'string'},
          'sub': {'type': 'string'},
        },
      },
    },
  },
};

/// The Messages API request for "✨ Make 3 options". Only the typed words
/// (and, for "More like this", the picked palette's colors) are sent.
Map<String, Object?> paletteRequest(String words, {VibePalette? like}) => {
  'model': paletteModel,
  'max_tokens': 2000,
  'output_config': {
    'effort': 'low',
    'format': {'type': 'json_schema', 'schema': _schema},
  },
  'fallbacks': 'default',
  'system':
      'You design color themes for a dark, techy coding dashboard in a '
      'phone app. Give exactly 3 different options as hex colors '
      '(#RRGGBB): top and bottom are a dark background gradient, ink is '
      'the main neon accent for headings and progress rings, ink2 a second '
      'accent, text the body text and sub the dimmer secondary text. Text '
      'must be easy to read on the background. name: 1-3 words. blurb: '
      'under 8 words.',
  'messages': [
    {
      'role': 'user',
      'content': like == null
          ? 'The vibe: ${_short(words.trim(), 200)}'
          : 'The vibe: ${_short(words.trim(), 200)}\nMake 3 more like this '
                'one, each a little different: ${jsonEncode(like)}',
    },
  ],
};

/// The palettes in a Messages API reply, made readable. Empty when the
/// reply is cut off, declined or not the expected JSON.
List<VibePalette> parsePaletteReply(Object? j) {
  if (j is! Map) return const [];
  if (j['stop_reason'] != 'end_turn') return const [];
  final content = j['content'];
  if (content is! List) return const [];
  for (final b in content) {
    if (b is Map && b['type'] == 'text' && b['text'] is String) {
      try {
        final o = jsonDecode(b['text'] as String);
        final opts = o is Map ? o['options'] : null;
        if (opts is! List) return const [];
        return [
          for (final e in opts.take(3))
            if (VibePalette.fromJson(e) case final p?) readable(p),
        ];
      } on FormatException {
        return const [];
      }
    }
  }
  return const [];
}
