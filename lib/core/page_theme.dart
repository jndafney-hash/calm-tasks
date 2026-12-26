/// Hobby page themes (build 237): a project or hobby page can wear a
/// themed, gently animated header picked from its name ("Vibe Coding" →
/// code, "Clay" → clay, "Crocheting" → yarn). Projects in a hobby wear
/// the hobby's theme so they all look the same. Pref `theme.<listId>`
/// overrides (a theme id, or `none`).
library;

enum PageMotif {
  code,
  clay,
  wheel,
  yarn,
  pixels,
  leaves,
  stars,
  printer,
  terrarium,
}

class PageTheme {
  const PageTheme(
    this.id,
    this.label,
    this.motif, {
    required this.top,
    required this.bottom,
    required this.ink,
    required this.blurb,
    this.accent,
    this.accent2,
  });
  final String id;
  final String label;
  final PageMotif motif;

  /// Header gradient, top-left to bottom-right.
  final int top;
  final int bottom;

  /// Text and motif color on top of it.
  final int ink;
  final String blurb;

  /// Neon accents (build 277): buttons, pills and bars glow in these
  /// instead of colors made from the page's own.
  final int? accent;
  final int? accent2;
}

const pageThemes = <PageTheme>[
  PageTheme(
    'code',
    'Techy',
    PageMotif.code,
    top: 0xFF1E2433,
    bottom: 0xFF2E3A55,
    ink: 0xFFB9F6CA,
    blurb: 'Code drifting by, a blinking cursor',
  ),
  // Build 300: Vibe Coding's looks (Terminal default, IDE; Techy = Classic).
  PageTheme(
    'terminal',
    'Terminal',
    PageMotif.code,
    top: 0xFF0A1A14,
    bottom: 0xFF06100C,
    ink: 0xFF39FF9A,
    accent: 0xFF39FF9A,
    accent2: 0xFF8BE9FD,
    blurb: 'Green phosphor, scanlines, a blinking cursor',
  ),
  PageTheme(
    'ide',
    'Neon IDE',
    PageMotif.code,
    top: 0xFF2A1650,
    bottom: 0xFF0F0A1E,
    ink: 0xFFF1EDFF,
    accent: 0xFFFF79C6,
    accent2: 0xFF8BE9FD,
    blurb: 'An editor at night: code colors on deep purple',
  ),
  // Build 277: cyberpunk takes on Techy (the user's pick from a render).
  PageTheme(
    'neon',
    'Neon Night',
    PageMotif.code,
    top: 0xFF0B0716,
    bottom: 0xFF1F0E33,
    ink: 0xFFF3ECFF,
    accent: 0xFFFF2EA6,
    accent2: 0xFF22E4FF,
    blurb: 'Hot magenta and electric cyan on near-black',
  ),
  PageTheme(
    'synthwave',
    'Synthwave Sunset',
    PageMotif.code,
    top: 0xFF1A0B2E,
    bottom: 0xFF4A1550,
    ink: 0xFFFFE9F6,
    accent: 0xFFFF6AD5,
    accent2: 0xFFFFB347,
    blurb: 'Deep purple, sunset pink and orange glow',
  ),
  PageTheme(
    'acid',
    'Acid Grid',
    PageMotif.code,
    top: 0xFF0A0D0B,
    bottom: 0xFF0B1A18,
    ink: 0xFFE9FFE0,
    accent: 0xFFC6FF00,
    accent2: 0xFF00E5C7,
    blurb: 'Toxic lime and teal on graphite',
  ),
  PageTheme(
    'clay',
    'Modeling clay',
    PageMotif.clay,
    // Build 383: the green cutting mat, not pink (user's pick).
    top: 0xFF2E8468,
    bottom: 0xFF1F6B57,
    ink: 0xFFFFF7E8,
    accent: 0xFFFFD36B,
    accent2: 0xFFF08AA8,
    blurb: 'Clay balls squish in on the green mat, a cutter stamps',
  ),
  PageTheme(
    'pottery',
    'Pottery wheel',
    PageMotif.wheel,
    top: 0xFFF3D9C2,
    bottom: 0xFFC98D6B,
    ink: 0xFF3B2219,
    blurb: 'A pot turning on the wheel',
  ),
  PageTheme(
    'yarn',
    'Yarn',
    PageMotif.yarn,
    top: 0xFFFFF3E0,
    bottom: 0xFFF6C9A8,
    ink: 0xFF7A4A2A,
    blurb: 'A ball of yarn unwinds',
  ),
  PageTheme(
    'pixels',
    'Arcade',
    PageMotif.pixels,
    top: 0xFF2A1B4A,
    bottom: 0xFF4B2C7A,
    ink: 0xFFFFE082,
    blurb: 'Pixels and a little high score',
  ),
  // Build 288: the Gaming header follows the page's mode, in the same
  // subtle tints as the panel (warm plum Retro, cool indigo Modern).
  PageTheme(
    'pixels-warm',
    'Arcade (Retro)',
    PageMotif.pixels,
    top: 0xFF3A1D4A,
    bottom: 0xFF2A1838,
    ink: 0xFFFFE3D2,
    blurb: 'Warm plum for retro',
    accent: 0xFFFF7A59,
    accent2: 0xFFFFB84F,
  ),
  PageTheme(
    'pixels-cool',
    'Arcade (Modern)',
    PageMotif.pixels,
    top: 0xFF1D2455,
    bottom: 0xFF181A3A,
    ink: 0xFFE4E9FF,
    blurb: 'Cool indigo for modern',
    accent: 0xFF4FD8FF,
    accent2: 0xFF7C8CFF,
  ),
  PageTheme(
    'leaves',
    'Garden',
    PageMotif.leaves,
    top: 0xFFE8F3E3,
    bottom: 0xFFB9D8A8,
    ink: 0xFF2F5E3A,
    blurb: 'Leaves drifting down',
  ),
  PageTheme(
    'stars',
    'Night sky',
    PageMotif.stars,
    top: 0xFF14213D,
    bottom: 0xFF33415C,
    ink: 0xFFFFF3C4,
    blurb: 'Stars twinkling',
  ),
  PageTheme(
    'printer',
    '3D printing',
    PageMotif.printer,
    // Build 383: the build plate on every page (render r-print-throughout).
    top: 0xFF2E3136,
    bottom: 0xFF26282C,
    ink: 0xFFF3F1EC,
    accent: 0xFFFF6B1A,
    accent2: 0xFF3D7BE0,
    blurb: 'A nozzle prints a little cube, layer by layer',
  ),
  PageTheme(
    'terrarium',
    'Plants',
    PageMotif.terrarium,
    top: 0xFFE6F3E1,
    bottom: 0xFFA8D19A,
    ink: 0xFF24552F,
    blurb: 'A sprout grows in a jar, a mushroom pops up',
  ),
];

