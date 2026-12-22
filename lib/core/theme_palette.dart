import 'dart:convert';
import 'dart:math' as math;

/// The app's colours as ARGB ints, worked out from a theme: the blue
/// "Ocean" set is the design; other themes turn its hues and saturation
/// (lightness stays, so every theme keeps the same calm contrast).
///
/// Pure Dart: `ui/theme.dart` turns it into a ColorScheme and the home
/// screen widgets read [widgetStyleJson] from the database.
class Palette {
  const Palette({
    required this.dark,
    required this.ground,
    required this.card,
    required this.ink,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.deep,
    required this.secondary,
    required this.onSecondary,
    required this.muted,
    required this.faint,
    required this.ring,
    required this.line,
    required this.low,
    required this.container,
    required this.high,
    required this.highest,
    required this.snack,
    required this.snackAction,
  });

  final bool dark;
  final int ground;
  final int card;
  final int ink;
  final int primary;
  final int onPrimary;
  final int primaryContainer;
  final int onPrimaryContainer;

  /// Headings on light, snack bars.
  final int deep;
  final int secondary;
  final int onSecondary;

  /// Secondary text.
  final int muted;

  /// Done / out-of-month text (fainter than [muted]).
  final int faint;
  final int ring;
  final int line;
  final int low;
  final int container;
  final int high;
  final int highest;
  final int snack;
  final int snackAction;

  static const overdueLight = 0xFFB4534B;
  static const overdueDark = 0xFFE59A92;

  /// The design's blue, light.
  static const oceanLight = Palette(
    dark: false,
    ground: 0xFFEEF3F8,
    card: 0xFFFFFFFF,
    ink: 0xFF12263F,
    primary: 0xFF2F5F8F,
    onPrimary: 0xFFFFFFFF,
    primaryContainer: 0xFFDCE8F5,
    onPrimaryContainer: 0xFF1C3F63,
    deep: 0xFF1C3F63,
    secondary: 0xFF5FB3B3,
    onSecondary: 0xFFFFFFFF,
    muted: 0xFF4A5E75,
    faint: 0xFF7C8DA1,
    ring: 0xFF9FB6CE,
    line: 0xFFD6E2EE,
    low: 0xFFF6F9FC,
    container: 0xFFFFFFFF,
    high: 0xFFF3F7FB,
    highest: 0xFFE6EEF6,
    snack: 0xFF1C3F63,
    snackAction: 0xFFBFD6EC,
  );

  /// The design's blue, dark.
  static const oceanDark = Palette(
    dark: true,
    ground: 0xFF0E1824,
    card: 0xFF172536,
    ink: 0xFFE3ECF5,
    primary: 0xFF8FB8E0,
    onPrimary: 0xFF0F2740,
    primaryContainer: 0xFF23476C,
    onPrimaryContainer: 0xFFDCE8F5,
    deep: 0xFFDCE8F5,
    secondary: 0xFF6CC2C2,
    onSecondary: 0xFF062A2A,
    muted: 0xFFA3B5C9,
    faint: 0xFF6F839A,
    ring: 0xFF5A7290,
    line: 0xFF2A3D53,
    low: 0xFF15222F,
    container: 0xFF1B2B3E,
    high: 0xFF213347,
    highest: 0xFF283B51,
    snack: 0xFF283B51,
    snackAction: 0xFF8FB8E0,
  );

  int get overdue => dark ? overdueDark : overdueLight;

  /// Every colour through [f] (white and black stay put: no hue).
  Palette map(int Function(int) f) => Palette(
    dark: dark,
    ground: f(ground),
    card: f(card),
    ink: f(ink),
    primary: f(primary),
    onPrimary: f(onPrimary),
    primaryContainer: f(primaryContainer),
    onPrimaryContainer: f(onPrimaryContainer),
    deep: f(deep),
    secondary: f(secondary),
    onSecondary: f(onSecondary),
    muted: f(muted),
    faint: f(faint),
    ring: f(ring),
    line: f(line),
    low: f(low),
    container: f(container),
    high: f(high),
    highest: f(highest),
    snack: f(snack),
    snackAction: f(snackAction),
  );

  /// Near-black backgrounds (for OLED screens), same accents.
  Palette blackened() {
    int dim(int c, double by) {
      final h = Hsl.of(c);
      return Hsl(h.h, h.s, h.l * by).argb;
    }

    return Palette(
      dark: dark,
      ground: 0xFF000000,
      card: dim(card, 0.55),
      ink: ink,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer: primaryContainer,
      onPrimaryContainer: onPrimaryContainer,
      deep: deep,
      secondary: secondary,
      onSecondary: onSecondary,
      muted: muted,
      faint: faint,
      ring: ring,
      line: dim(line, 0.7),
      low: dim(low, 0.45),
      container: dim(container, 0.6),
      high: dim(high, 0.65),
      highest: dim(highest, 0.7),
      snack: snack,
      snackAction: snackAction,
    );
  }

