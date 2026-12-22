import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/habits.dart';
import '../store_scope.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';

/// Today's big card for a "glass" habit (water): a glass that fills as you
/// tap + Glass, with a ripple each time and a cheer at the goal.
/// Long-press for a note or a typed total.
class WaterCard extends StatelessWidget {
  const WaterCard({super.key, required this.habit, required this.day});

  final Habit habit;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(habit.color);
    final value = store.habits.valueOn(habit.id, day);
    final goal = habit.goal;
    final done = value >= goal;
    final left = goal - value;
    final unit = habit.unit.isEmpty ? 'glasses' : habit.unit;
    final stepLabel = habit.unit.isEmpty || habit.unit.startsWith('glass')
        ? 'Glass'
        : '${formatAmount(habit.step)} ${habit.unit}';

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: () => showLogSheet(context, habit, day),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.10),
                color.withValues(alpha: 0.02),
              ],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          child: Row(
            children: [
              Semantics(
                label:
                    '${habit.name}: ${formatAmount(value)} of ${formatAmount(goal)} $unit',
                child: WaterGlass(
                  fraction: goal <= 0 ? 0 : value / goal,
                  marks: goal / habit.step <= 12
                      ? (goal / habit.step).round()
                      : 0,
                  color: color,
                  width: 74,
                  height: 104,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.name.toUpperCase(),
                      style: text.labelMedium?.copyWith(
                        color: color,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatAmount(value),
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          TextSpan(
                            text: ' / ${formatAmount(goal)} $unit',
                            style: text.titleMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        key: ValueKey(done),
                        done
                            ? value > goal
                                  ? 'Goal reached · ${formatAmount(value - goal)} extra'
                                  : 'Goal reached · nicely done'
                            : '${formatAmount(left)} to go',
                        style: text.bodyMedium?.copyWith(
                          color: done ? color : scheme.onSurfaceVariant,
                          fontWeight: done ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => habitTap(context, habit, day),
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              shape: const StadiumBorder(),
                              minimumSize: const Size(0, 46),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(stepLabel),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Take one off',
                          onPressed: value > 0
                              ? () => store.undoLastAmount(habit, day)
                              : null,
                          icon: const Icon(Icons.undo_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A glass with water at [fraction] (0..1, more is full). Each change
/// animates the level and sends a ripple across the surface.
class WaterGlass extends StatefulWidget {
  const WaterGlass({
    super.key,
    required this.fraction,
    required this.color,
    this.marks = 0,
    this.width = 74,
    this.height = 104,
  });

  final double fraction;
  final Color color;

  /// Level marks up the side (one per glass), 0 for none.
  final int marks;
  final double width;
  final double height;

  @override
  State<WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<WaterGlass>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );
  late double _from = widget.fraction.clamp(0.0, 1.0);

  @override
  void didUpdateWidget(WaterGlass old) {
    super.didUpdateWidget(old);
    if (old.fraction != widget.fraction) {
      _from = _level(old.fraction);
      _c.forward(from: 0);
    }
  }

  double _level(double f) {
    final t = Curves.easeOutCubic.transform(_c.value);
    final target = f.clamp(0.0, 1.0);
    return _from + (target - _from) * t;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => CustomPaint(
      size: Size(widget.width, widget.height),
      painter: _GlassPainter(
        level: _level(widget.fraction),
        ripple: 1 - _c.value,
        phase: _c.value * math.pi * 4,
        color: widget.color,
        marks: widget.marks,
      ),
    ),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter({
    required this.level,
    required this.ripple,
    required this.phase,
    required this.color,
    required this.marks,
  });

  final double level;
  final double ripple;
  final double phase;
  final Color color;
  final int marks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const inset = 3.0;
    final top = inset, bottom = h - inset;
    final topL = inset, topR = w - inset;
    final botL = w * 0.17, botR = w * 0.83;

    final glass = Path()
      ..moveTo(topL, top)
      ..lineTo(botL, bottom - 8)
      ..quadraticBezierTo(botL + 1, bottom, botL + 9, bottom)
      ..lineTo(botR - 9, bottom)
      ..quadraticBezierTo(botR - 1, bottom, botR, bottom - 8)
      ..lineTo(topR, top);

    // Water.
    final inner = top + 6;
    final surface = bottom - (bottom - inner) * level;
    if (level > 0.001) {
      canvas.save();
      canvas.clipPath(Path.from(glass)..close());
      final amp = 1.6 + 3.2 * ripple;
      final water = Path()..moveTo(0, surface);
      for (var x = 0.0; x <= w; x += 2) {
        water.lineTo(x, surface + math.sin(x / w * math.pi * 2 + phase) * amp);
      }
      water
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        water,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.55),
              color.withValues(alpha: 0.9),
            ],
          ).createShader(Rect.fromLTWH(0, surface, w, h - surface)),
      );
      // A few bubbles rising after a sip is added.
      if (ripple > 0.05) {
        final bubble = Paint()
          ..color = Colors.white.withValues(alpha: 0.55 * ripple);
        for (var i = 0; i < 4; i++) {
          final x = w * (0.32 + 0.12 * i);
          final rise = ((1 - ripple) + i * 0.13) % 1;
          final y = bottom - (bottom - surface) * rise;
          if (y > surface + 4) {
            canvas.drawCircle(Offset(x, y), 2.0 + i % 2, bubble);
          }
        }
      }
      canvas.restore();
    }

    // Level marks.
    if (marks > 1) {
      final mp = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < marks; i++) {
        final y = bottom - (bottom - inner) * i / marks;
        final t = (y - top) / (bottom - top);
        final left = topL + (botL - topL) * t;
        canvas.drawLine(Offset(left + 4, y), Offset(left + 10, y), mp);
      }
    }

    // The glass itself and a highlight.
    canvas.drawPath(
      glass,
      Paint()
        ..color = color.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.74, top + 10),
      Offset(w * 0.69, bottom - 18),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlassPainter o) =>
      o.level != level ||
      o.ripple != ripple ||
      o.phase != phase ||
      o.color != color ||
      o.marks != marks;
}
