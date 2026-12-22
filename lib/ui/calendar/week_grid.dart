import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../habits/habit_widgets.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../weather/weather_widgets.dart';
import '../widgets/bubble_card.dart';

/// Week view: day headers with each day's habit dots, an "all day" row of
/// untimed tasks, then a time grid with timed tasks as colored blocks
/// (one hour tall; side by side when they overlap). Tap a day to open it.
class WeekGrid extends StatelessWidget {
  const WeekGrid({
    super.key,
    required this.days,
    required this.today,
    required this.byDay,
    required this.onOpenDay,
  });

  final List<DateTime> days;
  final DateTime today;
  final Map<String, List<TaskItem>> byDay;
  final ValueChanged<DateTime> onOpenDay;

  static const _hourHeight = 56.0;
  static const _gutter = 36.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.of(context);
    final now = store.now;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    final timed = <String, List<TaskItem>>{};
    final allDay = <String, List<TaskItem>>{};
    var first = 7, last = 21;
    for (final d in days) {
      final k = dateKey(d);
      for (final t in byDay[k] ?? const <TaskItem>[]) {
        if (t.dueMinutes == null) {
          (allDay[k] ??= []).add(t);
        } else {
          (timed[k] ??= []).add(t);
          first = math.min(first, t.dueMinutes! ~/ 60);
          last = math.max(last, t.dueMinutes! ~/ 60 + 1);
        }
      }
    }
    last = math.min(last, 24);
    final hours = last - first;
    final maxAllDay = allDay.values.fold(0, (m, l) => math.max(m, l.length));

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverToBoxAdapter(
            child: BubbleCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 4, 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: _gutter),
                        for (final d in days)
                          Expanded(
                            child: _DayHead(
                              day: d,
                              today: daysBetween(d, today) == 0,
                              onTap: () => onOpenDay(d),
                            ),
                          ),
                      ],
                    ),
                    if (maxAllDay > 0) ...[
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: _gutter,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                'All\nday',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 9,
                                  height: 1.1,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                          for (final d in days)
                            Expanded(
                              child: Column(
                                children: [
                                  for (final t
                                      in (allDay[dateKey(d)] ??
                                              const <TaskItem>[])
                                          .take(3))
                                    _Block(task: t, height: 20, dense: true),
                                  if ((allDay[dateKey(d)]?.length ?? 0) > 3)
                                    Text(
                                      '+${allDay[dateKey(d)]!.length - 3}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.primary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: SizedBox(
              height: hours * _hourHeight + 8,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _gutter,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var h = first; h < last; h++)
                          Positioned(
                            top: (h - first) * _hourHeight - 6,
                            right: 6,
                            child: Text(
                              _hourLabel(h, use24h),
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final d in days)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => onOpenDay(d),
                        child: LayoutBuilder(
                          builder: (context, c) => _DayColumn(
                            width: c.maxWidth,
                            first: first,
                            hours: hours,
                            tasks: timed[dateKey(d)] ?? const [],
                            nowMinutes: daysBetween(d, today) == 0
                                ? now.hour * 60 + now.minute
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }

  static String _hourLabel(int h, bool use24h) {
    if (use24h) return '${h.toString().padLeft(2, '0')}:00';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12 ${h < 12 ? 'AM' : 'PM'}';
  }
}

class _DayHead extends StatelessWidget {
  const _DayHead({required this.day, required this.today, required this.onTap});

  final DateTime day;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.of(context);
    final fw = firstWeekdayOf(context);
    final due = store.habits.dueList(day, firstWeekday: fw);
    return Semantics(
      button: true,
      label: '${weekdayName(day)} ${day.day}',
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: Column(
          children: [
            Text(
              weekdayShort(day).substring(0, 1),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: today ? scheme.primary : Colors.transparent,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: today ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 2),
            DayWeatherIcon(day: day, size: 13),
            const SizedBox(height: 2),
            // This day's habits: filled when done.
            SizedBox(
              height: 14,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 2,
                runSpacing: 2,
                children: [
                  for (final h in due.take(8))
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: store.habits.doneOn(h, day)
                            ? Color(h.color)
                            : Colors.transparent,
                        border: Border.all(
                          color: Color(h.color).withValues(alpha: 0.7),
                          width: 1,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.width,
    required this.first,
    required this.hours,
    required this.tasks,
    required this.nowMinutes,
  });

  final double width;
  final int first;
  final int hours;
  final List<TaskItem> tasks;
  final int? nowMinutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const hh = WeekGrid._hourHeight;
    // Side by side when hour-long blocks overlap.
    final sorted = [...tasks]
      ..sort((a, b) => a.dueMinutes!.compareTo(b.dueMinutes!));
    final laneEnds = <int>[];
    final lanes = <int, int>{};
    for (final t in sorted) {
      final start = t.dueMinutes!;
      var lane = laneEnds.indexWhere((end) => end <= start);
      if (lane < 0) {
        lane = laneEnds.length;
        laneEnds.add(0);
      }
      laneEnds[lane] = start + 60;
      lanes[t.id] = lane;
    }
    final laneCount = math.max(1, laneEnds.length);
    final laneWidth = (width - 2) / laneCount;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var h = 0; h <= hours; h++)
          Positioned(
            top: h * hh,
            left: 0,
            right: 0,
            child: Container(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        Positioned(
          top: 0,
          bottom: 0,
          left: 0,
          child: Container(
            width: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        for (final t in sorted)
          Positioned(
            top: (t.dueMinutes! - first * 60) / 60 * hh + 1,
            left: 2 + lanes[t.id]! * laneWidth,
            width: laneWidth - 2,
            height: hh - 3,
            child: _Block(task: t, height: hh - 3),
          ),
        if (nowMinutes != null &&
            nowMinutes! >= first * 60 &&
            nowMinutes! <= (first + hours) * 60)
          Positioned(
            top: (nowMinutes! - first * 60) / 60 * hh - 1,
            left: 0,
            right: 0,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: scheme.error,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(child: Container(height: 2, color: scheme.error)),
              ],
            ),
          ),
      ],
    );
  }
}

/// A task as a colored block in its list's color.
class _Block extends StatelessWidget {
  const _Block({required this.task, required this.height, this.dense = false});

  final TaskItem task;
  final double height;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = StoreScope.of(context).index.list(task.listId);
    final color = list == null ? scheme.primary : Color(list.color);
    return Padding(
      padding: dense ? const EdgeInsets.fromLTRB(1, 0, 1, 2) : EdgeInsets.zero,
      child: Material(
        color: task.isDone
            ? scheme.surfaceContainerHighest
            : color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              Navigator.of(context).push(TaskDetailScreen.route(task.id)),
          child: Container(
            height: height,
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(3, 2, 1, 2),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: task.isDone ? scheme.outline : color,
                  width: 2.5,
                ),
              ),
            ),
            child: Text(
              task.title,
              maxLines: dense ? 1 : 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.15,
                letterSpacing: -0.2,
                fontWeight: FontWeight.w600,
                color: task.isDone ? scheme.onSurfaceVariant : scheme.onSurface,
                decoration: task.isDone ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