  /// Colours for a home screen widget, read by the Kotlin widgets
  /// (`WidgetStyle.kt`; keep the names in step).
  Map<String, int> widgetColors() => {
    'ground': ground,
    'row': card,
    'ink': ink,
    'muted': faint,
    'subtle': muted,
    'accent': primary,
    'onAccent': onPrimary,
    'ring': ring,
    'done': secondary,
    'overdue': overdue,
    'track': dark ? highest : primaryContainer,
  };
}

/// Hue (0–360), saturation and lightness (0–1).
class Hsl {
  const Hsl(this.h, this.s, this.l);

  final double h;
  final double s;
  final double l;

  factory Hsl.of(int argb) {
    final r = ((argb >> 16) & 0xFF) / 255;
    final g = ((argb >> 8) & 0xFF) / 255;
    final b = (argb & 0xFF) / 255;
    final mx = math.max(r, math.max(g, b));
    final mn = math.min(r, math.min(g, b));
    final l = (mx + mn) / 2;
    if (mx == mn) return Hsl(0, 0, l);
    final d = mx - mn;
    final s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
    double h;
    if (mx == r) {
      h = (g - b) / d + (g < b ? 6 : 0);
    } else if (mx == g) {
      h = (b - r) / d + 2;
    } else {
      h = (r - g) / d + 4;
    }
    return Hsl(h * 60, s, l);
  }

  int get argb {
    final ss = s.clamp(0.0, 1.0);
    final ll = l.clamp(0.0, 1.0);
    final c = (1 - (2 * ll - 1).abs()) * ss;
    final hh = (h % 360 + 360) % 360 / 60;
    final x = c * (1 - (hh % 2 - 1).abs());
    final (r1, g1, b1) = switch (hh.floor()) {
      0 => (c, x, 0.0),
      1 => (x, c, 0.0),
      2 => (0.0, c, x),
      3 => (0.0, x, c),
      4 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    final m = ll - c / 2;
    int ch(double v) => ((v + m) * 255).round().clamp(0, 255);
    return 0xFF000000 | ch(r1) << 16 | ch(g1) << 8 | ch(b1);
  }
}

/// A colour theme: where the design's blue is turned to.
class ThemePreset {
  const ThemePreset(this.id, this.name, this.hue, this.saturation);

  final String id;
  final String name;

  /// Hue of the main colour (the design's blue is 210).
  final double hue;

  /// Saturation compared with the design (1 = as is).
  final double saturation;

  static const ocean = ThemePreset('ocean', 'Ocean', 210, 1);

  /// A theme from any colour (its hue and how vivid it is).
  factory ThemePreset.fromColor(int argb) {
    final h = Hsl.of(argb);
    return ThemePreset(
      'custom',
      'Custom',
      h.s < 0.04 ? 210 : h.h,
      (h.s / Hsl.of(Palette.oceanLight.primary).s).clamp(0.08, 1.6),
    );
  }

  bool get isOcean =>
      (hue - 210).abs() < 0.01 && (saturation - 1).abs() < 0.001;

  Palette palette({required bool dark, bool black = false}) {
    final base = dark ? Palette.oceanDark : Palette.oceanLight;
    var p = isOcean
        ? base
        : base.map((c) {
            final h = Hsl.of(c);
            if (h.s == 0) return c;
            return Hsl(h.h + hue - 210, h.s * saturation, h.l).argb;
          });
    if (dark && black) p = p.blackened();
    return p;
  }
}

/// The built-in themes, Ocean (the original blue) first.
const themePresets = <ThemePreset>[
  ThemePreset.ocean,
  ThemePreset('sky', 'Sky', 198, 1.15),
  ThemePreset('lagoon', 'Lagoon', 182, 0.85),
  ThemePreset('sage', 'Sage', 140, 0.5),
  ThemePreset('moss', 'Moss', 95, 0.45),
  ThemePreset('sand', 'Sand', 34, 0.55),
  ThemePreset('peach', 'Peach', 18, 0.7),
  ThemePreset('rose', 'Rose', 345, 0.6),
  ThemePreset('lavender', 'Lavender', 255, 0.7),
  ThemePreset('plum', 'Plum', 290, 0.45),
  ThemePreset('slate', 'Slate', 212, 0.22),
  ThemePreset('graphite', 'Graphite', 210, 0.04),
];

ThemePreset presetById(String? id) =>
    themePresets.firstWhere((p) => p.id == id, orElse: () => ThemePreset.ocean);

/// Light, dark, or as the phone is set.
enum LightDark { system, light, dark }

/// What the user picked in Settings → Appearance. Stored as text in the
/// `settings` table (keys below); unknown values fall back to defaults.
class AppSettings {
  const AppSettings({
    this.theme = 'ocean',
    this.customColor,
    this.mode = LightDark.system,
    this.black = false,
    this.widgetTheme = 'app',
    this.widgetColor,
    this.widgetMode = LightDark.system,
    this.widgetOpacity = 100,
    this.tagColors = const {},
  });

