import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'log_sheet.dart';
import 'water_card.dart';
import 'habit_style.dart';
import '../widgets/bouncy.dart';
import 'fitness_card.dart';
import 'routine_card.dart';
import 'edit_habit_screen.dart';
import '../widgets/bubble_card.dart';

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

/// What a tap on a habit does everywhere: habits with fields open the log
/// sheet; amount habits add one step (with Undo); others flip done.
Future<void> habitTap(BuildContext context, Habit habit, DateTime day) async {
  final store = StoreScope.read(context);
  if (habit.hasMeasures) return showLogSheet(context, habit, day);
  final messenger = ScaffoldMessenger.maybeOf(context);
  await store.tapHabit(habit, day);
  if (habit.isAmount && messenger != null) {
    final total = store.habits.valueOn(habit.id, day);
    final unit = habit.unit.isEmpty ? '' : ' ${habit.unit}';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(
            '${habit.name}: ${formatAmount(total)} of '
            '${formatAmount(habit.goal)}$unit',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => store.undoLastAmount(habit, day),
          ),
        ),
      );
  }
}

/// Long-press on a habit: log with fields and a note.
Future<void> habitLongPress(BuildContext context, Habit habit, DateTime day) =>
    showLogSheet(context, habit, day);

/// Round check-in button: icon in the habit's color, a ring that fills,
/// the name below. Tap = done / +1 / log; long-press = log with a note.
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => habitTap(context, habit, day) : null,
        onLongPress: enabled ? () => habitLongPress(context, habit, day) : null,
        child: Bouncy(
          child: SizedBox(
            width: size + 30,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ProgressRing(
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
                    // Habits with fields open a log form: say so.
                    if (habit.hasMeasures)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.surface, width: 2),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                // Two lines, so names like "Morning stretch" read in full.
                Text(
                  habit.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                if (habit.isAmount)
                  Text(
                    '${formatAmount(value)}/${formatAmount(habit.goal)}',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of [HabitButton]s for [day] (Today, the calendar's Day view).
/// Days after today can't be ticked.
class HabitStrip extends StatelessWidget {
  const HabitStrip({
    super.key,
    required this.day,
    this.onSeeAll,
    this.waterCards = false,
  });

  final DateTime day;
  final VoidCallback? onSeeAll;

  /// Show glass habits (water) as big [WaterCard]s above the row.
  final bool waterCards;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final firstWeekday = firstWeekdayOf(context);
    final due = store.habits.dueList(day, firstWeekday: firstWeekday);
    // Build 273: no water habit yet → one tap brings the water card back.
    final offerWater =
        waterCards &&
        !dayOf(day).isAfter(dayOf(store.now)) &&
        !store.habits.active.any(isWaterHabit);
    final waterChip = ActionChip(
      key: const ValueKey('add-water'),
      avatar: const Text('💧'),
      label: const Text('Add the water card'),
      onPressed: () => addWaterHabit(store),
    );
    if (due.isEmpty) {
      // No habits today: still offer the hygiene card on Today.
      if (!waterCards || (todayCardIds(store).isNotEmpty && !offerWater)) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Wrap(
            spacing: 8,
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.bubble_chart_outlined,
                  color: scheme.primary,
                ),
                label: const Text('Add a hygiene routine'),
                onPressed: () => showHygieneSetup(context),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.directions_run_rounded,
                  color: scheme.primary,
                ),
                label: const Text('Add fitness'),
                onPressed: () => showFitnessSetup(context),
              ),
              if (offerWater) waterChip,
            ],
          ),
        ),
      );
    }
    final done = due.where((h) => store.habits.doneOn(h, day)).length;
    final future = dayOf(day).isAfter(dayOf(store.now));
    final glasses = waterCards && !future
        ? due.where((h) => isWaterHabit(h)).toList()
        : const <Habit>[];
    // Categories with their own card (hygiene) on Today.
    final cardIds = waterCards && !future
        ? todayCardIds(store).toSet()
        : const <int>{};
    final cards = [
      for (final c in store.categories)
        if ((cardIds.contains(c.id) ||
                // A Fitness category always gets its card (build 193).
                (waterCards && !future && isFitnessCategory(c))) &&
            due.any((h) => h.categoryId == c.id && !glasses.contains(h)))
          c,
    ];
    final row = due
        .where(
          (h) =>
              !glasses.contains(h) && !cards.any((c) => c.id == h.categoryId),
        )
        .toList();
    // On Today everything folds away under HABITS, circles too (231).
    final folded = waterCards && store.pref('home.collapsed.habits') == '1';
    final today = waterCards && !future;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 12, 4),
          child: Row(
            children: [
              if (waterCards)
                FoldChevron(
                  key: const ValueKey('fold-habits'),
                  folded: folded,
                  onTap: () => store.setPref(
                    'home.collapsed.habits',
                    folded ? '0' : '1',
                  ),
                  child: Text('HABITS', style: text.titleSmall),
                )
              else
                Text('HABITS', style: text.titleSmall),
              const SizedBox(width: 8),
              Text(
                '$done/${due.length}',
                style: text.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              if (waterCards && !cards.any((c) => !isFitnessCategory(c)))
                IconButton(
                  tooltip: 'Add a hygiene card',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showHygieneSetup(context),
                  icon: Icon(
                    Icons.bubble_chart_outlined,
                    color: scheme.primary,
                  ),
                ),
              if (waterCards && !future && !cards.any(isFitnessCategory))
                IconButton(
                  key: const ValueKey('add-fitness-card'),
                  tooltip: 'Add a fitness card',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showFitnessSetup(context),
                  icon: Icon(
                    Icons.directions_run_rounded,
                    color: scheme.primary,
                  ),
                ),
              // Today: no "All habits" (build 231); Add habit ends the row.
              if (onSeeAll != null && !waterCards)
                Flexible(
                  child: TextButton(
                    onPressed: onSeeAll,
                    child: const Text(
                      'All habits',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          ),
        ),

        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: folded
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final g in glasses) WaterCard(habit: g, day: day),
                    for (final c in cards)
                      if (isFitnessCategory(c))
                        FitnessCard(
                          key: ValueKey('fitness-${c.id}'),
                          category: c,
                          day: day,
                        )
                      else
                        RoutineCard(category: c, day: day),
                    // Habits without a card of their own: at the bottom of
                    // the section, ending with Add habit; lots of them
                    // gather into one card (build 231).
                    if (today && row.length > looseCardAfter)
                      LooseHabitsCard(habits: row, day: day)
                    else if (today)
                      SizedBox(
                        key: const ValueKey('other-habits'),
                        height: row.any((h) => h.isAmount) ? 124 : 110,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.fromLTRB(
                            14,
                            glasses.isEmpty && cards.isEmpty ? 0 : 10,
                            14,
                            0,
                          ),
                          itemCount: row.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(width: 2),
                          itemBuilder: (_, i) => i == row.length
                              ? const AddHabitCircle()
                              : HabitButton(habit: row[i], day: day),
                        ),
                      ),
                  ],
                ),
        ),
        if (waterCards &&
            !future &&
            !folded &&
            !cards.any(isFitnessCategory) &&
            store.pref('fitness.offer') != 'no')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                key: const ValueKey('offer-fitness'),
                shape: const StadiumBorder(),
                avatar: Icon(
                  Icons.directions_run_rounded,
                  color: scheme.primary,
                ),
                label: const Text('Add the Fitness card'),
                onPressed: () => showFitnessSetup(context),
                onDeleted: () => store.setPref('fitness.offer', 'no'),
                deleteButtonTooltipMessage: 'Hide this',
              ),
            ),
          ),
        if (row.isNotEmpty && !today)
          SizedBox(
            height: row.any((h) => h.isAmount) ? 128 : 114,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                14,
                folded || (glasses.isEmpty && cards.isEmpty) ? 0 : 10,
                14,
                0,
              ),
              itemCount: row.length,
              separatorBuilder: (_, _) => const SizedBox(width: 2),
              itemBuilder: (_, i) => Opacity(
                opacity: future ? 0.5 : 1,
                child: HabitButton(habit: row[i], day: day, enabled: !future),
              ),
            ),
          ),
      ],
    );
  }
}

