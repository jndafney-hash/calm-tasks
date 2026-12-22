import 'package:material_ui/material_ui.dart';

import 'bouncy.dart';

/// Today's three views each have their own color (tab and New button).
Color todayModeColor(String mode) => switch (mode) {
  'projects' => const Color(0xFF8A6CC8),
  'appointments' => const Color(0xFFE07B5F),
  _ => const Color(0xFF4A7FC1),
};

/// The big rounded "New …" button (New task, New hobby, New appointment,
/// New idea, Write a test case).
class BigAddButton extends StatelessWidget {
  const BigAddButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: color ?? scheme.primary,
          foregroundColor: color == null ? scheme.onPrimary : Colors.white,
          minimumSize: const Size(0, 48),
          shape: const StadiumBorder(),
        ),
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}
