import 'package:material_ui/material_ui.dart';

import '../core/theme_palette.dart';

export '../core/theme_palette.dart' show ThemePreset, LightDark;

/// Fixed colors (the design's blues; themes change the ColorScheme, so
/// screens should prefer `Theme.of(context).colorScheme`).
abstract final class Calm {
  static const ground = Color(0xFFEEF3F8);
  static const ink = Color(0xFF12263F);
  static const harbour = Color(0xFF2F5F8F);
  static const deep = Color(0xFF1C3F63);
  static const soft = Color(0xFFDCE8F5);
  static const muted = Color(0xFF4A5E75);
  static const ring = Color(0xFF9FB6CE);
  static const line = Color(0xFFD6E2EE);
  static const lagoon = Color(0xFF5FB3B3);
  static const overdue = Color(0xFFB4534B);
  static const amber = Color(0xFFC77A3A);

  static const darkGround = Color(0xFF0E1824);
  static const darkCard = Color(0xFF172536);
}

/// The theme for [preset] (the design's blue unless chosen otherwise).
ThemeData buildTheme(
  Brightness brightness, {
  ThemePreset preset = ThemePreset.ocean,
  bool black = false,
  Color? seed,
}) {
  final dark = brightness == Brightness.dark;
  final p = preset.palette(dark: dark, black: black);
  // A page colored from a picture (a project's icon): the whole scheme,
  // grounds included, comes from [seed].
  final scheme = seed != null
      ? ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        )
      : ColorScheme(
          brightness: brightness,
          primary: Color(p.primary),
          onPrimary: Color(p.onPrimary),
          primaryContainer: Color(p.primaryContainer),
          onPrimaryContainer: Color(p.onPrimaryContainer),
          secondary: Color(p.secondary),
          onSecondary: Color(p.onSecondary),
          error: dark ? const Color(0xFFE59A92) : const Color(0xFFB3261E),
          onError: dark ? const Color(0xFF3B0A06) : Colors.white,
          surface: Color(p.ground),
          onSurface: Color(p.ink),
          onSurfaceVariant: Color(p.muted),
          surfaceContainerLowest: Color(p.card),
          surfaceContainerLow: Color(p.low),
          surfaceContainer: Color(p.container),
          surfaceContainerHigh: Color(p.high),
          surfaceContainerHighest: Color(p.highest),
          outline: Color(p.ring),
          outlineVariant: Color(p.line),
        );

  const display = 'Manrope';
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: scheme.surface,
  );
  final t = base.textTheme;
  TextStyle? head(TextStyle? s, double size, FontWeight w) => s?.copyWith(
    fontFamily: display,
    fontSize: size,
    fontWeight: w,
    letterSpacing: -0.2,
    color: scheme.onSurface,
  );

  return base.copyWith(
    textTheme: t.copyWith(
      displaySmall: head(t.displaySmall, 34, FontWeight.w800),
      headlineMedium: head(t.headlineMedium, 26, FontWeight.w800),
      headlineSmall: head(t.headlineSmall, 22, FontWeight.w800),
      titleLarge: head(t.titleLarge, 20, FontWeight.w700),
      titleMedium: head(t.titleMedium, 16, FontWeight.w700),
      titleSmall: t.titleSmall?.copyWith(
        fontFamily: display,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        fontSize: 13,
        color: scheme.onSurfaceVariant,
      ),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 1.35),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: scheme.onSurface,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      elevation: 4,
      shape: const CircleBorder(),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.primary,
      side: BorderSide(color: scheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      labelStyle: TextStyle(
        fontFamily: 'Inter',
        fontWeight: FontWeight.w600,
        fontSize: 13,
        color: scheme.onSurface,
      ),
      showCheckmark: false,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: InputBorder.none,
      isDense: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(p.snack),
      contentTextStyle: const TextStyle(
        fontFamily: 'Inter',
        color: Colors.white,
      ),
      actionTextColor: Color(p.snackAction),
      // Every message has a small × to close it yourself.
      showCloseIcon: true,
      closeIconColor: Colors.white70,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    splashFactory: InkSparkle.splashFactory,
  );
}

/// Color for a priority flag (null = no flag).
Color? priorityColor(int index, ColorScheme scheme) => switch (index) {
  3 => Calm.amber,
  2 => scheme.primary,
  1 => scheme.outline,
  _ => null,
};

/// "Done" green-teal (the theme's secondary color).
Color doneColor(BuildContext context) =>
    Theme.of(context).colorScheme.secondary;

/// Overdue red, readable on light and dark.
Color overdueColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(Palette.overdueDark)
    : Calm.overdue;
