import 'package:material_ui/material_ui.dart';

import '../../core/habits.dart';
import '../../data/task_store.dart';

/// Icons by [Habit.icon] / [HabitCategory.icon] index (stored: only
/// append).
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
  // Build 8 additions (append only).
  Icons.shower_outlined,
  Icons.clean_hands_outlined,
  Icons.face_outlined,
  Icons.soap_outlined,
  Icons.health_and_safety_outlined,
  Icons.monitor_heart_outlined,
  Icons.vaccines_outlined,
  Icons.healing_outlined,
  Icons.visibility_outlined,
  Icons.monitor_weight_outlined,
  Icons.directions_bike_rounded,
  Icons.pool_rounded,
  Icons.sports_gymnastics_rounded,
  Icons.sports_tennis_rounded,
  Icons.sports_basketball_rounded,
  Icons.sports_soccer_rounded,
  Icons.hiking_rounded,
  Icons.rowing_rounded,
  Icons.sports_martial_arts_rounded,
  Icons.downhill_skiing_rounded,
  Icons.stairs_outlined,
  Icons.accessibility_new_rounded,
  Icons.timer_outlined,
  Icons.local_cafe_outlined,
  Icons.emoji_food_beverage_outlined,
  Icons.eco_outlined,
  Icons.egg_outlined,
  Icons.bakery_dining_outlined,
  Icons.lunch_dining_outlined,
  Icons.ramen_dining_outlined,
  Icons.icecream_outlined,
  Icons.no_food_outlined,
  Icons.local_drink_outlined,
  Icons.set_meal_outlined,
  Icons.kitchen_outlined,
  Icons.cookie_outlined,
  Icons.smoke_free_rounded,
  Icons.school_outlined,
  Icons.translate_rounded,
  Icons.lightbulb_outline_rounded,
  Icons.edit_note_rounded,
  Icons.auto_stories_outlined,
  Icons.headphones_rounded,
  Icons.mic_none_rounded,
  Icons.piano_outlined,
  Icons.calculate_outlined,
  Icons.science_outlined,
  Icons.work_outline_rounded,
  Icons.laptop_rounded,
  Icons.language_rounded,
  Icons.psychology_outlined,
  Icons.sentiment_satisfied_alt_rounded,
  Icons.wb_sunny_outlined,
  Icons.nightlight_outlined,
  Icons.park_outlined,
  Icons.local_florist_outlined,
  Icons.pets_rounded,
  Icons.volunteer_activism_outlined,
  Icons.phone_disabled_outlined,
  Icons.air_rounded,
  Icons.cleaning_services_outlined,
  Icons.bed_outlined,
  Icons.local_laundry_service_outlined,
  Icons.yard_outlined,
  Icons.savings_outlined,
  Icons.attach_money_rounded,
  Icons.shopping_cart_outlined,
  Icons.call_outlined,
  Icons.groups_outlined,
  Icons.family_restroom_rounded,
  Icons.cake_outlined,
  Icons.star_outline_rounded,
  Icons.flag_outlined,
  Icons.camera_alt_outlined,
  Icons.palette_outlined,
  Icons.sports_esports_outlined,
  Icons.directions_car_outlined,
  Icons.water_drop_rounded,
  // Hygiene card additions (append only).
  Icons.face_retouching_natural_outlined,
  Icons.gesture_rounded,
  Icons.bathtub_outlined,
  Icons.content_cut_outlined,
];

