import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../../data/goals.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'goals_ui.dart' show goalLine;
import 'edit_habit_screen.dart';
import 'habit_style.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';
import 'routine_card.dart';

const fitnessColor = 0xFF7DB38A;

const fitnessItems = [
  RoutineItem('Walk', Icons.directions_walk_rounded),
  RoutineItem('Strength training', Icons.fitness_center_rounded, weekly: 3),
  RoutineItem('Stretch', Icons.self_improvement_rounded),
  RoutineItem('Run', Icons.directions_run_rounded, weekly: 3, on: false),
  RoutineItem('Yoga', Icons.accessibility_new_rounded, weekly: 2, on: false),
  RoutineItem('Bike ride', Icons.directions_bike_rounded, weekly: 2, on: false),
  RoutineItem('Swim', Icons.pool_rounded, weekly: 1, on: false),
  RoutineItem('Hike', Icons.hiking_rounded, weekly: 1, on: false),
  RoutineItem('Dance', Icons.sports_gymnastics_rounded, weekly: 1, on: false),
];

Future<void> showFitnessSetup(BuildContext context) => showRoutineSetup(
  context,
  name: 'Fitness',
  color: fitnessColor,
  icon: Icons.fitness_center_rounded,
  items: fitnessItems,
  title: 'Fitness',
  blurb:
      'Pick your activities. They show as circles on Today: tap one to see '
      'it move, and to log it.',
);

bool isFitnessCategory(HabitCategory c) => c.name.toLowerCase() == 'fitness';

/// What kind of moving figure fits a habit, from its name.
enum Move { walk, run, strength, stretch, bike, swim, hike, dance }

Move moveFor(String name) {
  final n = name.toLowerCase();
  bool has(List<String> w) => w.any(n.contains);
  if (has(['run', 'jog', 'sprint'])) return Move.run;
  if (has(['strength', 'lift', 'weight', 'gym', 'push', 'squat', 'curl'])) {
    return Move.strength;
  }
  if (has(['yoga', 'stretch', 'pilates', 'mobility'])) return Move.stretch;
  if (has(['bike', 'cycl', 'spin'])) return Move.bike;
  if (has(['swim', 'pool', 'lap'])) return Move.swim;
  if (has(['hike', 'trail', 'climb'])) return Move.hike;
  if (has(['walk', 'step'])) return Move.walk;
  return Move.dance;
}

/// Today's Fitness card: a circle per activity. Tap one and the card turns
/// into that activity: a little figure doing it, how the week is going, and
/// a button to log it. ‹ goes back to all of them.
class FitnessCard extends StatefulWidget {
  const FitnessCard({super.key, required this.category, required this.day});
  final HabitCategory category;
  final DateTime day;

  @override
  State<FitnessCard> createState() => _FitnessCardState();
}

class _FitnessCardState extends State<FitnessCard> {
  int? _open;

  /// 0 = today's summary, 1 = a circle per activity (swipe left).
  int _page = 0;

