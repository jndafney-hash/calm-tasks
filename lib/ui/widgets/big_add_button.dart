import 'package:material_ui/material_ui.dart';

import 'bouncy.dart';

/// Today's three views each have their own color (tab and New button).
Color todayModeColor(String mode) => switch (mode) {
  'projects' => const Color(0xFF4E8F5B),
  'appointments' => const Color(0xFFE07B5F),
  _ => const Color(0xFF4A7FC1),
};

/// The whole Today page takes its view's color (deeper primary, tinted
/// surfaces), so Tasks, Projects and Appointments look clearly apart.
ThemeData modeShade(ThemeData base, Color color) {
  final s = base.colorScheme;
  final dark = base.brightness == Brightness.dark;
  final primary = dark ? Color.lerp(color, Colors.white, 0.2)! : color;
  Color tint(Color c, double a) =>
      Color.alphaBlend(color.withValues(alpha: a), c);
  return base.copyWith(
    colorScheme: s.copyWith(
      primary: primary,
      onPrimary: dark ? Colors.black : Colors.white,
      secondary: primary,
      surface: tint(s.surface, dark ? 0.12 : 0.10),
      surfaceContainerLowest: tint(
        s.surfaceContainerLowest,
        dark ? 0.06 : 0.03,
      ),
      surfaceContainerLow: tint(s.surfaceContainerLow, dark ? 0.12 : 0.10),
      surfaceContainer: tint(s.surfaceContainer, dark ? 0.14 : 0.12),
      surfaceContainerHigh: tint(s.surfaceContainerHigh, dark ? 0.16 : 0.14),
      secondaryContainer: tint(s.secondaryContainer, 0.20),
    ),
  );
}

/// The big rounded "New …" button (New task, New hobby, New appointment,
/// New idea, Write a test case).
class BigAddButton extends StatelessWidget {
  const BigAddButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? color;

  /// Text and icon color (default white on [color]).
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color ?? scheme.primary,
          foregroundColor:
              foreground ?? (color == null ? scheme.onPrimary : Colors.white),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: const StadiumBorder(),
        ),
        icon: Icon(icon),
        // Fits narrow spaces (three in a row) without wrapping.
        label: FittedBox(child: Text(label, maxLines: 1)),
      ),
    );
  }
}
