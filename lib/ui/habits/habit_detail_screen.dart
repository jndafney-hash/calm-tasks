import 'package:material_ui/material_ui.dart';

import '../../core/calendar.dart';
import '../../core/dates.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'edit_habit_screen.dart';
import 'habit_progress.dart';
import 'habit_stats.dart';
import 'habit_style.dart';
import 'habit_widgets.dart';
import '../tags/tag_text.dart';
import '../widgets/bubble_card.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';

/// One habit: streak, this month at a glance (tap a day to fix it), edit,
/// delete; progress charts and the log for habits with fields or amounts.
class HabitDetailScreen extends StatefulWidget with PlaceId {
  @override
  String get placeId => 'habit.$habitId';

  const HabitDetailScreen({super.key, required this.habitId});

  final int habitId;

  static Route<void> route(int id) =>
      MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: id));

  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> {
  DateTime? _month;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final h = store.habits.habit(widget.habitId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (h == null) return Scaffold(appBar: AppBar());
    final color = Color(h.color);
    final today = dayOf(store.now);
    final fw = firstWeekdayOf(context);
    final month = _month ?? DateTime(today.year, today.month);
    final grid = monthGrid(month, fw);
    final streak = store.habits.streak(h, today, firstWeekday: fw);

    // This month: done / due days so far.
    var due = 0, done = 0;
    for (final d in grid) {
      if (d.month != month.month || d.isAfter(today)) continue;
      if (store.habits.dueOn(h, d, firstWeekday: fw) ||
          store.habits.doneOn(h, d)) {
        due++;
        if (store.habits.doneOn(h, d)) done++;
      }
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Edit habit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () =>
                Navigator.of(context).push(EditHabitScreen.route(habit: h)),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (v) async {
              final nav = Navigator.of(context);
              if (v == 'archive') {
                await store.updateHabit(h.copyWith(archived: !h.archived));
                nav.pop();
              } else if (v == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text('Delete “${h.name}”?'),
                    content: const Text(
                      'Its whole history goes too. To stop tracking it but '
                      'keep the history, choose Pause instead.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(d, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(d, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await store.deleteHabit(h.id);
                  nav.pop();
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'archive',
                child: Text(h.archived ? 'Resume habit' : 'Pause habit'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(habitIcon(h), color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TagText(h.name, style: text.headlineMedium),
                    Text(
                      [
                        repeatLabel(h),
                        if (h.isAmount)
                          '${formatAmount(h.goal)} ${h.unit}'.trim(),
                        if (h.reminderMinutes != null)
                          formatMinutes(
                            h.reminderMinutes!,
                            use24h: MediaQuery.of(context)
                                .alwaysUse24HourFormat,
                          ),
                        if (h.archived) 'Paused',
                      ].join(' · '),
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  value: '$streak',
                  label: '${store.habits.streakUnit(h)} streak',
                  color: color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  value: due == 0 ? '–' : '${(done * 100 / due).round()}%',
                  label: 'this month',
                  color: color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(value: '$done', label: 'days done', color: color),
              ),
            ],
          ),
          if (h.hasMeasures || h.isAmount) ...[
            const SizedBox(height: 16),
            HabitProgress(habit: h),
          ],
          const SizedBox(height: 16),
          BubbleCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => setState(
                          () => _month = DateTime(month.year, month.month - 1),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${monthName(month)} ${month.year}',
                          textAlign: TextAlign.center,
                          style: text.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: () => setState(
                          () => _month = DateTime(month.year, month.month + 1),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (final d in grid.take(7))
                        Expanded(
                          child: Center(
                            child: Text(
                              weekdayShort(d).substring(0, 1),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (var r = 0; r < grid.length ~/ 7; r++)
                    Row(
                      children: [
                        for (final d in grid.skip(r * 7).take(7))
                          Expanded(
                            child: d.month != month.month
                                ? const SizedBox(height: 44)
                                : _HistoryDay(
                                    habit: h,
                                    day: d,
                                    today: today,
                                    firstWeekday: fw,
                                  ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
            child: Text(
              '${h.hasMeasures ? 'Tap a day to log it' : 'Tap a day to mark it'}, '
              'long-press to add a note${h.isAmount ? ' or type a total' : ''}. '
              'Faded days weren’t due.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 4),
          HabitStats(habit: h),
          const SizedBox(height: 16),
          HabitLogList(habit: h),
          TestRunLink(page: 'Habits'),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w800,
              fontSize: 24,
              color: scheme.onSurface,
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _HistoryDay extends StatelessWidget {
  const _HistoryDay({
    required this.habit,
    required this.day,
    required this.today,
    required this.firstWeekday,
  });

  final Habit habit;
  final DateTime day;
  final DateTime today;
  final int firstWeekday;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = Color(habit.color);
    final value = store.habits.valueOn(habit.id, day);
    final done = value >= habit.goal;
    final future = day.isAfter(today);
    final before = daysBetween(habit.createdAt, day) < 0;
    final due = store.habits.dueOn(habit, day, firstWeekday: firstWeekday);
    final fill = habit.isAmount ? (value / habit.goal).clamp(0.0, 1.0) : 0.0;

    return SizedBox(
      height: 44,
      child: Center(
        child: GestureDetector(
          onTap: future || before ? null : () => habitTap(context, habit, day),
          onLongPress: future || before
              ? null
              : () => habitLongPress(context, habit, day),
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? color
                  : fill > 0
                  ? color.withValues(alpha: 0.15 + fill * 0.35)
                  : Colors.transparent,
              border: daysBetween(day, today) == 0 && !done
                  ? Border.all(color: color, width: 2)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                color: done
                    ? Colors.white
                    : future || before || !due
                    ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
                    : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
