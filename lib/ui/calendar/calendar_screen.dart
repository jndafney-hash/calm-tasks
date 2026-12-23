import 'package:material_ui/material_ui.dart';

import '../task/task_detail_screen.dart';

import '../../core/calendar.dart';
import '../../core/dates.dart';
import '../../core/models.dart';
import '../habits/habit_widgets.dart';
import '../store_scope.dart';
import '../widgets/search_button.dart';
import '../widgets/task_tile.dart';
import 'journal_ui.dart';
import 'week_grid.dart';
import '../weather/weather_widgets.dart';
import '../widgets/bubble_card.dart';
import '../settings/test_run_link.dart';

/// Calendar with a Day / Week / Month switch. [selected] is shared with the
/// shell so its + button adds tasks on the day being looked at.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.selected});

  final ValueNotifier<DateTime> selected;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  var _view = CalendarView.month;
  var _dir = 1;

  DateTime get _day => widget.selected.value;

  @override
  void initState() {
    super.initState();
    // The journal fills itself: each day's summary is saved.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) catchUpJournal(context);
    });
  }

  void _select(DateTime d) => setState(() {
    _dir = d.isBefore(_day) ? -1 : 1;
    widget.selected.value = dayOf(d);
  });

  void _step(int dir) => setState(() {
    _dir = dir;
    widget.selected.value = stepCalendar(_day, _view, dir);
  });

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = store.now;
    final today = dayOf(now);
    final text = Theme.of(context).textTheme;
    final idx = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    final firstWeekday = idx == 0 ? DateTime.sunday : idx;
    final byDay = tasksByDay(store.index);
    final showingToday = switch (_view) {
      CalendarView.day => daysBetween(_day, today) == 0,
      CalendarView.week =>
        weekStart(_day, firstWeekday) == weekStart(today, firstWeekday),
      CalendarView.month =>
        _day.year == today.year && _day.month == today.month,
    };

    final body = switch (_view) {
      CalendarView.month => _MonthBody(
        day: _day,
        today: today,
        firstWeekday: firstWeekday,
        byDay: byDay,
        onSelect: _select,
      ),
      CalendarView.week => WeekGrid(
        days: weekDays(_day, firstWeekday),
        today: today,
        byDay: byDay,
        onOpenDay: (d) => setState(() {
          widget.selected.value = d;
          _view = CalendarView.day;
        }),
      ),
      CalendarView.day => _DayBody(day: _day, today: today, byDay: byDay),
    };

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
            child: Row(
              children: [
                _ViewMenu(
                  view: _view,
                  onChanged: (v) => setState(() => _view = v),
                ),
                const Spacer(),
                // Narrow phones: give the Today button what's left.
                Flexible(
                  child: AnimatedOpacity(
                    opacity: showingToday ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: TextButton(
                      onPressed: showingToday ? null : () => _select(today),
                      child: const Text('Today', maxLines: 1),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Previous',
                  onPressed: () => _step(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  tooltip: 'Next',
                  onPressed: () => _step(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                IconButton(
                  tooltip: 'Journal',
                  onPressed: () =>
                      Navigator.of(context).push(JournalScreen.route()),
                  icon: const Icon(Icons.menu_book_rounded),
                ),
                const SearchButton(),
                const SizedBox(width: 4),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
            child: Text(
              periodLabel(_day, _view, firstWeekday, now),
              style: text.headlineMedium,
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v < -250) _step(1);
                if (v > 250) _step(-1);
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset(0.06 * _dir, 0),
                      end: Offset.zero,
                    ).animate(a),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey(
                    '${_view.name}-${_view == CalendarView.month
                        ? '${_day.year}-${_day.month}'
                        : _view == CalendarView.week
                        ? dateKey(weekStart(_day, firstWeekday))
                        : dateKey(_day)}',
                  ),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Day / Week / Month dropdown.
class _ViewMenu extends StatelessWidget {
  const _ViewMenu({required this.view, required this.onChanged});

  final CalendarView view;
  final ValueChanged<CalendarView> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopupMenuButton<CalendarView>(
      tooltip: 'Change view',
      color: scheme.surfaceContainerLowest,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final v in CalendarView.values)
          PopupMenuItem(
            value: v,
            child: Row(
              children: [
                Icon(
                  switch (v) {
                    CalendarView.day => Icons.view_day_outlined,
                    CalendarView.week => Icons.view_week_outlined,
                    CalendarView.month => Icons.calendar_month_outlined,
                  },
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 12),
                Text(v.label),
                if (v == view) ...[
                  const Spacer(),
                  Icon(Icons.check_rounded, size: 18, color: scheme.primary),
                ],
              ],
            ),
          ),
      ],
      child: Container(
        height: 44,
        padding: const EdgeInsets.only(left: 16, right: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              view.label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ month

class _MonthBody extends StatelessWidget {
  const _MonthBody({
    required this.day,
    required this.today,
    required this.firstWeekday,
    required this.byDay,
    required this.onSelect,
  });

  final DateTime day;
  final DateTime today;
  final int firstWeekday;
  final Map<String, List<TaskItem>> byDay;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final grid = monthGrid(day, firstWeekday);
    final tasks = byDay[dateKey(day)] ?? const [];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverToBoxAdapter(
            child: BubbleCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                child: Column(
                  children: [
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
                              child: _DayCell(
                                day: d,
                                inMonth: d.month == day.month,
                                selected: daysBetween(d, day) == 0,
                                today: daysBetween(d, today) == 0,
                                tasks: byDay[dateKey(d)] ?? const [],
                                onTap: () => onSelect(d),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        _DayHeader(day: day, today: today, count: tasks.length),
        ...sectionedTaskSlivers(context, tasks, (l) => _TaskList(tasks: l)),
        _AddOn(day: day),
        TestRunLink.sliver('Calendar'),
        const SliverToBoxAdapter(child: SizedBox(height: 72)),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.today,
    required this.tasks,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool selected;
  final bool today;
  final List<TaskItem> tasks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final index = StoreScope.of(context).index;
    final open = tasks.where((t) => !t.isDone).toList();
    // A bar per open task in its list's color (up to 3).
    final colors = [
      for (final t in open.take(3))
        index.list(t.listId) == null
            ? scheme.primary
            : Color(index.list(t.listId)!.color),
    ];
    final allDone = tasks.isNotEmpty && open.isEmpty;
    // Habits ring: how much of the day's habits got done (up to today).
    final store = StoreScope.of(context);
    final (hDone, hDue) = day.isAfter(dayOf(store.now))
        ? (0, 0)
        : store.habits.dayProgress(day, firstWeekday: firstWeekdayOf(context));

    final numberColor = selected
        ? scheme.onPrimary
        : !inMonth
        ? scheme.onSurfaceVariant.withValues(alpha: 0.45)
        : today
        ? scheme.primary
        : scheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${weekdayName(day)} ${monthName(day)} ${day.day}, ${open.length} open task${open.length == 1 ? '' : 's'}',
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox(
          height: 62,
          child: Stack(
            children: [
              Positioned(
                top: 2,
                right: 2,
                child: DayWeatherIcon(day: day, size: 11),
              ),
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ProgressRing(
                      value: hDue == 0 ? 0 : hDone / hDue,
                      color: scheme.secondary,
                      track: hDue == 0
                          ? Colors.transparent
                          : scheme.secondary.withValues(alpha: 0.18),
                      size: 40,
                      stroke: 2.5,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? scheme.primary
                              : today
                              ? scheme.primaryContainer
                              : Colors.transparent,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: today || selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: numberColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 14,
                      child: allDone
                          ? Icon(
                              Icons.check_rounded,
                              size: 11,
                              color: scheme.secondary,
                            )
                          : Column(
                              children: [
                                for (final c in colors)
                                  Container(
                                    width: 20,
                                    height: 3,
                                    margin: const EdgeInsets.only(bottom: 1.5),
                                    decoration: BoxDecoration(
                                      color: inMonth
                                          ? c
                                          : c.withValues(alpha: 0.4),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                              ],
                            ),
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

// -------------------------------------------------------------------- day

class _DayBody extends StatelessWidget {
  const _DayBody({required this.day, required this.today, required this.byDay});

  final DateTime day;
  final DateTime today;
  final Map<String, List<TaskItem>> byDay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final tasks = byDay[dateKey(day)] ?? const [];
    final anytime = tasks.where((t) => t.dueMinutes == null).toList();
    final timed = tasks.where((t) => t.dueMinutes != null).toList();
    final nowMinutes = daysBetween(day, today) == 0
        ? StoreScope.of(context).now.hour * 60 +
              StoreScope.of(context).now.minute
        : null;

    Widget label(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 10),
      child: Text(s.toUpperCase(), style: text.titleSmall),
    );

    final hasHabits = StoreScope.of(context).habits
        .dueList(day, firstWeekday: firstWeekdayOf(context))
        .isNotEmpty;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: HabitStrip(day: day)),
        if (tasks.isEmpty && !hasHabits)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(40, 48, 40, 16),
              child: Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.wb_sunny_outlined,
                      size: 36,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('A free day', style: text.headlineSmall),
                ],
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: _SummaryButton(day: day),
            ),
          ),
        ),
        if (anytime.isNotEmpty) ...[
          SliverToBoxAdapter(child: label('All day')),
          ...sectionedTaskSlivers(context, anytime, (l) => _TaskList(tasks: l)),
        ],
        if (timed.isNotEmpty) ...[
          SliverToBoxAdapter(child: label('Schedule')),
          SliverList.builder(
            itemCount: timed.length,
            itemBuilder: (context, i) {
              final t = timed[i];
              final past =
                  nowMinutes != null && t.dueMinutes! < nowMinutes && !t.isDone;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 76,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 16, top: 16),
                        child: Text(
                          formatMinutes(t.dueMinutes!, use24h: use24h),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: past
                                ? scheme.onSurfaceVariant
                                : scheme.primary,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 16,
                      child: Column(
                        children: [
                          Container(
                            width: 2,
                            height: 18,
                            color: i == 0
                                ? Colors.transparent
                                : scheme.outlineVariant,
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: t.isDone
                                  ? scheme.secondary
                                  : scheme.primary,
                            ),
                          ),
                          Expanded(
                            child: Container(
                              width: 2,
                              color: i == timed.length - 1
                                  ? Colors.transparent
                                  : scheme.outlineVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
                        child: TaskTile(
                          key: ValueKey(t.id),
                          task: t,
                          showDate: false,
                          showTime: false,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        _AddOn(day: day),
        TestRunLink.sliver('Calendar'),
        const SliverToBoxAdapter(child: SizedBox(height: 72)),
      ],
    );
  }
}

// ----------------------------------------------------------------- shared

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.today,
    required this.count,
  });

  final DateTime day;
  final DateTime today;
  final int count;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final rel = relativeDay(day, today);
    final isNamed = rel == 'Today' || rel == 'Tomorrow' || rel == 'Yesterday';
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(24, 18, 24, 8),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    '${weekdayShort(day)}, ${monthShort(day)} ${day.day}'
                        .toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                ),
                if (isNamed) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                const SizedBox(width: 8),
                _SummaryButton(day: day),
              ],
            ),
            DayWeatherLine(day: day),
          ],
        ),
      ),
    );
  }
}

/// Opens the day's summary (and the journal from there).
class _SummaryButton extends StatelessWidget {
  const _SummaryButton({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    key: const ValueKey('day-summary'),
    style: FilledButton.styleFrom(
      visualDensity: VisualDensity.compact,
      shape: const StadiumBorder(),
    ),
    onPressed: () => Navigator.of(context).push(DaySummaryScreen.route(day)),
    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
    label: const Text('Summary'),
  );
}

class _TaskList extends StatelessWidget {
  const _TaskList({required this.tasks});

  final List<TaskItem> tasks;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    sliver: SliverList.separated(
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) =>
          TaskTile(key: ValueKey(tasks[i].id), task: tasks[i], showDate: false),
    ),
  );
}

class _AddOn extends StatelessWidget {
  const _AddOn({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final today = dayOf(StoreScope.of(context).now);
    final rel = relativeDay(day, today);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      sliver: SliverToBoxAdapter(
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => newTask(context, day: day),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              rel == 'Today' || rel == 'Tomorrow'
                  ? 'Add task for ${rel.toLowerCase()}'
                  : 'Add task on ${monthShort(day)} ${day.day}',
            ),
          ),
        ),
      ),
    );
  }
}