/// A section title you tap to fold or unfold, with a turning chevron.
class FoldChevron extends StatelessWidget {
  const FoldChevron({
    super.key,
    required this.folded,
    required this.onTap,
    required this.child,
  });
  final bool folded;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          const SizedBox(width: 2),
          AnimatedRotation(
            turns: folded ? -0.25 : 0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: Icon(
              Icons.expand_more_rounded,
              size: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The locale's first day of the week, as a DateTime weekday.
int firstWeekdayOf(BuildContext context) {
  final idx = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return idx == 0 ? DateTime.sunday : idx;
}

/// One log in a line: "1.2 mi · 11:40 · 9:43 /mi", "+1 glass", "Atomic
/// Habits · 30 min".
String entrySummary(Habit h, HabitEntry e) {
  final pace = Pace.of(h.measures);
  final secs = pace?.secondsPer(e);
  return [
    if (h.isAmount && e.amount != 0)
      '+${formatAmount(e.amount)} '
              '${h.glass && h.unit.isEmpty ? 'glass' : unitFor(e.amount, h.unit)}'
          .trim(),
    for (final m in h.measures)
      if (e.values[m.id] != null) formatMeasure(m, e.values[m.id]),
    if (secs != null) pace!.format(secs),
  ].join(' · ');
}

/// More loose habits than this on Today: they get one card (build 231).
const looseCardAfter = 6;

/// The dashed "+ Add habit" circle that ends the loose habits.
class AddHabitCircle extends StatelessWidget {
  const AddHabitCircle({super.key, this.size = 52});
  final double size;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF5E8F5F);
    return Bouncy(
      child: InkWell(
        key: const ValueKey('add-habit-circle'),
        customBorder: const CircleBorder(),
        onTap: () => Navigator.of(context).push(EditHabitScreen.route()),
        child: SizedBox(
          width: 84,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 4),
              CustomPaint(
                painter: _DashedCircle(green),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: const Icon(Icons.add_rounded, color: green, size: 28),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Add habit',
                maxLines: 1,
                style: TextStyle(
                  color: green,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedCircle extends CustomPainter {
  _DashedCircle(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 1.5;
    canvas.drawCircle(c, r, Paint()..color = color.withValues(alpha: 0.08));
    final p = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    const n = 18;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        a,
        math.pi / n,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}

/// Lots of loose habits on Today: one card with a count and a grid of
/// circles, ending with Add habit (like the Hygiene card).
class LooseHabitsCard extends StatelessWidget {
  const LooseHabitsCard({super.key, required this.habits, required this.day});
  final List<Habit> habits;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final done = habits.where((h) => store.habits.doneOn(h, day)).length;
    final text = Theme.of(context).textTheme;
    const green = Color(0xFF5E8F5F);
    return Padding(
      key: const ValueKey('loose-habits-card'),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: BubbleCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProgressRing(
                    value: habits.isEmpty ? 0 : done / habits.length,
                    color: green,
                    size: 52,
                    stroke: 4,
                    child: const Icon(Icons.auto_awesome_rounded, color: green),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'EVERYDAY',
                        style: text.labelMedium?.copyWith(
                          color: green,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$done',
                              style: text.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(
                              text: ' / ${habits.length} done',
                              style: text.titleMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.start,
                runSpacing: 4,
                children: [
                  for (final h in habits) HabitButton(habit: h, day: day),
                  const AddHabitCircle(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