PageTheme? pageThemeById(String? id) =>
    pageThemes.where((t) => t.id == id).firstOrNull;

/// The theme a name suggests, if any.
PageTheme? themeForName(String name, {bool pottery = false}) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['vibe', 'coding', 'code', 'program', 'develop'])) {
    return pageThemeById('code');
  }
  if (has(['pottery', 'ceramic', 'wheel', 'kiln'])) {
    return pageThemeById('pottery');
  }
  if (has(['clay', 'polymer', 'sculpt'])) {
    return pageThemeById(pottery ? 'pottery' : 'clay');
  }
  if (has(['crochet', 'knit', 'yarn', 'sew', 'embroider', 'quilt'])) {
    return pageThemeById('yarn');
  }
  if (has(['game', 'gaming', 'arcade', 'steam', 'xbox', 'nintendo'])) {
    return pageThemeById('pixels');
  }
  if (has(['3d', 'printing', 'printer', 'filament', 'resin', 'bambu'])) {
    return pageThemeById('printer');
  }
  if (has(['terrarium', 'plants', 'houseplant', 'moss', 'vivarium'])) {
    return pageThemeById('terrarium');
  }
  if (has(['garden', 'plant', 'grow', 'hike', 'outdoor'])) {
    return pageThemeById('leaves');
  }
  if (has(['astro', 'stars', 'night sky', 'telescope'])) {
    return pageThemeById('stars');
  }
  return null;
}
