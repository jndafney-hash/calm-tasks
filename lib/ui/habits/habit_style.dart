import 'package:material_ui/material_ui.dart';

import '../../core/habits.dart';

/// Icons by [Habit.icon] index (stored: only append; keep
/// [habitIconCount] in step).
const habitIcons = <IconData>[
  Icons.check_rounded,
  Icons.water_drop_outlined,
  Icons.menu_book_rounded,
  Icons.directions_run_rounded,
  Icons.self_improvement_rounded,
  Icons.spa_outlined,
  Icons.bedtime_outlined,
  Icons.medication_outlined,
  Icons.fitness_center_rounded,
  Icons.restaurant_rounded,
  Icons.music_note_rounded,
  Icons.code_rounded,
  Icons.favorite_border_rounded,
  Icons.brush_outlined,
  Icons.directions_walk_rounded,
  Icons.no_drinks_outlined,
];

IconData habitIcon(Habit h) =>
    habitIcons[h.icon.clamp(0, habitIcons.length - 1)];

/// Soft colours for habits (the list palette works too).
const habitColors = <int>[
  0xFF5B8DB8,
  0xFF5FB3B3,
  0xFF7FA7CF,
  0xFF8C7FC9,
  0xFFC98FB5,
  0xFFD9967A,
  0xFFCCAA5E,
  0xFF7DB38A,
  0xFF4F7CA8,
  0xFF6E8B9E,
];

/// Starting points for a first habit.
class HabitIdea {
  const HabitIdea(
    this.name,
    this.icon,
    this.color, {
    this.kind = HabitKind.check,
    this.target = 1,
    this.unit = '',
  });
  final String name;
  final int icon;
  final int color;
  final HabitKind kind;
  final double target;
  final String unit;
}

const habitIdeas = [
  HabitIdea(
    'Drink water',
    1,
    0xFF5B8DB8,
    kind: HabitKind.amount,
    target: 8,
    unit: 'glasses',
  ),
  HabitIdea(
    'Read',
    2,
    0xFF8C7FC9,
    kind: HabitKind.amount,
    target: 20,
    unit: 'pages',
  ),
  HabitIdea('Wash face', 5, 0xFF5FB3B3),
  HabitIdea('Meditate', 4, 0xFF7FA7CF),
  HabitIdea('Walk', 14, 0xFF7DB38A),
  HabitIdea('Take vitamins', 7, 0xFFD9967A),
];
