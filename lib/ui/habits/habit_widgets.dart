import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'amount_dialog.dart';
import 'habit_style.dart';

/// A ring that fills with [value] (0..1).
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.color,
    this.size = 56,
    this.stroke = 4,
    this.track,
    this.child,
  });

  final double value;
  final Color color;
  final double size;
  final double stroke;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => CustomPaint(
        painter: _RingPainter(
          v,
          color,
          track ?? color.withValues(alpha: 0.16),
          stroke,
        ),
        child: child,
      ),
      child: Center(child: child),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);
  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, math.pi * 2, false, p..color = track);
    if (value > 0) {
      canvas.drawArc(
        r,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        p..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.value != value || o.color != color || o.track != track;
}

/// Round check-in button: icon in the habit's colour, a ring that fills,
/// the name below. Tap = done / +1; long-press = enter an amount.
class HabitButton extends StatelessWidget {
  const HabitButton({
    super.key,
    required this.habit,
    required this.day,
    this.size = 60,
    this.enabled = true,
  });

  final Habit habit;
  final DateTime day;
  final double size;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = Color(habit.color);
    final value = store.habits.valueOn(habit.id, day);
    final done = value >= habit.goal;
    final fraction = habit.isAmount ? value / habit.goal : (done ? 1.0 : 0.0);

    return Semantics(
      button: true,
      label:
          '${habit.name}, ${habit.isAmount
              ? '${formatAmount(value)} of ${formatAmount(habit.goal)} ${habit.unit}'
              : done
              ? 'done'
              : 'not done'}',
      child: SizedBox(
        width: size + 20,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: enabled ? () => store.tapHabit(habit, day) : null,
              onLongPress: enabled && habit.isAmount
                  ? () => showAmountDialog(context, habit, day)
                  : null,
              child: ProgressRing(
                value: fraction,
                color: color,
                size: size,
                stroke: 4,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: size - 14,
                  height: size - 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? color : color.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    done ? Icons.check_rounded : habitIcon(habit),
                    color: done ? Colors.white : color,
                    size: size * 0.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              habit.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            if (habit.isAmount)
              Text(
                '${formatAmount(value)}/${formatAmount(habit.goal)}',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}

/// A row of [HabitButton]s for [day] (Today, the calendar's Day view).
/// Days after today can't be ticked.
class HabitStrip extends StatelessWidget {
  const HabitStrip({super.key, required this.day, this.onSeeAll});

  final DateTime day;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final firstWeekday = firstWeekdayOf(context);
    final due = store.habits.dueList(day, firstWeekday: firstWeekday);
    if (due.isEmpty) return const SizedBox.shrink();
    final done = due.where((h) => store.habits.doneOn(h, day)).length;
    final future = dayOf(day).isAfter(dayOf(store.now));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 12, 4),
          child: Row(
            children: [
              Text('HABITS', style: text.titleSmall),
              const SizedBox(width: 8),
              Text(
                '$done/${due.length}',
                style: text.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              if (onSeeAll != null)
                TextButton(
                  onPressed: onSeeAll,
                  child: const Text('All habits'),
                ),
            ],
          ),
        ),
        SizedBox(
          height: due.any((h) => h.isAmount) ? 112 : 98,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: due.length,
            separatorBuilder: (_, _) => const SizedBox(width: 2),
            itemBuilder: (_, i) => Opacity(
              opacity: future ? 0.5 : 1,
              child: HabitButton(habit: due[i], day: day, enabled: !future),
            ),
          ),
        ),
      ],
    );
  }
}

/// The locale's first day of the week, as a DateTime weekday.
int firstWeekdayOf(BuildContext context) {
  final idx = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return idx == 0 ? DateTime.sunday : idx;
}
