/// List colors: calm blues and teals, plus a few soft accents.
/// ARGB ints so this stays pure Dart.
library;

const listColors = <int>[
  0xFF2F5F8F, // harbour blue
  0xFF7FA7CF, // sky
  0xFF5FB3B3, // lagoon
  0xFF9AA9C9, // dusk
  0xFF4D7DAE, // lake
  0xFF8FC1D4, // mist
  0xFF6C7FBF, // periwinkle
  0xFF3E8E9E, // deep teal
  0xFFA3B8D9, // haze
  0xFFC9A26B, // sand
  0xFFC98A8A, // clay rose
  0xFF8AAE8A, // sage
];

/// Every color offered in pickers: 11 families (columns), each from
/// light to deep (rows). Any other ARGB value works too (custom colors).
const colorFamilies = <List<int>>[
  [0xFFB9D3EC, 0xFF8FB8DF, 0xFF5B8DB8, 0xFF3F6F9F, 0xFF2F5F8F], // blue
  [0xFFBDE3EE, 0xFF8FC9DC, 0xFF5DAFC9, 0xFF3E91AD, 0xFF2C7189], // sky
  [0xFFB8E0DC, 0xFF8BCBC4, 0xFF5FB3B3, 0xFF3E8E9E, 0xFF2B6E78], // teal
  [0xFFC6E3C9, 0xFFA2CFA6, 0xFF7DB38A, 0xFF5A9668, 0xFF3F7550], // green
  [0xFFDDE5B6, 0xFFC5D38C, 0xFFA8B86A, 0xFF87984C, 0xFF667536], // olive
  [0xFFF2E3B3, 0xFFE6CF86, 0xFFCCAA5E, 0xFFB08A3E, 0xFF8C6B2C], // sand
  [0xFFF6CFAE, 0xFFEFB07C, 0xFFE0904F, 0xFFC27235, 0xFF9A5826], // orange
  [0xFFF2C4C4, 0xFFE3A0A0, 0xFFC98A8A, 0xFFB5615F, 0xFF8F4444], // rose
  [0xFFF1C9DF, 0xFFE0A6C6, 0xFFC98FB5, 0xFFAD6B98, 0xFF8A4E78], // pink
  [0xFFD8CDEF, 0xFFB9A9E0, 0xFF8C7FC9, 0xFF6C5FAE, 0xFF51468C], // purple
  [0xFFD3DAE1, 0xFFA9B5C1, 0xFF6E8B9E, 0xFF56687A, 0xFF3B4856], // slate
];

/// Projects, hobbies and goals: all greens, a natural look (sage and
/// leaf to forest).
const greenShades = <int>[
  0xFFA8C99A, // sage
  0xFF8DBA7A, // spring
  0xFF7BAE5F, // leaf
  0xFF6A9F5B, // meadow
  0xFF5C9468, // fern
  0xFF4E8F5B, // pine needle
  0xFF3F7D57, // spruce
  0xFF2F6B4A, // forest
  0xFF285C40, // deep forest
  0xFF6E8B3D, // olive
  0xFF8A9A5B, // moss
  0xFF4A7C6B, // eucalyptus
];

/// Areas (Kitchen, Office, Clay…): any color. These 12 are offered first,
/// plus a custom color for anything else (build 255).
const areaPicks = <int>[
  0xFFE05A4E, // red
  0xFFE07A2E, // orange
  0xFFE0A21E, // amber
  0xFFC9B81A, // mustard
  0xFF6AA84F, // green
  0xFF2F9E8F, // teal
  0xFF2AA7C9, // sky
  0xFF3F7FD0, // blue
  0xFF5B5BD6, // indigo
  0xFFA34FC2, // purple
  0xFFD14F8E, // pink
  0xFF8A6A4A, // brown
  0xFF6B7280, // slate
];

/// Eight shades of [color], light to dark: a project picks one from its
/// area's color. The area's own color sits in the middle (index 3).
List<int> shadesOf(int color) {
  final r = ((color >> 16) & 0xFF) / 255;
  final g = ((color >> 8) & 0xFF) / 255;
  final b = (color & 0xFF) / 255;
  final mx = [r, g, b].reduce((a, c) => a > c ? a : c);
  final mn = [r, g, b].reduce((a, c) => a < c ? a : c);
  final l = (mx + mn) / 2;
  final d = mx - mn;
  var h = 0.0, s = 0.0;
  if (d > 0) {
    s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
    if (mx == r) {
      h = ((g - b) / d) % 6;
    } else if (mx == g) {
      h = (b - r) / d + 2;
    } else {
      h = (r - g) / d + 4;
    }
    h *= 60;
    if (h < 0) h += 360;
  }
  int hsl(double light) {
    final c = (1 - (2 * light - 1).abs()) * s;
    final x = c * (1 - ((h / 60) % 2 - 1).abs());
    final m = light - c / 2;
    final (r1, g1, b1) = switch (h ~/ 60) {
      0 => (c, x, 0.0),
      1 => (x, c, 0.0),
      2 => (0.0, c, x),
      3 => (0.0, x, c),
      4 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    int ch(double v) => ((v + m) * 255).round().clamp(0, 255);
    return 0xFF000000 | ch(r1) << 16 | ch(g1) << 8 | ch(b1);
  }

  // Lighter above the area's color, darker below; it stays at index 3.
  const up = [0.75, 0.5, 0.25];
  const down = [0.75, 0.55, 0.38, 0.24];
  return [
    for (final t in up) hsl(l + (1 - l) * t),
    color,
    for (final t in down) hsl(l * t),
  ];
}

/// Which of [shades] is closest to [color] (to keep a project's shade
/// when its area changes color).
int nearestShade(List<int> shades, int color) {
  int dist(int a) {
    int c(int v, int s) => ((v >> s) & 0xFF) - ((color >> s) & 0xFF);
    return c(a, 16) * c(a, 16) + c(a, 8) * c(a, 8) + c(a, 0) * c(a, 0);
  }

  var best = 0;
  for (var i = 1; i < shades.length; i++) {
    if (dist(shades[i]) < dist(shades[best])) best = i;
  }
  return best;
}