  /// A [themePresets] id, or 'custom' (then [customColor]).
  final String theme;
  final int? customColor;
  final LightDark mode;

  /// Dark mode on true black.
  final bool black;

  /// 'app' (as the app), a preset id, or 'custom' (then [widgetColor]).
  final String widgetTheme;
  final int? widgetColor;
  final LightDark widgetMode;

  /// Widget background, 0 (see-through) to 100 (solid).
  final int widgetOpacity;

  /// Colour picked for a #tag (lower case, without '#').
  final Map<String, int> tagColors;

  ThemePreset get preset => theme == 'custom' && customColor != null
      ? ThemePreset.fromColor(customColor!)
      : presetById(theme);

  ThemePreset get widgetPreset => switch (widgetTheme) {
    'app' => preset,
    'custom' when widgetColor != null => ThemePreset.fromColor(widgetColor!),
    final id => presetById(id),
  };

  AppSettings copyWith({
    String? theme,
    int? customColor,
    LightDark? mode,
    bool? black,
    String? widgetTheme,
    int? widgetColor,
    LightDark? widgetMode,
    int? widgetOpacity,
    Map<String, int>? tagColors,
  }) => AppSettings(
    theme: theme ?? this.theme,
    customColor: customColor ?? this.customColor,
    mode: mode ?? this.mode,
    black: black ?? this.black,
    widgetTheme: widgetTheme ?? this.widgetTheme,
    widgetColor: widgetColor ?? this.widgetColor,
    widgetMode: widgetMode ?? this.widgetMode,
    widgetOpacity: widgetOpacity ?? this.widgetOpacity,
    tagColors: tagColors ?? this.tagColors,
  );

  static const _tagPrefix = 'tag_color.';

  Map<String, String> toMap() => {
    'theme': theme,
    'theme_color': customColor?.toString() ?? '',
    'theme_mode': mode.name,
    'theme_black': black ? '1' : '0',
    'widget_theme': widgetTheme,
    'widget_color': widgetColor?.toString() ?? '',
    'widget_mode': widgetMode.name,
    'widget_opacity': '$widgetOpacity',
    'widget_style': widgetStyleJson(),
    for (final e in tagColors.entries) '$_tagPrefix${e.key}': '${e.value}',
  };

  factory AppSettings.fromMap(Map<String, String> m) {
    LightDark mode(String? s) => LightDark.values.firstWhere(
      (b) => b.name == s,
      orElse: () => LightDark.system,
    );
    return AppSettings(
      theme: (m['theme'] ?? '').isEmpty ? 'ocean' : m['theme']!,
      customColor: int.tryParse(m['theme_color'] ?? ''),
      mode: mode(m['theme_mode']),
      black: m['theme_black'] == '1',
      widgetTheme: (m['widget_theme'] ?? '').isEmpty
          ? 'app'
          : m['widget_theme']!,
      widgetColor: int.tryParse(m['widget_color'] ?? ''),
      widgetMode: mode(m['widget_mode']),
      widgetOpacity: (int.tryParse(m['widget_opacity'] ?? '') ?? 100).clamp(
        0,
        100,
      ),
      tagColors: {
        for (final e in m.entries)
          if (e.key.startsWith(_tagPrefix) && int.tryParse(e.value) != null)
            e.key.substring(_tagPrefix.length): int.parse(e.value),
      },
    );
  }

  /// What the Kotlin widgets read (`settings.widget_style`):
  /// `{"mode": "system|light|dark", "alpha": 0-255, "light": {...},
  /// "dark": {...}}`, colours as signed 32-bit ints (Android's Color).
  String widgetStyleJson() {
    final p = widgetPreset;
    int signed(int c) => c.toSigned(32);
    Map<String, int> set(bool dark) => p
        .palette(dark: dark, black: black && widgetTheme == 'app')
        .widgetColors()
        .map((k, v) => MapEntry(k, signed(v)));
    return jsonEncode({
      'mode': widgetMode.name,
      'alpha': (widgetOpacity * 255 / 100).round(),
      'light': set(false),
      'dark': set(true),
    });
  }
}