  void _toPage(int p) {
    if (p == _page) return;
    HapticFeedback.selectionClick();
    setState(() => _page = p);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final color = Color(widget.category.color);
    final steps = store.habits
        .dueList(widget.day, firstWeekday: firstWeekdayOf(context))
        .where((h) => h.categoryId == widget.category.id)
        .toList();
    if (steps.isEmpty) return const SizedBox.shrink();
    final open = steps.where((h) => h.id == _open).firstOrNull;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: 0.15),
              const Color(0xFFF2C46D).withValues(alpha: 0.06),
              color.withValues(alpha: 0.03),
            ],
          ),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: Offset(
                    child.key == const ValueKey('summary') ? -0.08 : 0.08,
                    0,
                  ),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: open == null
                ? GestureDetector(
                    key: ValueKey(_page == 0 ? 'summary' : 'all'),
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v < -150) _toPage(1);
                      if (v > 150) _toPage(0);
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_page == 0)
                          _Summary(
                            category: widget.category,
                            steps: steps,
                            day: widget.day,
                            onMore: () => _toPage(1),
                            onOpen: (h) => setState(() => _open = h.id),
                          )
                        else
                          _All(
                            category: widget.category,
                            steps: steps,
                            day: widget.day,
                            onOpen: (h) => setState(() => _open = h.id),
                          ),
                        _PageDots(page: _page, color: color, onTap: _toPage),
                      ],
                    ),
                  )
                : _One(
                    key: ValueKey('one-${open.id}'),
                    habit: open,
                    color: color,
                    day: widget.day,
                    onBack: () => setState(() => _open = null),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Two little dots under the card: which page you're on (tap to switch).
class _PageDots extends StatelessWidget {
  const _PageDots({
    required this.page,
    required this.color,
    required this.onTap,
  });
  final int page;
  final Color color;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final i in [0, 1])
          GestureDetector(
            key: ValueKey('fit-page-$i'),
            onTap: () => onTap(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              width: page == i ? 18 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: page == i ? color : color.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Days in a row (ending today, or yesterday if today isn't done yet)
/// with at least one of [steps] done.
int fitnessStreak(TaskStore store, List<Habit> steps, DateTime day) {
  bool any(DateTime d) => steps.any((h) => store.habits.doneOn(h, d));
  var d = DateTime(day.year, day.month, day.day);
  if (!any(d)) d = d.subtract(const Duration(days: 1));
  var n = 0;
  while (n < 400 && any(d)) {
    n++;
    d = d.subtract(const Duration(days: 1));
  }
  return n;
}

/// Today's summary: a ring for the day, what's next with a little figure
/// doing it, a big Log button, and the week as dots. Swipe left for a
/// circle per activity.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.category,
    required this.steps,
    required this.day,
    required this.onMore,
    required this.onOpen,
  });
  final HabitCategory category;
  final List<Habit> steps;
  final DateTime day;
  final VoidCallback onMore;
  final ValueChanged<Habit> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final color = Color(category.color);
    var progress = 0.0;
    var done = 0;
    for (final h in steps) {
      final v = store.habits.valueOn(h.id, day);
      progress += (v / h.goal).clamp(0.0, 1.0);
      if (v >= h.goal) done++;
    }
    final all = done == steps.length;
    final next = steps.where((h) => !store.habits.doneOn(h, day)).firstOrNull;
    final streak = fitnessStreak(store, steps, day);
    final today = DateTime(day.year, day.month, day.day);
    // Monday..Sunday of this week.
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final week = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                category.name.toUpperCase(),
                style: text.labelMedium?.copyWith(
                  color: color,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (streak > 0)
                Text(
                  '🔥 $streak-day streak',
                  key: const ValueKey('fit-streak'),
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              IconButton(
                key: const ValueKey('fit-more'),
                tooltip: 'All activities',
                onPressed: onMore,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              _Ring(
                fraction: progress / steps.length,
                color: color,
                size: 96,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$done',
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      'of ${steps.length}',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      all ? 'All moved today 💪' : next!.name,
                      key: const ValueKey('fit-next'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      all
                          ? 'Nice work. Swipe for each activity'
                          : done == 0
                          ? 'Up next · ${steps.length} today'
                          : 'Up next · ${steps.length - done} to go',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (!all)
                      FilledButton.icon(
                        key: const ValueKey('fit-log-next'),
                        style: FilledButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          store.tapHabit(next!, day);
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Log'),
                      ),
                  ],
                ),
              ),
              if (next != null)
                GestureDetector(
                  onTap: () => onOpen(next),
                  child: SizedBox(
                    width: 84,
                    child: MoveFigure(
                      key: ValueKey('fit-figure-${next.id}'),
                      move: moveFor(next.name),
                      color: color,
                      height: 96,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final d in week)
                Expanded(
                  child: Column(
                    children: [
                      _WeekDot(
                        done: steps.any((h) => store.habits.doneOn(h, d)),
                        today: d == today,
                        future: d.isAfter(today),
                        color: color,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'MTWTFSS'[d.weekday - 1],
                        style: text.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: d == today ? FontWeight.w800 : null,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }
}

class _WeekDot extends StatelessWidget {
  const _WeekDot({
    required this.done,
    required this.today,
    required this.future,
    required this.color,
  });
  final bool done;
  final bool today;
  final bool future;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutBack,
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: done
          ? color
          : future
          ? color.withValues(alpha: 0.08)
          : color.withValues(alpha: 0.16),
      border: today && !done ? Border.all(color: color, width: 2) : null,
    ),
    child: done
        ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
        : null,
  );
}

/// All activities: a header and a ring per activity.
class _All extends StatelessWidget {
  const _All({
    required this.category,
    required this.steps,
    required this.day,
    required this.onOpen,
  });
  final HabitCategory category;
  final List<Habit> steps;
  final DateTime day;
  final ValueChanged<Habit> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final color = Color(category.color);
    var progress = 0.0;
    var done = 0;
    for (final h in steps) {
      final v = store.habits.valueOn(h.id, day);
      progress += (v / h.goal).clamp(0.0, 1.0);
      if (v >= h.goal) done++;
    }
    final all = done == steps.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Ring(
                fraction: progress / steps.length,
                color: color,
                size: 64,
                child: Icon(
                  all ? Icons.emoji_events_rounded : Icons.bolt_rounded,
                  color: color,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name.toUpperCase(),
                      style: text.labelMedium?.copyWith(
                        color: color,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$done',
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          TextSpan(
                            text: ' / ${steps.length} today',
                            style: text.titleMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      all
                          ? 'All moved today 💪'
                          : done > 0
                          ? 'On the move · ${steps.length - done} to go'
                          : 'Tap one to get moving',
                      style: text.bodyMedium?.copyWith(
                        color: all ? color : scheme.onSurfaceVariant,
                        fontWeight: all ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit activities',
                onPressed: () => _menu(context),
                icon: const Icon(Icons.more_horiz_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final per = (box.maxWidth / 80).floor().clamp(1, 5);
              return Wrap(
                runSpacing: 10,
                children: [
                  for (final h in steps)
                    SizedBox(
                      width: box.maxWidth / per,
                      child: _Circle(
                        key: ValueKey('fit-${h.id}'),
                        habit: h,
                        value: store.habits.valueOn(h.id, day),
                        color: color,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onOpen(h);
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _menu(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Choose activities'),
              onTap: () => Navigator.pop(c, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add your own activity'),
              onTap: () => Navigator.pop(c, 'add'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Remove card from Today'),
              subtitle: const Text('The activities stay in your habits'),
              onTap: () => Navigator.pop(c, 'hide'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    final store = StoreScope.read(context);
    switch (choice) {
      case 'edit':
        await showFitnessSetup(context);
      case 'add':
        await Navigator.of(context)
            .push(EditHabitScreen.route(categoryId: category.id));
      case 'hide':
        await store.setPref(
          'today_cards',
          todayCardIds(store).where((id) => id != category.id).join(','),
        );
    }
  }
}

/// One activity's circle: a ring that fills, its icon, its name.
class _Circle extends StatelessWidget {
  const _Circle({
    super.key,
    required this.habit,
    required this.value,
    required this.color,
    required this.onTap,
  });
  final Habit habit;
  final double value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = value >= habit.goal;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            _Ring(
              fraction: (value / habit.goal).clamp(0.0, 1.0),
              color: color,
              size: 58,
              filled: done,
              child: Icon(
                done ? Icons.check_rounded : habitIcon(habit),
                color: done ? Colors.white : color,
                size: 26,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              habit.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A progress ring that eases to its value.
class _Ring extends StatelessWidget {
  const _Ring({
    required this.fraction,
    required this.color,
    required this.size,
    required this.child,
    this.filled = false,
  });
  final double fraction;
  final Color color;
  final double size;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: fraction),
    duration: const Duration(milliseconds: 500),
    curve: Curves.easeOutCubic,
    builder: (_, f, _) => AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? color : color.withValues(alpha: 0.10),
      ),
      child: CustomPaint(
        painter: _RingPainter(f, color, filled),
        child: Center(child: child),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f, this.color, this.filled);
  final double f;
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    if (filled) return;
    final r = Rect.fromLTWH(3, 3, size.width - 6, size.height - 6);
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * f,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.f != f || o.color != color || o.filled != filled;
}

/// One activity, big: the figure doing it (plays a few seconds, tap it to
/// play again), the last 7 days, and log it.
class _One extends StatelessWidget {
  const _One({
    super.key,
    required this.habit,
    required this.color,
    required this.day,
    required this.onBack,
  });
  final Habit habit;
  final Color color;
  final DateTime day;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final v = store.habits.valueOn(habit.id, day);
    final done = v >= habit.goal;
    final week = [
      for (var i = 6; i >= 0; i--)
        store.habits.doneOn(habit, day.subtract(Duration(days: i))),
    ];
    final weekDone = week.where((d) => d).length;
    final goalLine = habit.repeat == HabitRepeat.perWeek
        ? '$weekDone of ${habit.times} this week'
        : '$weekDone of the last 7 days';
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                key: const ValueKey('fitness-back'),
                tooltip: 'All activities',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              ),
              Icon(habitIcon(habit), color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  habit.name,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                goalLine,
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: MoveFigure(
              key: ValueKey('move-${habit.id}'),
              move: moveFor(habit.name),
              color: color,
              done: done,
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                for (final (i, d) in week.indexed) ...[
                  Expanded(
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          height: 10,
                          decoration: BoxDecoration(
                            color: d ? color : color.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'SMTWTFS'[day
                                  .subtract(Duration(days: 6 - i))
                                  .weekday %
                              7],
                          style: text.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: i == 6 ? FontWeight.w800 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < 6) const SizedBox(width: 4),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('fitness-log'),
                    style: FilledButton.styleFrom(
                      backgroundColor: done
                          ? color.withValues(alpha: 0.2)
                          : color,
                      foregroundColor: done ? color : Colors.white,
                      shape: const StadiumBorder(),
                      minimumSize: const Size(0, 46),
                    ),
                    onPressed: () async {
                      if (done) {
                        HapticFeedback.selectionClick();
                        await store.setHabitValue(habit.id, day, 0);
                      } else {
                        HapticFeedback.lightImpact();
                        await store.tapHabit(habit, day);
                      }
                    },
                    icon: Icon(
                      done ? Icons.check_circle_rounded : Icons.add_rounded,
                    ),
                    label: Text(
                      done
                          ? 'Done today · tap to undo'
                          : habit.isAmount
                          ? 'Add one (${v.round()}/${habit.goal.round()})'
                          : 'I did it',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Distance, time, notes',
                  onPressed: () => showLogSheet(context, habit, day),
                  icon: const Icon(Icons.edit_note_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: _DayStats(habit: habit, color: color, day: day),
          ),
        ],
      ),
    );
  }
}

/// One activity's day: streaks and counts as tiles, what you logged today
/// (distance, time…) and the goals it counts toward.
class _DayStats extends StatelessWidget {
  const _DayStats({
    required this.habit,
    required this.color,
    required this.day,
  });
  final Habit habit;
  final Color color;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final fw = firstWeekdayOf(context);
    final h = store.habits;
    final streak = h.streak(habit, day, firstWeekday: fw);
    final best = h.bestStreak(habit, day, firstWeekday: fw);
    final month = h.doneBetween(
      habit,
      DateTime(day.year, day.month, 1),
      DateTime(day.year, day.month + 1, 0),
    );
    final todays = store.entriesFor(habit.id, day: day);
    final goals = [
      for (final g in GoalStore.of(store).active)
        if (g.habitsIn(h).any((x) => x.id == habit.id)) g,
    ];
    String num(double v) =>
        v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
    Widget tile(String key, String label, String value) => Expanded(
      child: Container(
        key: ValueKey('fit-stat-$key'),
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            tile('streak', 'Streak', h.streakLabel(habit, streak)),
            const SizedBox(width: 6),
            tile('best', 'Best', h.streakLabel(habit, best)),
            const SizedBox(width: 6),
            tile('month', 'This month', '$month×'),
          ],
        ),
        if (habit.measures.any((m) => m.isNumeric)) ...[
          const SizedBox(height: 10),
          Text('TODAY', style: _label(text, color)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in habit.measures.where((m) => m.isNumeric))
                Chip(
                  key: ValueKey('fit-today-${m.id}'),
                  shape: const StadiumBorder(),
                  side: BorderSide(color: color.withValues(alpha: 0.3)),
                  backgroundColor: color.withValues(alpha: 0.08),
                  label: Text(switch (summarize(todays, m)) {
                    final s? =>
                      '${m.name}: ${num(s.total)}'
                          '${m.unit.isEmpty ? '' : ' ${m.unit}'}',
                    null => '${m.name}: —',
                  }),
                ),
              if (Pace.of(habit.measures) case final pace?)
                if (todays.map(pace.speed).nonNulls.firstOrNull case final sp?)
                  Chip(
                    shape: const StadiumBorder(),
                    side: BorderSide(color: color.withValues(alpha: 0.3)),
                    backgroundColor: color.withValues(alpha: 0.08),
                    label: Text('Speed: ${pace.formatSpeed(sp)}'),
                  ),
            ],
          ),
        ],
        if (goals.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'GOALS',
            key: const ValueKey('fit-goals'),
            style: _label(text, color),
          ),
          for (final g in goals)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(Icons.flag_rounded, size: 16, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      g.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      goalLine(g, day),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  static TextStyle? _label(TextTheme text, Color color) => text.labelSmall
      ?.copyWith(color: color, letterSpacing: 1.1, fontWeight: FontWeight.w800);
}

/// A little figure doing [move]: plays a few seconds when shown (or
/// tapped), then rests. Never loops forever.
class MoveFigure extends StatefulWidget {
  const MoveFigure({
    super.key,
    required this.move,
    required this.color,
    this.done = false,
    this.height = 150,
  });
  final Move move;
  final Color color;
  final bool done;
  final double height;

  @override
  State<MoveFigure> createState() => _MoveFigureState();
}

class _MoveFigureState extends State<MoveFigure>
    with SingleTickerProviderStateMixin {
  // Four cycles of the move, then still.
  static const _cycles = 4;
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _cycleMs * _cycles),
  );

  int get _cycleMs => switch (widget.move) {
    Move.run => 650,
    Move.strength || Move.stretch => 1600,
    Move.swim => 1300,
    _ => 1000,
  };

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void didUpdateWidget(MoveFigure old) {
    super.didUpdateWidget(old);
    // Just logged: play once more as a little cheer.
    if (widget.done && !old.done) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => _c.forward(from: 0),
    child: Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: widget.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(22),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: FigurePainter(
            move: widget.move,
            // Ends on a calm pose: the cycle's start.
            t: (_c.value * _cycles) % 1,
            moving: _c.isAnimating,
            color: widget.color,
            ink: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    ),
  );
}

/// Draws a rounded stick figure for each move at cycle point [t] (0–1).
class FigurePainter extends CustomPainter {
  FigurePainter({
    required this.move,
    required this.t,
    required this.color,
    required this.ink,
    this.moving = true,
  });
  final Move move;
  final double t;
  final Color color;
  final Color ink;
  final bool moving;

  late Paint _body;

  @override
  void paint(Canvas canvas, Size size) {
    _body = Paint()
      ..color = ink.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.045
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final p = 2 * math.pi * t;
    switch (move) {
      case Move.walk:
      case Move.hike:
        _ground(canvas, size, speed: 1);
        _stride(
          canvas,
          size,
          p,
          swing: 0.45,
          knee: 0.5,
          arm: 0.45,
          lean: move == Move.hike ? 0.12 : 0.03,
          bob: 0.015,
          pole: move == Move.hike,
        );
      case Move.run:
        _ground(canvas, size, speed: 2.2);
        _stride(
          canvas,
          size,
          p,
          swing: 0.8,
          knee: 1.3,
          arm: 0.9,
          lean: 0.18,
          bob: 0.03,
          elbow: 1.4,
        );
      case Move.strength:
        _floor(canvas, size);
        _lift(canvas, size, p);
      case Move.stretch:
        _floor(canvas, size);
        _stretch(canvas, size, p);
      case Move.bike:
        _ground(canvas, size, speed: 2.5);
        _bike(canvas, size, p);
      case Move.swim:
        _swim(canvas, size, p);
      case Move.dance:
        _floor(canvas, size);
        _jacks(canvas, size, p);
    }
  }

  // ---- scenery

  void _floor(Canvas c, Size s) {
    final y = s.height * 0.88;
    c.drawLine(
      Offset(s.width * 0.2, y),
      Offset(s.width * 0.8, y),
      Paint()
        ..color = color.withValues(alpha: 0.5)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  /// A ground line with dashes sliding back, so the figure moves forward.
  void _ground(Canvas c, Size s, {double speed = 1}) {
    final y = s.height * 0.88;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(12, y), Offset(s.width - 12, y), paint);
    final gap = s.width / 6;
    final shift = (t * speed * gap) % gap;
    for (var x = s.width - shift; x > 0; x -= gap) {
      c.drawLine(
        Offset(x, y + 7),
        Offset(x - gap * 0.35, y + 7),
        paint..strokeWidth = 2,
      );
    }
  }

  // ---- figure helpers

  double _unit(Size s) => s.height * 0.2; // one limb segment

  Offset _from(Offset a, double angle, double len) =>
      a + Offset(math.sin(angle) * len, math.cos(angle) * len);

  void _head(Canvas c, Offset neck, double u, {double lean = 0}) {
    final h = _from(neck, math.pi + lean, u * 0.55);
    c.drawCircle(h, u * 0.33, Paint()..color = ink.withValues(alpha: 0.85));
  }

  void _limb(
    Canvas c,
    Offset a,
    double a1,
    double a2,
    double u, {
    double k = 1,
  }) {
    final m = _from(a, a1, u * k);
    final e = _from(m, a1 + a2, u * k);
    c.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(m.dx, m.dy)
        ..lineTo(e.dx, e.dy),
      _body,
    );
  }

  /// Walking / running: legs and arms swing opposite.
  void _stride(
    Canvas c,
    Size s,
    double p, {
    required double swing,
    required double knee,
    required double arm,
    required double lean,
    required double bob,
    double elbow = 0.5,
    bool pole = false,
  }) {
    final u = _unit(s);
    final ground = s.height * 0.88;
    final hip = Offset(
      s.width * 0.5,
      ground - u * 1.95 - s.height * bob * math.cos(2 * p).abs(),
    );
    final neck = _from(hip, math.pi - lean, u * 1.5);
    for (final side in [0.0, math.pi]) {
      final ph = p + side;
      final thigh = swing * math.sin(ph);
      final bend = -knee * math.max(0, math.sin(ph + math.pi / 2)) - 0.05;
      _limb(c, hip, thigh, bend, u);
    }
    for (final side in [math.pi, 0.0]) {
      final ph = p + side;
      _limb(
        c,
        neck,
        arm * math.sin(ph) + lean,
        elbow * (1 + math.sin(ph)) / 2 + 0.2,
        u * 0.85,
      );
    }
    if (pole) {
      // A backpack on the hiker's back.
      final mid = Offset.lerp(hip, neck, 0.62)!;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: mid.translate(-u * 0.32, 0),
            width: u * 0.45,
            height: u * 0.8,
          ),
          Radius.circular(u * 0.15),
        ),
        Paint()..color = color,
      );
    }
    c.drawLine(hip, neck, _body);
    _head(c, neck, u, lean: -lean);
    if (pole) {
      final hand = _from(
        _from(neck, arm * math.sin(p + math.pi) + lean, u * 0.85),
        arm * math.sin(p + math.pi) + lean + 0.4,
        u * 0.85,
      );
      c.drawLine(
        hand.translate(0, -u * 0.3),
        Offset(hand.dx + u * 0.2, ground),
        _body..strokeWidth = _body.strokeWidth * 0.5,
      );
    }
  }

  /// Overhead press with dumbbells: elbows out at the sides, push up.
  void _lift(Canvas c, Size s, double p) {
    final u = _unit(s) * 0.8;
    final ground = s.height * 0.88;
    final press = (1 - math.cos(p)) / 2; // 0 at shoulders, 1 overhead
    final hip = Offset(
      s.width * 0.5,
      ground - u * 1.95 + u * 0.12 * (1 - press),
    );
    final neck = _from(hip, math.pi, u * 1.5);
    _limb(c, hip, 0.22, -0.05 * (1 - press), u);
    _limb(c, hip, -0.22, 0.05 * (1 - press), u);
    for (final side in [-1.0, 1.0]) {
      final shoulder = neck.translate(0, u * 0.12);
      final upper = side * (math.pi / 2 + 0.15 + 0.75 * press);
      final elbowAt = _from(shoulder, upper, u * 0.8);
      final hand = _from(elbowAt, math.pi - side * 0.12 * press, u * 0.75);
      c.drawPath(
        Path()
          ..moveTo(shoulder.dx, shoulder.dy)
          ..lineTo(elbowAt.dx, elbowAt.dy)
          ..lineTo(hand.dx, hand.dy),
        _body,
      );
      _dumbbell(c, hand, u);
    }
    c.drawLine(hip, neck, _body);
    _head(c, neck, u);
  }

  void _dumbbell(Canvas c, Offset at, double u) {
    final w = Paint()..color = color;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: at, width: u * 0.75, height: u * 0.16),
        const Radius.circular(3),
      ),
      w,
    );
    for (final dx in [-u * 0.38, u * 0.38]) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: at.translate(dx, 0),
            width: u * 0.2,
            height: u * 0.45,
          ),
          const Radius.circular(4),
        ),
        w,
      );
    }
  }

  /// Arms sweep overhead, then a gentle side bend.
  void _stretch(Canvas c, Size s, double p) {
    final u = _unit(s) * 0.82;
    final ground = s.height * 0.88;
    final hip = Offset(s.width * 0.5, ground - u * 1.9);
    final bend = 0.32 * math.sin(p);
    final neck = _from(hip, math.pi + bend, u * 1.5);
    _limb(c, hip, 0.42, -0.02, u * 0.98);
    _limb(c, hip, -0.42, 0.02, u * 0.98);
    final up = math.pi * (0.55 + 0.45 * (1 - math.cos(p)) / 2);
    _limb(c, neck, up + bend, 0.1, u * 0.85);
    _limb(c, neck, -up + bend, -0.1, u * 0.85);
    c.drawLine(hip, neck, _body);
    _head(c, neck, u, lean: bend);
  }

  /// Jumping jacks.
  void _jacks(Canvas c, Size s, double p) {
    final u = _unit(s) * 0.85;
    final ground = s.height * 0.88;
    final open = (1 - math.cos(p)) / 2;
    final hop = u * 0.25 * math.sin(p * 2).abs();
    final hip = Offset(s.width * 0.5, ground - u * 1.95 - hop);
    final neck = _from(hip, math.pi, u * 1.5);
    _limb(c, hip, 0.08 + 0.4 * open, 0, u);
    _limb(c, hip, -0.08 - 0.4 * open, 0, u);
    final a = 0.25 + 2.5 * open;
    _limb(c, neck, a, 0.15, u * 0.85);
    _limb(c, neck, -a, -0.15, u * 0.85);
    c.drawLine(hip, neck, _body);
    _head(c, neck, u);
  }

  /// On a bike: wheels spin, feet go round the pedals.
  void _bike(Canvas c, Size s, double p) {
    final u = _unit(s);
    final ground = s.height * 0.88;
    final r = u * 0.75;
    final back = Offset(s.width * 0.5 - u * 1.25, ground - r);
    final front = Offset(s.width * 0.5 + u * 1.35, ground - r);
    final crank = Offset(s.width * 0.5, ground - r * 0.95);
    final seat = Offset(s.width * 0.5 - u * 0.45, ground - r - u * 1.15);
    final bar = Offset(s.width * 0.5 + u * 1.05, ground - r - u * 1.35);
    final frame = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _body.strokeWidth * 0.7
      ..strokeCap = StrokeCap.round;
    for (final w in [back, front]) {
      c.drawCircle(w, r, frame);
      for (var k = 0; k < 3; k++) {
        final a = p * 2 + k * math.pi / 3;
        c.drawLine(
          w + Offset(math.cos(a), math.sin(a)) * r,
          w - Offset(math.cos(a), math.sin(a)) * r,
          frame..strokeWidth = 1.2,
        );
      }
      frame.strokeWidth = _body.strokeWidth * 0.7;
    }
    c.drawPath(
      Path()
        ..moveTo(back.dx, back.dy)
        ..lineTo(crank.dx, crank.dy)
        ..lineTo(seat.dx, seat.dy)
        ..lineTo(back.dx, back.dy)
        ..moveTo(crank.dx, crank.dy)
        ..lineTo(bar.dx, bar.dy + u * 0.2)
        ..lineTo(front.dx, front.dy)
        ..moveTo(seat.dx, seat.dy)
        ..lineTo(bar.dx, bar.dy + u * 0.2)
        ..lineTo(bar.dx, bar.dy),
      frame,
    );
    final hip = seat.translate(0, -u * 0.12);
    final neck = _from(hip, math.pi - 0.55, u * 1.45);
    for (final side in [0.0, math.pi]) {
      final foot =
          crank + Offset(math.cos(p + side), math.sin(p + side)) * (u * 0.4);
      _ik(c, hip, foot, u, bendUp: true);
    }
    _ik(c, neck, bar, u * 0.85);
    c.drawLine(hip, neck, _body);
    _head(c, neck, u, lean: -0.5);
  }

  /// Two-segment limb from [a] to [b] with a bent middle.
  void _ik(Canvas c, Offset a, Offset b, double len, {bool bendUp = false}) {
    final d = (b - a).distance.clamp(1.0, len * 1.98);
    final mid = (a + b) / 2;
    final h = math.sqrt(math.max(0, len * len - d * d / 4));
    final dir = (b - a) / (b - a).distance;
    final n = Offset(-dir.dy, dir.dx) * (bendUp ? -1.0 : 1.0);
    final k = mid + n * h * (bendUp ? 1 : -1);
    c.drawPath(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(k.dx, k.dy)
        ..lineTo(b.dx, b.dy),
      _body,
    );
  }

  /// Freestyle: body flat in the water, arms windmill, little waves.
  void _swim(Canvas c, Size s, double p) {
    final u = _unit(s);
    final water = s.height * 0.55;
    final wave = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final dy in [0.0, u * 0.7]) {
      final path = Path();
      for (var x = 10.0; x <= s.width - 10; x += 4) {
        final y = water + dy + math.sin(x / 18 + p * (dy == 0 ? 2 : -2)) * 4;
        x == 10 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      c.drawPath(path, wave);
    }
    final neck = Offset(s.width * 0.5 + u * 0.75, water + u * 0.05);
    final hip = Offset(s.width * 0.5 - u * 0.75, water + u * 0.15);
    c.drawLine(hip, neck, _body);
    c.drawCircle(
      neck.translate(u * 0.45, -u * 0.1),
      u * 0.33,
      Paint()..color = ink.withValues(alpha: 0.85),
    );
    // Arms go round, opposite each other.
    for (final side in [0.0, math.pi]) {
      final a = p + side;
      final hand = neck + Offset(math.cos(a), math.sin(a)) * (u * 1.3);
      _ik(c, neck, hand, u * 0.7, bendUp: math.sin(a) < 0);
    }
    // Legs flutter.
    for (final side in [0.0, math.pi]) {
      final kick = 0.18 * math.sin(p * 3 + side);
      final foot = hip + Offset(-u * 1.8, u * 0.15 + kick * u * 2);
      c.drawLine(hip, foot, _body);
    }
  }

  @override
  bool shouldRepaint(FigurePainter o) =>
      o.t != t || o.move != move || o.color != color || o.ink != ink;
}
