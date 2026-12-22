import 'package:material_ui/material_ui.dart';

/// Note card colours (soft; mixed into the surface so they suit dark mode).
const noteColors = <int>[
  0xFF7FA7CF, // blue
  0xFF5FB3B3, // teal
  0xFF7DB38A, // green
  0xFFCCAA5E, // yellow
  0xFFD9967A, // peach
  0xFFC98FB5, // pink
  0xFF8C7FC9, // violet
  0xFF9AA5B1, // grey
];

/// A note's background: its colour washed into the card colour.
Color noteTint(BuildContext context, int? color) {
  final scheme = Theme.of(context).colorScheme;
  final base = scheme.surfaceContainerLowest;
  if (color == null) return base;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    Color(color).withValues(alpha: dark ? 0.22 : 0.2),
    base,
  );
}

/// Bottom sheet of note colours. Returns -1 for "none", null if dismissed.
Future<int?> pickNoteColor(BuildContext context, int? current) =>
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        Widget dot(int? c) {
          final selected = c == current;
          return Semantics(
            button: true,
            selected: selected,
            label: c == null ? 'No colour' : 'Colour',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(context, c ?? -1),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c == null ? scheme.surfaceContainerLowest : Color(c),
                  border: Border.all(
                    color: selected ? scheme.onSurface : scheme.outlineVariant,
                    width: selected ? 3 : 1,
                  ),
                ),
                child: c == null
                    ? Icon(
                        Icons.format_color_reset_outlined,
                        color: scheme.onSurfaceVariant,
                      )
                    : selected
                    ? const Icon(Icons.check_rounded, color: Colors.white)
                    : null,
              ),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Note colour',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [dot(null), for (final c in noteColors) dot(c)],
                ),
              ],
            ),
          ),
        );
      },
    );
