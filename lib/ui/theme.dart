import 'package:material_ui/material_ui.dart';

/// Calm blues. Light colours match the design mockup.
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

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = dark
      ? const ColorScheme(
          brightness: Brightness.dark,
          primary: Color(0xFF8FB8E0),
          onPrimary: Color(0xFF0F2740),
          primaryContainer: Color(0xFF23476C),
          onPrimaryContainer: Color(0xFFDCE8F5),
          secondary: Color(0xFF6CC2C2),
          onSecondary: Color(0xFF062A2A),
          error: Color(0xFFE59A92),
          onError: Color(0xFF3B0A06),
          surface: Calm.darkGround,
          onSurface: Color(0xFFE3ECF5),
          onSurfaceVariant: Color(0xFFA3B5C9),
          surfaceContainerLowest: Calm.darkCard,
          surfaceContainerLow: Color(0xFF15222F),
          surfaceContainer: Color(0xFF1B2B3E),
          surfaceContainerHigh: Color(0xFF213347),
          surfaceContainerHighest: Color(0xFF283B51),
          outline: Color(0xFF5A7290),
          outlineVariant: Color(0xFF2A3D53),
        )
      : const ColorScheme(
          brightness: Brightness.light,
          primary: Calm.harbour,
          onPrimary: Colors.white,
          primaryContainer: Calm.soft,
          onPrimaryContainer: Calm.deep,
          secondary: Calm.lagoon,
          onSecondary: Colors.white,
          error: Color(0xFFB3261E),
          onError: Colors.white,
          surface: Calm.ground,
          onSurface: Calm.ink,
          onSurfaceVariant: Calm.muted,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Color(0xFFF6F9FC),
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Color(0xFFF3F7FB),
          surfaceContainerHighest: Color(0xFFE6EEF6),
          outline: Calm.ring,
          outlineVariant: Calm.line,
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
          color: scheme.onSurfaceVariant),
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
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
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
          color: scheme.onSurface),
      showCheckmark: false,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: InputBorder.none,
      isDense: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF283B51) : Calm.deep,
      contentTextStyle:
          const TextStyle(fontFamily: 'Inter', color: Colors.white),
      actionTextColor: dark ? const Color(0xFF8FB8E0) : const Color(0xFFBFD6EC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    splashFactory: InkSparkle.splashFactory,
  );
}

/// Colour for a priority flag (null = no flag).
Color? priorityColor(int index, ColorScheme scheme) => switch (index) {
      3 => Calm.amber,
      2 => scheme.primary,
      1 => scheme.outline,
      _ => null,
    };
