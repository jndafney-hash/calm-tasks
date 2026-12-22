import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/task_logic.dart';
import '../habits/habit_widgets.dart';
import '../settings/settings_screen.dart';
import '../task/task_detail_screen.dart';
import '../widgets/quick_add_sheet.dart';
import '../store_scope.dart';
import '../widgets/check_circle.dart';
import '../widgets/search_button.dart';
import '../widgets/task_tile.dart';
import '../widgets/update_card.dart';
import '../lists/list_detail_screen.dart';
import '../lists/lists_screen.dart';
import '../projects/project_screen.dart';
import '../widgets/bouncy.dart';
import '../tools/tools_bar.dart';
import '../../platform/parcel_tracker.dart';
import '../../platform/weather_service.dart';
import '../weather/weather_effects.dart';
import '../weather/weather_widgets.dart';
import '../widgets/bubble_card.dart';
import '../food/food_today_card.dart';
import '../appointments/appointments.dart';

/// "Today": greeting, list filter chips, and tasks grouped into
/// Overdue / Today / Tomorrow / Upcoming / Anytime (grouped by project / list).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onHabits});

  /// Opens the Habits tab.
  final VoidCallback? onHabits;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _sky = GlobalKey<WeatherBackdropState>();
  WeatherService? _weather;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = WeatherService.of(StoreScope.read(context));
    if (w != _weather) {
      _weather?.removeListener(_weatherChanged);
      _weather = w..addListener(_weatherChanged);
      w.refresh();
      ParcelTracker.of(StoreScope.read(context)).refresh();
    }
  }

  void _weatherChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _weather?.removeListener(_weatherChanged);
    super.dispose();
  }

  int? _filter;
  final _collapsed = <Bucket>{};

  /// Projects mode: the same tasks, grouped by project / list, on a
  /// deeper shade of the theme. Remembered.
  bool _projects(BuildContext context) =>
      StoreScope.of(context).pref('today_mode') == 'projects';

  /// Appointments mode: upcoming appointments, in teal.
  bool _appointments(BuildContext context) =>
      StoreScope.of(context).pref('today_mode') == 'appointments';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final now = store.now;
    if (_filter != null && index.list(_filter) == null) _filter = null;
    final groups = index.home(now, listId: _filter);
    final left = index.leftToday(now);
    final topLists = index.subLists(null).where((l) => !l.archived).toList();
    final today = dayOf(now);
    final (habitsDone, habitsDue) = store.habits.dayProgress(
      today,
      firstWeekday: firstWeekdayOf(context),
    );
    // Today's ring: tasks due today (done or not) plus today's habits.
    final todayTasks = index.home(now)[Bucket.today] ?? const [];
    final tasksDone = todayTasks.where((t) => t.isDone).length;
    final ringTotal = todayTasks.length + habitsDue;
    final ringDone = tasksDone + habitsDone;

    final projects = _projects(context);
    final appointments = _appointments(context);
    final base = Theme.of(context);
    final shaded = projects
        ? projectShade(base)
        : appointments
        ? appointmentShade(base)
        : base;

    return AnimatedTheme(
      data: shaded,
      duration: const Duration(milliseconds: 350),
      child: Builder(
        builder: (context) => AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          color: projects || appointments
              ? shaded.colorScheme.surface
              : Colors.transparent,
          child: _body(
            context,
            groups,
            left,
            topLists,
            today,
            habitsDue,
            ringDone,
            ringTotal,
            now,
            projects,
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    Map<Bucket, List<TaskItem>> groups,
    int left,
    List<TaskList> topLists,
    DateTime today,
    int habitsDue,
    int ringDone,
    int ringTotal,
    DateTime now,
    bool projects,
  ) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final weather = WeatherService.of(store);
    final now0 = weather.shown?.current;
    return Stack(
      children: [
        if (now0 != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: WeatherBackdrop(key: _sky, weather: now0),
          ),
        CustomScrollView(
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              headerDate(now),
                              style: text.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'Lists and projects',
                            style: IconButton.styleFrom(
                              backgroundColor: scheme.surfaceContainerLowest,
                              foregroundColor: scheme.primary,
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () =>
                                Navigator.of(context).push(ListsScreen.route()),
                            icon: const Icon(
                              Icons.format_list_bulleted_rounded,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const SearchButton(),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            tooltip: 'Settings',
                            style: IconButton.styleFrom(
                              backgroundColor: scheme.surfaceContainerLowest,
                              foregroundColor: scheme.primary,
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () =>
                                Navigator.of(context)
                                    .push(SettingsScreen.route()),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(greeting(now), style: text.displaySmall),
                      if (weather.shown != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 2),
                          child: WeatherPill(
                            service: weather,
                            onTap: () {
                              _sky.currentState?.play();
                              showForecast(context, weather);
                            },
                          ),
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (ringTotal > 0) ...[
                            ProgressRing(
                              value: ringDone / ringTotal,
                              color: scheme.secondary,
                              size: 22,
                              stroke: 3.5,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              ringTotal > 0
                                  ? '$ringDone of $ringTotal done'
                                        '${left > 0 ? ' · $left task${left == 1 ? '' : 's'} left' : ' · enjoy it'}'
                                  : left == 0
                                  ? 'Nothing left for today · enjoy it'
                                  : '$left task${left == 1 ? '' : 's'} left today · take it easy',
                              style: text.bodyLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: UpdateCard()),
            const SliverToBoxAdapter(child: ToolsBar()),
            const SliverToBoxAdapter(child: FoodTodayCard()),
            SliverToBoxAdapter(
              child: HabitStrip(
                day: today,
                onSeeAll: widget.onHabits,
                waterCards: true,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: scheme.primary,
                    selectedForegroundColor: scheme.onPrimary,
                    foregroundColor: scheme.onSurfaceVariant,
                    backgroundColor: scheme.surfaceContainerLowest,
                    side: BorderSide(color: scheme.outlineVariant),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    textStyle: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(fontSize: 13.5),
                  ),
                  segments: const [
                    ButtonSegment(value: 'tasks', label: Text('Tasks')),
                    ButtonSegment(value: 'projects', label: Text('Projects')),
                    ButtonSegment(
                      value: 'appointments',
                      label: Text('Appointments', maxLines: 1, softWrap: false),
                    ),
                  ],
                  selected: {
                    projects
                        ? 'projects'
                        : _appointments(context)
                        ? 'appointments'
                        : 'tasks',
                  },
                  onSelectionChanged: (v) =>
                      store.setPref('today_mode', v.first),
                ),
              ),
            ),
            if (projects)
              ..._projectMode(context, groups)
            else if (_appointments(context))
              ...appointmentSlivers(context)
            else ...[
              if (topLists.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 64,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 10),
                      children: [
                        _FilterChip(
                          label: 'All',
                          color: null,
                          selected: _filter == null,
                          onTap: () => setState(() => _filter = null),
                        ),
                        for (final l in topLists) ...[
                          const SizedBox(width: 8),
                          _FilterChip(
                            label: l.name,
                            color: Color(l.color),
                            selected: _filter == l.id,
                            onTap: () => setState(
                              () => _filter = _filter == l.id ? null : l.id,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              if (groups.isEmpty && habitsDue == 0)
                const SliverFillRemaining(hasScrollBody: false, child: _Empty())
              else
                for (final MapEntry(key: bucket, value: tasks)
                    in groups.entries) ...[
                  SliverToBoxAdapter(
                    child: _SectionHeader(
                      bucket: bucket,
                      count: tasks.where((t) => !t.isDone).length,
                      collapsed: _collapsed.contains(bucket),
                      onTap: () => setState(
                        () => _collapsed.contains(bucket)
                            ? _collapsed.remove(bucket)
                            : _collapsed.add(bucket),
                      ),
                    ),
                  ),
                  if (!_collapsed.contains(bucket) && bucket == Bucket.someday)
                    ..._byHome(context, tasks)
                  else if (!_collapsed.contains(bucket))
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.separated(
                        itemCount: tasks.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) => TaskTile(
                          key: ValueKey(tasks[i].id),
                          task: tasks[i],
                          showDate: bucket != Bucket.today,
                        ),
                      ),
                    ),
                ],
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ],
    );
  }

  /// One card per project and list: progress, what's next, what's due.
  List<Widget> _projectMode(
    BuildContext context,
    Map<Bucket, List<TaskItem>> groups,
  ) {
    final store = StoreScope.of(context);
    final cards = store.index.summaries(store.now);
    if (cards.isEmpty) {
      return const [SliverFillRemaining(hasScrollBody: false, child: _Empty())];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        sliver: SliverList.separated(
          itemCount: cards.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _ProjectCard(summary: cards[i]),
        ),
      ),
    ];
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.summary});

  final ListSummary summary;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l = summary.list;
    final color = l == null ? scheme.outline : Color(l.color);
    final notes = l != null && l.isProject ? store.notesFor(l.id).length : 0;
    final next = summary.next;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    void open() => Navigator.of(context).push(
      l != null && l.isProject
          ? ProjectScreen.route(l.id)
          : ListDetailScreen.route(l?.id),
    );

    final facts = <(IconData, String, Color?)>[
      if (summary.overdue > 0)
        (
          Icons.error_outline_rounded,
          '${summary.overdue} overdue',
          scheme.error,
        ),
      if (summary.dueSoon > 0)
        (Icons.event_rounded, '${summary.dueSoon} due this week', null),
      if (notes > 0)
        (
          Icons.sticky_note_2_outlined,
          '$notes note${notes == 1 ? '' : 's'}',
          null,
        ),
      if (summary.open == 0 && summary.done > 0)
        (Icons.celebration_outlined, 'All done', scheme.primary),
    ];

    return Bouncy(
      child: BubbleCard(
        tint: color,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProgressRing(
                      value: summary.progress,
                      color: color,
                      size: 44,
                      stroke: 4,
                      child: Icon(
                        l == null
                            ? Icons.inbox_rounded
                            : l.isProject
                            ? Icons.work_outline_rounded
                            : l.isFolder
                            ? Icons.folder_rounded
                            : Icons.checklist_rounded,
                        size: 20,
                        color: color,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l?.name ?? 'Inbox',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            summary.open + summary.done == 0
                                ? 'Nothing here yet'
                                : '${summary.open} open · ${summary.done} done',
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Add a task to ${l?.name ?? 'Inbox'}',
                      onPressed: () =>
                          showQuickAdd(context, listId: l?.id, someday: true),
                      icon: Icon(Icons.add_rounded, color: scheme.primary),
                    ),
                  ],
                ),
                if (next != null) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        Navigator.of(context)
                            .push(TaskDetailScreen.route(next.id)),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            height: 32,
                            child: CheckCircle(
                              done: false,
                              color: color,
                              onTap: () => store.toggleDone(next.id),
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'NEXT UP',
                                  style: text.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    letterSpacing: 1,
                                  ),
                                ),
                                Text(
                                  next.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          if (next.due != null)
                            Text(
                              [
                                relativeDay(next.due!, store.now),
                                if (next.dueMinutes != null)
                                  formatMinutes(
                                    next.dueMinutes!,
                                    use24h: use24h,
                                  ),
                              ].join(' · '),
                              style: text.labelMedium?.copyWith(
                                color: daysBetween(store.now, next.due!) < 0
                                    ? scheme.error
                                    : scheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      for (final (icon, label, c) in facts)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 15,
                              color: c ?? scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              label,
                              style: text.labelMedium?.copyWith(
                                color: c ?? scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A deeper shade of [base]: richer primary, surfaces tinted with it.
ThemeData projectShade(ThemeData base) {
  final s = base.colorScheme;
  final dark = base.brightness == Brightness.dark;
  final primary = dark
      ? Color.lerp(s.primary, Colors.white, 0.12)!
      : Color.lerp(s.primary, Colors.black, 0.22)!;
  Color tint(Color c, double a) =>
      Color.alphaBlend(s.primary.withValues(alpha: a), c);
  return base.copyWith(
    colorScheme: s.copyWith(
      primary: primary,
      secondary: primary,
      surface: tint(s.surface, dark ? 0.12 : 0.10),
      surfaceContainerLowest: tint(
        s.surfaceContainerLowest,
        dark ? 0.06 : 0.03,
      ),
      surfaceContainerLow: tint(s.surfaceContainerLow, dark ? 0.12 : 0.10),
      surfaceContainer: tint(s.surfaceContainer, dark ? 0.14 : 0.12),
      surfaceContainerHigh: tint(s.surfaceContainerHigh, dark ? 0.16 : 0.14),
      secondaryContainer: tint(s.secondaryContainer, 0.18),
    ),
  );
}

/// Anytime tasks under their project or list, each a small heading that
/// opens it.
List<Widget> _byHome(
  BuildContext context,
  List<TaskItem> tasks, {
  bool showDate = false,
}) {
  final store = StoreScope.of(context);
  final scheme = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  final out = <Widget>[];
  for (final (list, items) in groupByHome(store.index, tasks)) {
    final open = items.where((t) => !t.isDone).length;
    out.add(
      SliverToBoxAdapter(
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            list != null && list.isProject
                ? ProjectScreen.route(list.id)
                : ListDetailScreen.route(list?.id),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 10, 20, 8),
            child: Row(
              children: [
                if (list == null)
                  Icon(Icons.inbox_rounded, size: 16, color: scheme.outline)
                else if (list.isProject)
                  Icon(
                    Icons.work_outline_rounded,
                    size: 16,
                    color: Color(list.color),
                  )
                else
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: Color(list.color),
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    list?.name ?? 'Inbox',
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (open > 0) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$open',
                    style: text.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
                  ),
                ],
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    out.add(
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        sliver: SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, i) => TaskTile(
            key: ValueKey(items[i].id),
            task: items[i],
            showDate: showDate,
            // The heading already names the list; a project's section
            // still shows.
            showList: items[i].listId != list?.id,
          ),
        ),
      ),
    );
  }
  return out;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.bucket,
    required this.count,
    required this.collapsed,
    required this.onTap,
  });

  final Bucket bucket;
  final int count;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 20, 10),
        child: Row(
          children: [
            Text(bucket.label.toUpperCase(), style: text.titleSmall),
            const SizedBox(width: 8),
            if (count > 0)
              Text(
                '$count',
                style: text.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            const Spacer(),
            AnimatedRotation(
              turns: collapsed ? -0.25 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(
                Icons.expand_more_rounded,
                color: scheme.onSurfaceVariant,
                semanticLabel: collapsed ? 'Expand' : 'Collapse',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListDot(
                    color ?? (selected ? scheme.onPrimary : scheme.primary),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: selected ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 40, 40, 140),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.water_rounded, size: 44, color: scheme.primary),
          ),
          const SizedBox(height: 20),
          Text('All calm', style: text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Nothing here. Tap + to add a task.',
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