/// The icon picker's groups (any icon of [habitIcons], in any order).
const habitIconGroups = <(String, List<IconData>)>[
  (
    'Health & care',
    [
      Icons.spa_outlined,
      Icons.shower_outlined,
      Icons.bathtub_outlined,
      Icons.face_retouching_natural_outlined,
      Icons.gesture_rounded,
      Icons.content_cut_outlined,
      Icons.clean_hands_outlined,
      Icons.face_outlined,
      Icons.soap_outlined,
      Icons.brush_outlined,
      Icons.medication_outlined,
      Icons.vaccines_outlined,
      Icons.healing_outlined,
      Icons.health_and_safety_outlined,
      Icons.monitor_heart_outlined,
      Icons.favorite_border_rounded,
      Icons.visibility_outlined,
      Icons.bedtime_outlined,
      Icons.monitor_weight_outlined,
    ],
  ),
  (
    'Fitness',
    [
      Icons.directions_run_rounded,
      Icons.directions_walk_rounded,
      Icons.fitness_center_rounded,
      Icons.directions_bike_rounded,
      Icons.pool_rounded,
      Icons.hiking_rounded,
      Icons.rowing_rounded,
      Icons.sports_gymnastics_rounded,
      Icons.accessibility_new_rounded,
      Icons.sports_martial_arts_rounded,
      Icons.sports_tennis_rounded,
      Icons.sports_basketball_rounded,
      Icons.sports_soccer_rounded,
      Icons.downhill_skiing_rounded,
      Icons.stairs_outlined,
      Icons.timer_outlined,
    ],
  ),
  (
    'Food & drink',
    [
      Icons.water_drop_outlined,
      Icons.water_drop_rounded,
      Icons.local_drink_outlined,
      Icons.local_cafe_outlined,
      Icons.emoji_food_beverage_outlined,
      Icons.restaurant_rounded,
      Icons.eco_outlined,
      Icons.egg_outlined,
      Icons.set_meal_outlined,
      Icons.lunch_dining_outlined,
      Icons.ramen_dining_outlined,
      Icons.bakery_dining_outlined,
      Icons.kitchen_outlined,
      Icons.cookie_outlined,
      Icons.icecream_outlined,
      Icons.no_food_outlined,
      Icons.no_drinks_outlined,
      Icons.smoke_free_rounded,
    ],
  ),
  (
    'Learning & work',
    [
      Icons.menu_book_rounded,
      Icons.auto_stories_outlined,
      Icons.school_outlined,
      Icons.translate_rounded,
      Icons.language_rounded,
      Icons.lightbulb_outline_rounded,
      Icons.edit_note_rounded,
      Icons.headphones_rounded,
      Icons.mic_none_rounded,
      Icons.music_note_rounded,
      Icons.piano_outlined,
      Icons.calculate_outlined,
      Icons.science_outlined,
      Icons.code_rounded,
      Icons.laptop_rounded,
      Icons.work_outline_rounded,
    ],
  ),
  (
    'Mind',
    [
      Icons.self_improvement_rounded,
      Icons.psychology_outlined,
      Icons.air_rounded,
      Icons.sentiment_satisfied_alt_rounded,
      Icons.wb_sunny_outlined,
      Icons.nightlight_outlined,
      Icons.park_outlined,
      Icons.local_florist_outlined,
      Icons.pets_rounded,
      Icons.volunteer_activism_outlined,
      Icons.phone_disabled_outlined,
    ],
  ),
  (
    'Home & life',
    [
      Icons.check_rounded,
      Icons.cleaning_services_outlined,
      Icons.bed_outlined,
      Icons.local_laundry_service_outlined,
      Icons.yard_outlined,
      Icons.savings_outlined,
      Icons.attach_money_rounded,
      Icons.shopping_cart_outlined,
      Icons.call_outlined,
      Icons.groups_outlined,
      Icons.family_restroom_rounded,
      Icons.cake_outlined,
      Icons.star_outline_rounded,
      Icons.flag_outlined,
      Icons.camera_alt_outlined,
      Icons.palette_outlined,
      Icons.sports_esports_outlined,
      Icons.directions_car_outlined,
    ],
  ),
];

IconData habitIcon(Habit h) =>
    habitIcons[h.icon.clamp(0, habitIcons.length - 1)];

/// Default colors for new habits and categories (any color works).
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

/// Starting points for a first habit. [category] names a default
/// category; its fields come along.
class HabitIdea {
  const HabitIdea(
    this.name,
    this.icon,
    this.color, {
    this.kind = HabitKind.check,
    this.target = 1,
    this.unit = '',
    this.category,
    this.glass = false,
  });
  final String name;
  final int icon;
  final int color;
  final HabitKind kind;
  final double target;
  final String unit;
  final String? category;
  final bool glass;
}

const habitIdeas = [
  HabitIdea(
    'Drink water',
    1,
    0xFF5B8DB8,
    kind: HabitKind.amount,
    target: 8,
    unit: 'glasses',
    category: 'Nutrition',
    glass: true,
  ),
  HabitIdea('Run', 3, 0xFF7DB38A, category: 'Fitness'),
  HabitIdea('Read', 2, 0xFF8C7FC9, category: 'Education'),
  HabitIdea('Wash face', 5, 0xFF5FB3B3, category: 'Hygiene'),
  HabitIdea('Meditate', 4, 0xFF7FA7CF, category: 'Mind'),
  HabitIdea('Take vitamins', 7, 0xFFD9967A, category: 'Nutrition'),
];

/// Adds the "Drink water" glass habit (8 glasses), which puts the water
/// card on Today (build 273: one tap after starting fresh).
Future<void> addWaterHabit(TaskStore store) async {
  if (store.habits.active.any(isWaterHabit)) return;
  final idea = habitIdeas.first;
  await store.addHabit(
    Habit(
      id: 0,
      name: idea.name,
      icon: idea.icon,
      color: idea.color,
      kind: idea.kind,
      target: idea.target,
      unit: idea.unit,
      glass: true,
      createdAt: store.now,
    ),
  );
}

/// Shown as the water glass card on Today: marked as a glass, or an amount
/// habit about water ("Drink water", made by hand) (build 273).
bool isWaterHabit(Habit h) =>
    h.isAmount && (h.glass || h.name.toLowerCase().contains('water'));
