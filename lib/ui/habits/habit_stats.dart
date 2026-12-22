import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'habit_widgets.dart';
import '../widgets/bubble_card.dart';

/// A habit's stats: strength score and best streak, the year as a
/// heatmap, the last 12 weeks, and which weekdays go best.
class HabitStats extends StatelessWidget {
  const HabitStats({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final idx = store.habits;
    final today = dayOf(store.now);
    final color = Color(habit.color);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    final strength = idx.strength(habit, today);
    final best = idx.bestStreak(habit, today);
    final rates = idx.weekdayRates(habit, today);
    final weeks = idx.weeklyCounts(habit, today);

    final (word, hint) = switch (strength) {
      < 0.15 => ('Just starting', 'Every time you do it, this grows.'),
      < 0.4 => ('Growing', 'Keep going, it builds quickly now.'),
      < 0.7 => ('Steady', 'A missed day only dips it a little.'),
      < 0.9 => ('Strong', 'This is becoming part of your days.'),
      _ => ('Rock solid', 'It’s a real habit now.'),
    };

    Widget card(String title, Widget child, {Widget? trailing}) => BubbleCard(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: text.titleMedium)),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card(
          'Strength',
          Row(
            children: [
              ProgressRing(
                value: strength,
                color: color,
                size: 84,
                stroke: 8,
                child: Text(
                  '${(strength * 100).round()}%',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(word, style: text.titleMedium?.copyWith(color: color)),
                    const SizedBox(height: 2),
                    Text(
                      hint,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.emoji_events_outlined,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Best streak: ${idx.streakLabel(habit, best)}',
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        card(
          'Year',
          YearHeatmap(habit: habit, today: today),
          trailing: Text(
            '${idx.doneBetween(habit, today.subtract(const Duration(days: 364)), today)} days',
            style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        card(
          'Last 12 weeks',
          _WeekBars(
            counts: weeks,
            goal: switch (habit.repeat) {
              HabitRepeat.perWeek => habit.times,
              HabitRepeat.weekdays => _bits(habit.weekdays),
              HabitRepeat.daily => 7,
              HabitRepeat.perMonth => null,
            },
            color: color,
          ),
        ),
        card('Best days', _WeekdayBars(rates: rates, color: color)),
      ],
    );
  }

  static int _bits(int v) {
    var n = 0;
    for (var i = 0; i < 7; i++) {
      if (v & (1 << i) != 0) n++;
    }
    return n;
  }
}

/// The last year, a column per week, a square per day, darker = more done.
class YearHeatmap extends StatelessWidget {
  const YearHeatmap({super.key, required this.habit, required this.today});

  final Habit habit;
  final DateTime today;

  static const _cell = 13.0;
  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final idx = store.habits;
    final scheme = Theme.of(context).colorScheme;
    final color = Color(habit.color);
    // Weeks start on Monday; the last column holds today.
    final lastMonday = today.subtract(Duration(days: today.weekday - 1));
    const weeks = 53;
    final first = lastMonday.subtract(const Duration(days: 7 * (weeks - 1)));
    final created = dayOf(habit.createdAt);
    final labelStyle = TextStyle(fontSize: 10, color: scheme.onSurfaceVariant);

    Widget column(int w) {
      final monday = DateTime(first.year, first.month, first.day + 7 * w);
      final newMonth = monday.day <= 7;
      return Padding(
        padding: const EdgeInsets.only(right: _gap),
        child: Column(
          children: [
            SizedBox(
              height: 14,
              width: _cell,
              child: newMonth
                  ? OverflowBox(
                      maxWidth: 40,
                      alignment: Alignment.centerLeft,
                      child: Text(monthShort(monday), style: labelStyle),
                    )
                  : null,
            ),
            for (var d = 0; d < 7; d++)
              Builder(
                builder: (_) {
                  final day = DateTime(
                    monday.year,
                    monday.month,
                    monday.day + d,
                  );
                  final future = day.isAfter(today);
                  final before = day.isBefore(created);
                  final s = future || before ? 0.0 : idx.share(habit, day);
                  final isToday = daysBetween(day, today) == 0;
                  return Container(
                    width: _cell,
                    height: _cell,
                    margin: const EdgeInsets.only(bottom: _gap),
                    decoration: BoxDecoration(
                      color: future
                          ? Colors.transparent
                          : s > 0
                          ? Color.lerp(color.withValues(alpha: 0.35), color, s)
                          : scheme.surfaceContainerHighest.withValues(
                              alpha: before ? 0.4 : 1,
                            ),
                      borderRadius: BorderRadius.circular(3.5),
                      border: isToday
                          ? Border.all(color: scheme.onSurface, width: 1.4)
                          : null,
                    ),
                  );
                },
              ),
          ],
        ),
      );
    }

    return Semantics(
      label: 'Year of ${habit.name}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14, right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, l) in ['M', '', 'W', '', 'F', '', 'S'].indexed)
                  SizedBox(
                    height: _cell + _gap,
                    child: Text(l, key: ValueKey(i), style: labelStyle),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(children: [for (var w = 0; w < weeks; w++) column(w)]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Done per week, with the week's goal as a dashed line.
class _WeekBars extends StatelessWidget {
  const _WeekBars({
    required this.counts,
    required this.goal,
    required this.color,
  });

  final List<int> counts;
  final int? goal;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = math.max(1, math.max(goal ?? 0, counts.fold(0, math.max)));
    const h = 96.0;
    return SizedBox(
      height: h + 30,
      child: Stack(
        children: [
          if (goal != null && goal! > 0)
            Positioned(
              left: 0,
              right: 0,
              top: h - h * goal! / top,
              child: CustomPaint(
                size: const Size(double.infinity, 1),
                painter: _Dash(scheme.outline),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, c) in counts.indexed)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (c > 0)
                        Text(
                          '$c',
                          style: TextStyle(
                            fontSize: 10,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Container(
                        height: math.max(4, (h - 14) * c / top),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: i == counts.length - 1
                              ? color
                              : color.withValues(
                                  alpha: goal != null && c >= goal!
                                      ? 0.85
                                      : 0.45,
                                ),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        i == counts.length - 1 ? 'now' : '',
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Dash extends CustomPainter {
  _Dash(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dash old) => old.color != color;
}

/// Mon–Sun: how often it gets done on each.
class _WeekdayBars extends StatelessWidget {
  const _WeekdayBars({required this.rates, required this.color});

  final List<double?> rates;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    var bestI = -1;
    for (var i = 0; i < 7; i++) {
      final r = rates[i];
      if (r != null && r > 0 && (bestI < 0 || r > rates[bestI]!)) bestI = i;
    }
    const names = [
      'Mondays',
      'Tuesdays',
      'Wednesdays',
      'Thursdays',
      'Fridays',
      'Saturdays',
      'Sundays',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 7; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    names[i].substring(0, 3),
                    style: TextStyle(
                      fontWeight: i == bestI
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: i == bestI ? color : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Stack(
                      children: [
                        Container(
                          height: 12,
                          color: scheme.surfaceContainerHighest,
                        ),
                        FractionallySizedBox(
                          widthFactor: (rates[i] ?? 0).clamp(0.0, 1.0),
                          child: Container(
                            height: 12,
                            color: i == bestI
                                ? color
                                : color.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    rates[i] == null ? '–' : '${(rates[i]! * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (bestI >= 0) ...[
          const SizedBox(height: 4),
          Text(
            'You’re best on ${names[bestI]}.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
