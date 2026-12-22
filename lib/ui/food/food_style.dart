import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/nutrition.dart';

/// The food journal's own color: a warm peach.
const foodColor = Color(0xFFEE8A5B);

Color nutrientColor(String key, ColorScheme scheme) => switch (key) {
  'kcal' => foodColor,
  'protein' => const Color(0xFF5B8DEF),
  'carbs' => const Color(0xFFE9A93A),
  'fat' => const Color(0xFFD9708F),
  'fiber' => const Color(0xFF4FA37C),
  'sugar' || 'added_sugar' => const Color(0xFFB57BD6),
  'sodium' => const Color(0xFF6C8EA8),
  _ => scheme.primary,
};

String amountWithUnit(double v, Nutrient n) =>
    '${formatNutrient(v)}${n.unit == 'kcal' ? '' : ' ${n.unit}'}';

/// The calorie ring: eaten so far against the goal, the middle says how
/// many are left (or over).
class CalorieRing extends StatelessWidget {
  const CalorieRing({
    super.key,
    required this.eaten,
    required this.goal,
    this.size = 120,
  });

  final double eaten;
  final double goal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final left = goal - eaten;
    final over = left < 0;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: goal <= 0 ? 0 : eaten / goal),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutBack,
      builder: (context, v, _) => CustomPaint(
        size: Size.square(size),
        painter: _Ring(
          v,
          over ? scheme.error : foodColor,
          foodColor.withValues(alpha: 0.16),
          size * 0.09,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                formatNutrient(left.abs()),
                style: TextStyle(
                  fontSize: size * 0.2,
                  fontWeight: FontWeight.w800,
                  color: over ? scheme.error : null,
                  height: 1.1,
                ),
              ),
              Text(
                over ? 'kcal over' : 'kcal left',
                style: TextStyle(
                  fontSize: size * 0.1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.value, this.color, this.track, this.stroke);
  final double value;
  final Color color, track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(0, 0, size.width, size.height).deflate(stroke / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    final v = value.clamp(0.0, 1.0);
    if (v > 0) {
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v, false, p..color = color);
    }
  }

  @override
  bool shouldRepaint(_Ring o) => o.value != value || o.color != color;
}

/// "Protein  42 / 50 g" with a bar.
class NutrientBar extends StatelessWidget {
  const NutrientBar({
    super.key,
    required this.nutrient,
    required this.value,
    required this.goal,
    this.dense = false,
  });

  final Nutrient nutrient;
  final double value;
  final double goal;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = nutrientColor(nutrient.key, scheme);
    final frac = goal <= 0 ? 0.0 : value / goal;
    final over = nutrient.kind == GoalKind.limit && frac > 1;
    final met = nutrient.kind == GoalKind.reach && frac >= 1;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 3 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  nutrient.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: dense ? 12.5 : 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (met)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(Icons.check_circle_rounded, size: 14, color: c),
                ),
              Text(
                '${formatNutrient(value)} / ${amountWithUnit(goal, nutrient)}',
                style: TextStyle(
                  fontSize: dense ? 12 : 13,
                  color: over ? scheme.error : scheme.onSurfaceVariant,
                  fontWeight: over ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: frac.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: dense ? 6 : 8,
                color: over ? scheme.error : c,
                backgroundColor: c.withValues(alpha: 0.15),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
