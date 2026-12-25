import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'daily_card.dart';

import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';
import '../projects/vibe_panel.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/dates.dart';
import '../../core/palette.dart';
import '../widgets/color_picker.dart';
import '../../core/models.dart';
import '../../core/task_logic.dart';
import '../habits/habit_widgets.dart';
import '../settings/settings_screen.dart';
import '../task/task_detail_screen.dart';
import '../hub/home_tools.dart';
import '../store_scope.dart';
import 'all_screens.dart';
import '../widgets/check_circle.dart';
import '../widgets/search_button.dart';
import '../widgets/task_tile.dart';
import '../widgets/api_low_banner.dart';
import '../widgets/update_card.dart';
import '../lists/list_detail_screen.dart';
import '../lists/lists_screen.dart';
import '../lists/edit_list_sheet.dart';
import '../projects/project_logo.dart';
import '../../core/blocks.dart';
import '../../data/project_extras.dart';
import '../projects/project_card_test_run.dart';
import '../projects/project_extras_ui.dart';
import '../projects/hold_refresh.dart';
import '../projects/question_box.dart';
import '../projects/render_review.dart';
import '../projects/project_screen.dart';
import '../../data/task_store.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bouncy.dart';
import '../tools/tools_bar.dart';
import '../../platform/parcel_tracker.dart';
import '../../platform/weather_service.dart';
import '../weather/screen_weather.dart';
import '../weather/weather_effects.dart';
import '../weather/weather_widgets.dart';
import '../widgets/bubble_card.dart';
import '../food/food_today_card.dart';
import '../appointments/appointments.dart';
import '../widgets/keep_place.dart';
import '../settings/build_changelog.dart';
import '../settings/test_run_bits.dart' show liftWhileDragging;
import '../settings/test_run_link.dart';
import '../habits/goals_ui.dart';
import '../projects/gaming_today.dart';
import '../projects/panel_home.dart';
import '../settings/backup_ask.dart';
import 'hobby_starter_ui.dart';
import 'hobby_today.dart';
import '../projects/vibe_hobby.dart';

import '../widgets/shortcut_dock.dart';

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
  final _screenFx = GlobalKey<ScreenWeatherState>();

  /// 0 at the top, 1 once scrolled a little: how strong the view's color is.
  final _scrolled = ValueNotifier<double>(0);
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
      // Vibe code projects: GitHub news (at most every 15 minutes).
      VibeSync.of(StoreScope.read(context)).sync();
      // Build 273: once, ask where daily backups go.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) askBackupFolderOnce(context);
      });
    }
  }

  void _weatherChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _weather?.removeListener(_weatherChanged);
    _scrolled.dispose();
    for (final c in _scrolls.values) {
      c.dispose();
    }
    super.dispose();
  }

  int? _filter;

  /// One scroll controller per view. Switching view never jumps to the
  /// top (build 169, the user's request): a view you've been to comes
  /// back where you left it; a new one opens at the same spot as the one
  /// you were on (as far as it goes).
  final _scrolls = <String, ScrollController>{};
  final _spots = <String, double>{};
  String? _lastMode;
  int _modeSwitches = 0;
  ScrollController _scrollFor(String mode) {
    final last = _lastMode;
    if (last != null && last != mode) {
      _modeSwitches++;
      final old = _scrolls.remove(last);
      final here = old != null && old.hasClients ? old.offset : 0.0;
      _spots[last] = here;
      _scrolls.remove(mode)?.dispose();
      _scrolls[mode] = ScrollController(
        initialScrollOffset: _spots[mode] ?? here,
        keepScrollOffset: false,
      );
      // Let go of it after this frame (the old list may still hold it).
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    }
    _lastMode = mode;
    return _scrolls.putIfAbsent(mode, ScrollController.new);
  }

  /// Folded sections: Upcoming and Backlog start folded each time (▸ to
  /// open); Today and what's due soon stay open.
  final _collapsed = <Bucket>{Bucket.upcoming, Bucket.someday};

  /// Overdue starts folded (build 243); opening it lasts for the day
  /// (pref `overdue.open` = that day).
  String get _day {
    final n = StoreScope.read(context).now;
    return '${n.year}-${n.month}-${n.day}';
  }

  bool _isFolded(Bucket b) => b == Bucket.overdue
      ? StoreScope.read(context).pref('overdue.open') != _day
      : _collapsed.contains(b);

  void _toggle(Bucket b) {
    if (b == Bucket.overdue) {
      StoreScope.read(context)
          .setPref('overdue.open', _isFolded(b) ? _day : '');
      return;
    }
    setState(
      () => _collapsed.contains(b) ? _collapsed.remove(b) : _collapsed.add(b),
    );
  }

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
    // Appointments live in their own tab (and on the calendar), not here.
    // Appointments live in their own view, projects (with hobbies and
    // goals) in theirs: Tasks is just tasks (and the calendar shows all).
    final appts = appointmentListId(store);
    final away = <int>{
      if (appts != null) ...index.listAndDescendants(appts),
      for (final l in index.lists)
        if (l.isFolder || l.isProject) ...index.listAndDescendants(l.id),
    };
    if (_filter != null && away.contains(_filter)) _filter = null;
    final groups = index.home(now, listId: _filter, without: away);
    final left = index.leftToday(now, without: away);
    final topLists = index
        .subLists(null)
        .where((l) => !l.archived && !away.contains(l.id))
        .toList();
    final today = dayOf(now);
    final (habitsDone, habitsDue) = store.habits.dayProgress(
      today,
      firstWeekday: firstWeekdayOf(context),
    );
    // Today's ring: tasks due today (done or not) plus today's habits.
    final todayTasks = index.home(now, without: away)[Bucket.today] ?? const [];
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
        : modeShade(base, todayModeColor('tasks'));

    return AnimatedTheme(
      data: shaded,
      duration: const Duration(milliseconds: 350),
      child: Builder(
        builder: (context) => Container(
          color: Colors.transparent,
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
    final prodOpen =
        StoreScope.of(context).pref('home.collapsed.productivity') != '1';
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final weather = WeatherService.of(store);
    final now0 = weather.shown?.current;
    return Stack(
      children: [
        // Always in the stack (empty without weather), so the weather
        // coming or going never rebuilds the list below.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: now0 == null
              ? const SizedBox.shrink()
              : WeatherBackdrop(key: _sky, weather: now0, covered: _scrolled),
        ),
        // The view's color: clear at the top (the weather shows), fading
        // in as you scroll, so the open view is always clear.
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<double>(
              valueListenable: _scrolled,
              builder: (context, t, _) {
                final c = scheme.surface;
                return TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: c),
                  duration: const Duration(milliseconds: 350),
                  builder: (context, c, _) => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          c!.withValues(alpha: t),
                          c.withValues(alpha: t),
                          c,
                        ],
                        stops: const [0, 0.42, 0.62],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) {
            if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
              _scrolled.value = (n.metrics.pixels / 240).clamp(0.0, 1.0);
            }
            return false;
          },
          child: Place(
            // Each view (tasks, projects, appointments) keeps its place.
            key: ValueKey(StoreScope.of(context).pref('today_mode')),
            id: 'today.${StoreScope.of(context).pref('today_mode') ?? 'tasks'}',
            child: CustomScrollView(
              key: PageStorageKey(
                'today-${StoreScope.of(context).pref('today_mode') ?? 'tasks'}-$_modeSwitches',
              ),
              // Today keeps its own spot: taps, rebuilds and changing view
              // never send it back to the top.
              controller: _scrollFor(
                StoreScope.of(context).pref('today_mode') ?? 'tasks',
              ),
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
                              // One line, shrinking a little if the
                              // header buttons need the room.
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    headerDate(now),
                                    maxLines: 1,
                                    style: text.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton.filledTonal(
                                tooltip: 'Lists and projects',
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      scheme.surfaceContainerLowest,
                                  foregroundColor: scheme.primary,
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: () =>
                                    Navigator.of(context)
                                        .push(ListsScreen.route()),
                                icon: const Icon(
                                  Icons.format_list_bulleted_rounded,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const SearchButton(),
                              const SizedBox(width: 4),
                              TrashButton(
                                tonal: true,
                                section: switch (store.pref('today_mode')) {
                                  'projects' => TrashSection.projects,
                                  'appointments' => TrashSection.appointments,
                                  _ => TrashSection.tasks,
                                },
                              ),
                              const SizedBox(width: 4),
                              IconButton.filledTonal(
                                tooltip: 'Settings',
                                style: IconButton.styleFrom(
                                  backgroundColor:
                                      scheme.surfaceContainerLowest,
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
                          DailyCard(greeting: greeting(now)),
                          if (weather.shown != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 2),
                              child: WeatherPill(
                                service: weather,
                                onTap: () {
                                  _sky.currentState?.play();
                                  _screenFx.currentState?.play();
                                  showForecast(context, weather);
                                },
                              ),
                            ),
                          // Open sky: room for the weather to play, clear
                          // of the content (tap it to play again).
                          if (weather.shown != null)
                            GestureDetector(
                              key: const ValueKey('sky-window'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                _sky.currentState?.play();
                                _screenFx.currentState?.play();
                              },
                              child: const SizedBox(
                                height: 96,
                                width: double.infinity,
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
                const SliverToBoxAdapter(child: ApiLowBanner()),
                const SliverToBoxAdapter(child: ToolsBar()),
                const SliverToBoxAdapter(child: HomeToolCards()),
                const SliverToBoxAdapter(child: FoodTodayCard()),
                SliverToBoxAdapter(
                  child: HabitStrip(
                    day: today,
                    onSeeAll: widget.onHabits,
                    waterCards: true,
                  ),
                ),
                // PRODUCTIVITY: Tasks / Projects / Appointments, folds away.
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 12, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FoldChevron(
                        key: const ValueKey('fold-productivity'),
                        folded: !prodOpen,
                        onTap: () => store.setPref(
                          'home.collapsed.productivity',
                          prodOpen ? '1' : '0',
                        ),
                        child: Text('PRODUCTIVITY', style: text.titleSmall),
                      ),
                    ),
                  ),
                ),
                if (prodOpen)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      child: Builder(
                        builder: (context) {
                          final mode = projects
                              ? 'projects'
                              : _appointments(context)
                              ? 'appointments'
                              : 'tasks';
                          // Shrinks a little if needed so the whole word
                          // ("Appointments") always shows.
                          Widget label(String m, String text) => FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              text,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                color: m == mode
                                    ? Colors.white
                                    : todayModeColor(m),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                          final switcher = SegmentedButton<String>(
                            showSelectedIcon: false,
                            style: SegmentedButton.styleFrom(
                              selectedBackgroundColor: todayModeColor(mode),
                              backgroundColor: scheme.surfaceContainerLowest,
                              side: BorderSide(
                                color: todayModeColor(mode)
                                    .withValues(alpha: 0.45),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              textStyle: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(fontSize: 13.5),
                            ),
                            segments: [
                              ButtonSegment(
                                value: 'tasks',
                                label: label('tasks', 'Tasks'),
                              ),
                              ButtonSegment(
                                value: 'projects',
                                label: label('projects', 'Projects'),
                              ),
                              ButtonSegment(
                                value: 'appointments',
                                label: label('appointments', 'Appointments'),
                              ),
                            ],
                            selected: {mode},
                            onSelectionChanged: (v) =>
                                store.setPref('today_mode', v.first),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              switcher,
                              // Changes with the view, like "All habits".
                              // Build 286: in Tasks it sits on Today's row.
                              if (mode != 'tasks')
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    key: const ValueKey('all-for-view'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: todayModeColor(mode),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () =>
                                        Navigator.of(context)
                                            .push(allRoute(mode)),
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      child: Text(switch (mode) {
                                        'projects' => 'All projects',
                                        'appointments' => 'All appointments',
                                        _ => 'All tasks',
                                      }, key: ValueKey(mode)),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                if (!prodOpen)
                  const SliverToBoxAdapter(child: SizedBox(height: 120))
                else if (projects)
                  ..._projectMode(context, groups)
                else if (_appointments(context))
                  ...appointmentSlivers(context)
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      // Build 251: Today is the title, in the same spot as
                      // Hobbies and Coming up; tap it to fold the list.
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TabTitle(
                                  key: const ValueKey('section-today'),
                                  title: 'Today',
                                  subtitle: () {
                                    final now = StoreScope.read(context).now;
                                    final n = (groups[Bucket.today] ?? const [])
                                        .where((t) => !t.isDone)
                                        .length;
                                    return '${weekdayShort(now)}, ${monthShort(now)} '
                                        '${now.day}${n > 0 ? ' · $n task${n == 1 ? '' : 's'}' : ''}';
                                  }(),
                                  color: todayModeColor('tasks'),
                                  dropdown: true,
                                  onTap: () => _toggle(Bucket.today),
                                ),
                              ),
                              TextButton(
                                key: const ValueKey('all-for-view'),
                                style: TextButton.styleFrom(
                                  foregroundColor: todayModeColor('tasks'),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () =>
                                    Navigator.of(context)
                                        .push(allRoute('tasks')),
                                child: const Text('All tasks'),
                              ),
                            ],
                          ),
                          BigAddButton(
                            key: const ValueKey('add-task'),
                            color: todayModeColor('tasks'),
                            icon: Icons.add_rounded,
                            label: 'Task',
                            onPressed: () => newTask(context, listId: _filter),
                          ),
                        ],
                      ),
                    ),
                  ),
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
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: _Empty(),
                    )
                  else
                    for (final MapEntry(key: bucket, value: tasks)
                        in groups.entries) ...[
                      if (bucket == Bucket.today)
                        const SliverToBoxAdapter(child: SizedBox(height: 10))
                      else
                        SliverToBoxAdapter(
                          child: _SectionHeader(
                            bucket: bucket,
                            count: tasks.where((t) => !t.isDone).length,
                            collapsed: _isFolded(bucket),
                            onTap: () => _toggle(bucket),
                          ),
                        ),
                      if (!_isFolded(bucket) && bucket == Bucket.someday)
                        ..._byHome(context, tasks)
                      else if (!_isFolded(bucket) && bucket == Bucket.today)
                        // Today sits on a soft tinted panel, so it stands
                        // out without shouting.
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          sliver: DecoratedSliver(
                            key: const ValueKey('today-panel'),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            sliver: SliverPadding(
                              padding: const EdgeInsets.all(8),
                              sliver: SliverList.separated(
                                itemCount: tasks.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, i) => TaskTile(
                                  key: ValueKey(tasks[i].id),
                                  task: tasks[i],
                                  showDate: false,
                                ),
                              ),
                            ),
                          ),
                        )
                      else if (!_isFolded(bucket))
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverList.separated(
                            itemCount: tasks.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => TaskTile(
                              key: ValueKey(tasks[i].id),
                              task: tasks[i],
                              showDate: bucket != Bucket.today,
                            ),
                          ),
                        ),
                    ],
                ],
                TestRunLink.sliver('Today'),
                const SliverToBoxAdapter(child: SizedBox(height: 72)),
              ],
            ),
          ),
        ),
        // Rain on the glass, snow, or wind over the whole page (build 215).
        if (now0 != null)
          Positioned.fill(
            child: ScreenWeather(
              key: _screenFx,
              weather: now0,
              windy: now0.wind >= (weather.fahrenheit ? 15 : 24),
            ),
          ),
      ],
    );
  }

  /// One card per project and list: progress, what's next, what's due.
  /// Projects: your areas (Video games, Clay…), each with its projects.
  List<Widget> _projectMode(
    BuildContext context,
    Map<Bucket, List<TaskItem>> groups,
  ) {
    final store = StoreScope.of(context);
    final index = store.index;
    final folders = [
      for (final l in index.subLists(null))
        if (l.isFolder && !l.archived) l,
    ];
    // Goals live in Habits now; areas are hobbies, Home & Life or
    // Ventures (pref `area.kind.<id>`).
    List<TaskList> of(AreaKind k) => [
      for (final f in folders)
        if (areaKindOf(store, f.id) == k) f,
    ];
    // One kind at a time (build 223): pick it from the ▾ on the title;
    // the add button follows it. Pref `projects.kind`.
    final kind = shownKind(store);
    final areas = of(kind);
    final loose = [
      if (kind == AreaKind.hobby)
        for (final l in index.subLists(null))
          if (l.isProject && !l.archived) l,
    ];
    return [
      // Build 241: three add buttons, one per kind, in its shade of green
      // (like New task / New appointment on the other tabs).
      // Build 251: the kind is the title (tap to switch), then its buttons.
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabTitle(
                key: ValueKey('kind-${kind.name}'),
                title: kind.label,
                subtitle: '${areas.length} · ${kind.blurb}',
                dropdown: true,
                color: kind.color,
                onTap: () => pickShownKind(context),
              ),
              _KindAddRow(shown: kind),
            ],
          ),
        ),
      ),
      // Two or more questions from Claude: one strip that leads to them.
      const SliverToBoxAdapter(child: _QuestionsStrip()),
      // Build 318: renders waiting for you (blue hand) → the Renders page.
      const SliverToBoxAdapter(child: RendersStrip()),
      if (folders.isEmpty && loose.isEmpty && kind == AreaKind.hobby)
        const SliverToBoxAdapter(child: _AreasIntro()),
      if (folders.isNotEmpty || loose.isNotEmpty) ...[
        if (areas.isEmpty && loose.isEmpty)
          SliverToBoxAdapter(child: _EmptyKind(kind.empty)),
        for (final a in areas)
          SliverToBoxAdapter(
            child: _AreaSection(
              area: a,
              first: a == areas.first,
              last: a == areas.last,
              all: areas,
            ),
          ),
        if (loose.isNotEmpty)
          const SliverToBoxAdapter(child: _AreaSection(area: null)),
      ],
      // Build 273: one tap brings the hobbies with pages of their own
      // (below your areas, so nothing you have moves).
      if (kind == AreaKind.hobby) ...[
        const SliverToBoxAdapter(child: HobbyStarterCard()),
      ],
      // The page's own Test Run link follows (it was shown twice).
    ];
  }
}

/// Which kind of area the Projects view shows (pref `projects.kind`).
AreaKind shownKind(TaskStore store) => switch (store.pref('projects.kind')) {
  'home' => AreaKind.home,
  'venture' => AreaKind.venture,
  _ => AreaKind.hobby,
};

Future<void> setShownKind(TaskStore store, AreaKind k) =>
    store.setPref('projects.kind', k == AreaKind.hobby ? '' : k.name);

/// The ▾ menu on the kind title: Hobbies, Ventures, Home & Life.
Future<void> pickShownKind(BuildContext context) async {
  final store = StoreScope.read(context);
  final now = shownKind(store);
  int count(AreaKind k) => [
    for (final l in store.index.subLists(null))
      if (l.isFolder && !l.archived && areaKindOf(store, l.id) == k) l,
  ].length;
  final picked = await showModalBottomSheet<AreaKind>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                'Show projects for',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final k in AreaKind.values)
              ListTile(
                key: ValueKey('kind-pick-${k.name}'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                selected: k == now,
                selectedTileColor: k.color.withValues(alpha: 0.12),
                selectedColor: k.color,
                leading: CircleAvatar(
                  backgroundColor: k.color.withValues(alpha: 0.16),
                  child: Icon(k.icon, color: k.color),
                ),
                title: Text(
                  k.label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(k.blurb),
                trailing: Text(
                  k == now ? '${count(k)} ✓' : '${count(k)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onTap: () => Navigator.pop(context, k),
              ),
          ],
        ),
      ),
    ),
  );
  if (picked != null && picked != now) await setShownKind(store, picked);
}

/// New hobby · New venture · Home & Life: dark, medium and light green.
/// Tapping one shows that kind and starts a new one there.
class _KindAddRow extends StatelessWidget {
  const _KindAddRow({required this.shown});
  final AreaKind shown;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, k) in const [
        AreaKind.hobby,
        AreaKind.venture,
        AreaKind.home,
      ].indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        // Build 249: the same look as New task / New appointment.
        Expanded(
          // Wider for the longer label, so all three read the same size.
          flex: switch (k) {
            AreaKind.hobby => 10,
            AreaKind.venture => 11,
            AreaKind.home => 14,
          },
          child: BigAddButton(
            key: ValueKey('kind-add-${k.name}'),
            color: k.color,
            foreground: k == AreaKind.home ? const Color(0xFF1F4A2A) : null,
            icon: Icons.add_rounded,
            label: switch (k) {
              AreaKind.hobby => 'Hobby',
              AreaKind.venture => 'Venture',
              AreaKind.home => 'Home & Life',
            },
            onPressed: () async {
              if (k != shown) await setShownKind(StoreScope.read(context), k);
              if (context.mounted) await newArea(context, kind: k);
            },
          ),
        ),
      ],
    ],
  );
}

class _EmptyKind extends StatelessWidget {
  const _EmptyKind(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(68, 6, 24, 4),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

/// What an area is for: the fun stuff, home and everyday life, or
/// ventures (career, business, money). Pref `area.kind.<id>`.
enum AreaKind {
  hobby(
    'Hobbies',
    Icons.palette_outlined,
    Color(0xFF2F6B3F),
    'The fun stuff',
    'Hobby',
    'No hobbies yet: clay, video games, hikes…',
  ),
  home(
    'Home & Life',
    Icons.home_rounded,
    Color(0xFF7FB069),
    'Your space and everyday life',
    'Area',
    'Nothing here yet: your room, the garden, a move, the car…',
  ),
  venture(
    'Ventures',
    Icons.rocket_launch_rounded,
    Color(0xFF4F8A55),
    'Career, side business, money',
    'Venture',
    'No ventures yet: a side business, a new job, savings…',
  );

  const AreaKind(
    this.label,
    this.icon,
    this.color,
    this.blurb,
    this.addLabel,
    this.empty,
  );
  final String label;
  final IconData icon;
  final Color color;
  final String blurb;
  final String addLabel;
  final String empty;
}

AreaKind areaKindOf(TaskStore store, int id) =>
    switch (store.pref('area.kind.$id')) {
      'home' => AreaKind.home,
      'venture' => AreaKind.venture,
      _ => AreaKind.hobby,
    };

Future<void> setAreaKind(TaskStore store, int id, AreaKind k) =>
    store.setPref('area.kind.$id', k == AreaKind.hobby ? '' : k.name);

/// Goals are folders like hobbies, marked with pref `goal.<id>`.
bool isGoal(TaskStore store, int id) => store.pref('goal.$id') == '1';

/// Goals: deep forest green; hobbies: leaf green (one natural family).
const goalColor = Color(0xFF2F6B4A);
// Kinds are shades of green (build 233): dark hobbies, medium
// ventures, light Home & Life.
const hobbyColor = Color(0xFF2F6B3F);

/// First time: what areas are, with a few to start from.
class _AreasIntro extends StatelessWidget {
  const _AreasIntro();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: BubbleCard(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hobbies → projects',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Make a hobby for each thing you’re into (Video games, '
                'Clay…). Goals you measure (Lose weight…) live in Habits. '
                'Inside a hobby, add the projects you’re working on; '
                'each project holds the task lists, shopping lists, notes '
                'and files you add to it.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (name, color) in const [
                    ('Video games', 0xFF7BAE5F),
                    ('Clay', 0xFF8A9A5B),
                    ('Vibe coding', 0xFF5C9468),
                    ('Home', 0xFF8DBA7A),
                  ])
                    ActionChip(
                      avatar: Icon(Icons.add_rounded, color: Color(color)),
                      label: Text(name),
                      onPressed: () => StoreScope.read(context)
                          .addList(name, color: color, kind: ListKind.folder),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One area: a heading (name, ⋯) and its projects; null = projects with
/// no area.
class _AreaSection extends StatelessWidget {
  const _AreaSection({
    required this.area,
    this.first = false,
    this.last = false,
    this.all = const [],
  });

  final TaskList? area;
  final bool first;
  final bool last;
  final List<TaskList> all;

  Future<void> _move(BuildContext context, int by) async {
    final store = StoreScope.read(context);
    final list = [...all];
    final i = list.indexOf(area!);
    list.insert(i + by, list.removeAt(i));
    for (final (n, l) in list.indexed) {
      if (l.sortOrder != n) await store.updateList(l.copyWith(sortOrder: n));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final store = StoreScope.read(context);
    final a = area!;
    final inside = store.index.childLists(a.id);
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Delete “${a.name}”?'),
        content: Text(
          inside.isEmpty
              ? 'The hobby is empty.'
              : 'Its ${inside.length} project${inside.length == 1 ? '' : 's'} '
                    'stay, under No hobby.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete hobby'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    for (final l in inside) {
      await store.updateList(l.copyWith(parentId: null));
    }
    await store.deleteList(a.id);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final a = area;
    final color = a == null ? scheme.outline : Color(a.color);
    final projects = a == null
        ? [
            for (final l in index.subLists(null))
              if (l.isProject && !l.archived) l,
          ]
        : [
            for (final l in index.childLists(a.id))
              if (!l.archived) l,
          ];
    final folded = store.pref(_foldKey(a)) == '1';
    // Build 261: a hobby with its own page (Gaming, Clay, 3D printing,
    // Plants) shows one hobby card instead of a card per project.
    // Build 263: Vibe Coding (apps linked to GitHub) gets its own card.
    final vibeCard = a != null && isVibeHobby(store, a.id);
    final hobbyCard = vibeCard || (a != null && panelHome(store, a.id) == a.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Build 292: a hobby with its own card has no header row (the
          // card is the header); its options are a long press on the card.
          if (!hobbyCard) ...[
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                // Build 286: the name opens the hobby's page; the arrow
                // right next to it folds the hobby (no side arrow).
                Flexible(
                  child: InkWell(
                    key: ValueKey('hobby-open-${a?.id}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: a == null
                        ? null
                        : () =>
                              Navigator.of(context)
                                  .push(ProjectScreen.route(a.id)),
                    child: Text(
                      titleCase(a?.name ?? 'No hobby'),
                      style: text.titleLarge?.copyWith(
                        fontFamily: 'Manrope',
                        fontWeight: FontWeight.w800,
                        fontSize: (text.titleLarge?.fontSize ?? 22) + 2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (projects.isNotEmpty || hobbyCard)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Material(
                      color: color.withValues(alpha: 0.14),
                      shape: const CircleBorder(),
                      child: InkWell(
                        key: ValueKey('hobby-fold-${a?.id ?? 0}'),
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            store.setPref(_foldKey(a), folded ? '' : '1'),
                        child: Tooltip(
                          message: folded ? 'Show projects' : 'Fold',
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: AnimatedRotation(
                              turns: folded ? -0.25 : 0,
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOutBack,
                              child: Icon(
                                Icons.expand_more_rounded,
                                size: 22,
                                color: color,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: 'New project in ${a?.name ?? 'No hobby'}',
                  onPressed: () => newProject(context, area: a),
                  icon: Icon(Icons.add_rounded, color: color),
                ),
                if (a != null)
                  PopupMenuButton<String>(
                    tooltip: '${a.name} options',
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (v) {
                      switch (v) {
                        case 'edit':
                          showEditList(context, list: a);
                        case 'up':
                          _move(context, -1);
                        case 'down':
                          _move(context, 1);
                        case 'delete':
                          _delete(context);
                        case 'kind-hobby':
                        case 'kind-home':
                        case 'kind-venture':
                          setAreaKind(
                            store,
                            a.id,
                            AreaKind.values.byName(v.substring(5)),
                          );
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Name and color'),
                      ),
                      if (!first)
                        const PopupMenuItem(
                          value: 'up',
                          child: Text('Move up'),
                        ),
                      if (!last)
                        const PopupMenuItem(
                          value: 'down',
                          child: Text('Move down'),
                        ),
                      for (final k in AreaKind.values)
                        if (k != areaKindOf(store, a.id))
                          PopupMenuItem(
                            value: 'kind-${k.name}',
                            child: Text('Move to ${k.label}'),
                          ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (vibeCard)
            _HobbyOptions(
              area: a,
              first: first,
              last: last,
              onMove: (d) => _move(context, d),
              onDelete: () => _delete(context),
              child: VibeTodayCard(
                key: ValueKey('vibe-today-${a.id}'),
                area: a,
              ),
            )
          else if (hobbyCard)
            _HobbyOptions(
              area: a,
              first: first,
              last: last,
              onMove: (d) => _move(context, d),
              onDelete: () => _delete(context),
              child: HobbyTodayCard(
                key: ValueKey('hobby-today-${a.id}'),
                area: a,
                projects: projects.isEmpty
                    ? null
                    : _FoldedProjects(projects: stuckFirst(store, projects)),
              ),
            ),
          if (projects.isNotEmpty && folded && !hobbyCard)
            _FoldedProjects(
              key: ValueKey('hobby-folded-${a?.id ?? 0}'),
              projects: stuckFirst(store, projects),
            ),
          // Stuck projects first (red, then waiting on you), until you put
          // them in your own order with the drag bar.
          if (projects.isNotEmpty && !folded && !hobbyCard)
            Builder(
              builder: (context) {
                final manual = store.pref(_manualKey(a)) == '1';
                final shown = manual ? projects : stuckFirst(store, projects);
                return _ProjectCarousel(
                  key: ValueKey('projects-order-${a?.id ?? 0}'),
                  area: a,
                  projects: shown,
                );
              },
            ),
          if (projects.isEmpty && a != null && !hobbyCard)
            OutlinedButton.icon(
              onPressed: () => newProject(context, area: a),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 52),
                side: BorderSide(color: color.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              icon: Icon(Icons.add_rounded, color: color),
              label: Text('First project in ${a.name}'),
            ),
        ],
      ),
    );
  }
}

/// Build 355: a hobby's projects side by side; swipe for the next one
/// (the next card peeks in). One project stays full width. The last
/// tile, ⇅ Arrange, puts them in your own order.
class _ProjectCarousel extends StatelessWidget {
  const _ProjectCarousel({
    super.key,
    required this.area,
    required this.projects,
  });
  final TaskList? area;
  final List<TaskList> projects;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    if (projects.length == 1) {
      return Padding(
        key: ValueKey('project-row-${projects.first.id}'),
        padding: const EdgeInsets.only(bottom: 10),
        child: _ProjectCard(
          summary: index.summaryOf(projects.first, store.now),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth * 0.84).clamp(220.0, 420.0);
        return SingleChildScrollView(
          key: ValueKey('projects-scroll-${area?.id ?? 0}'),
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          clipBehavior: Clip.none,
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in projects)
                Padding(
                  key: ValueKey('project-row-${l.id}'),
                  padding: const EdgeInsets.only(right: 10),
                  child: SizedBox(
                    width: w,
                    child: _ProjectCard(summary: index.summaryOf(l, store.now)),
                  ),
                ),
              _ArrangeTile(area: area, projects: projects),
            ],
          ),
        );
      },
    );
  }
}

class _ArrangeTile extends StatelessWidget {
  const _ArrangeTile({required this.area, required this.projects});
  final TaskList? area;
  final List<TaskList> projects;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: InkWell(
        key: ValueKey('projects-arrange-${area?.id ?? 0}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => _arrangeProjects(context, area, projects),
        child: Container(
          width: 74,
          height: 84,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.swap_vert_rounded, color: scheme.primary),
              const SizedBox(height: 4),
              Text('Arrange', style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Drag the projects into your own order (kept from then on).
Future<void> _arrangeProjects(
  BuildContext context,
  TaskList? a,
  List<TaskList> start,
) {
  var shown = [...start];
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) {
        final store = StoreScope.of(s);
        final index = store.index;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(s).size.height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Drag to arrange',
                  style: Theme.of(s).textTheme.titleMedium,
                ),
                Flexible(
                  child: ReorderableListView(
                    key: const ValueKey('projects-arrange-list'),
                    shrinkWrap: true,
                    proxyDecorator: liftWhileDragging,
                    onReorderItem: (from, to) async {
                      final moved = [...shown];
                      moved.insert(to, moved.removeAt(from));
                      set(() => shown = moved);
                      HapticFeedback.selectionClick();
                      await store.setPref(_manualKey(a), '1');
                      // Keep the other lists where they were; projects
                      // take their slots in the new order.
                      final siblings = a == null
                          ? index.subLists(null).toList()
                          : index.childLists(a.id).toList();
                      final ids = {for (final l in moved) l.id};
                      final it = moved.iterator;
                      final all = [
                        for (final l in siblings)
                          if (ids.contains(l.id) && it.moveNext())
                            it.current.id
                          else
                            l.id,
                      ];
                      await store.reorderLists(a?.id, all);
                    },
                    children: [
                      for (final l in shown)
                        ListTile(
                          key: ValueKey('arrange-${l.id}'),
                          leading: Icon(Icons.circle, color: Color(l.color)),
                          title: Text(l.name),
                          trailing: const Icon(Icons.drag_handle_rounded),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

String _foldKey(TaskList? area) => 'home.fold.${area?.id ?? 0}';

/// A folded hobby (build 259): its projects as small icon tiles in a
/// row. Tap one to open it; a dot shows one that's stuck or asks you.
class _FoldedProjects extends StatelessWidget {
  const _FoldedProjects({super.key, required this.projects});
  final List<TaskList> projects;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          for (final l in projects)
            Tooltip(
              message: l.name,
              child: InkWell(
                key: ValueKey('folded-project-${l.id}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    Navigator.of(context).push(ProjectScreen.route(l.id)),
                child: SizedBox(
                  width: 62,
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                Color(l.color).withValues(alpha: 0.16),
                                scheme.surfaceContainerLowest,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: ProjectLogo(
                              path: logoPathOf(store, l.id),
                              size: 34,
                              fallback: Icon(
                                projectIconOf(store, l.id) ??
                                    Icons.work_outline_rounded,
                                size: 22,
                                color: Color(l.color),
                              ),
                            ),
                          ),
                          Positioned(
                            right: -5,
                            top: -5,
                            child: ProjectHand(listId: l.id, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A new area: name and color.
/// A new hobby; with [goal], a new Habits goal instead.
Future<void> newArea(
  BuildContext context, {
  bool goal = false,
  AreaKind kind = AreaKind.hobby,
}) async {
  if (goal) {
    await Navigator.of(context).push(GoalEditor.route());
    return;
  }
  final store = StoreScope.read(context);
  final r = await _askNameAndColor(
    context,
    title: switch (kind) {
      AreaKind.hobby => 'New hobby',
      AreaKind.home => 'New Home & Life area',
      AreaKind.venture => 'New venture',
    },
    hint: switch (kind) {
      AreaKind.hobby => 'e.g. Video games',
      AreaKind.home => 'e.g. My room',
      AreaKind.venture => 'e.g. Etsy shop',
    },
    // Build 255: areas of every kind can be any color (the kinds
    // themselves stay green); a different one each time to start.
    color:
        areaPicks[store.index.lists.where((l) => l.isFolder).length %
            areaPicks.length],
    colors: areaPicks,
    custom: true,
    // Build 292: hobbies get their look from their own card.
    showColors: kind != AreaKind.hobby,
  );
  if (r == null) return;
  final l = await store.addList(r.$1, color: r.$2, kind: ListKind.folder);
  await setAreaKind(store, l.id, kind);
}

/// A new project in [area] (its color), then open it.
/// [relatedTo] (a ref like `task:3`) links the new project to it.
Future<void> newProject(
  BuildContext context, {
  TaskList? area,
  String? relatedTo,
}) async {
  final store = StoreScope.read(context);
  final nav = Navigator.of(context);
  final r = await _askNameAndColor(
    context,
    title: area == null ? 'New project' : 'New project in ${area.name}',
    hint: 'e.g. Emulation setup',
    // Build 255: shades of its area's color (light by default).
    color: area == null ? 0xFF5C9468 : shadesOf(area.color)[1],
    colors: area == null ? greenShades : shadesOf(area.color),
  );
  if (r == null) return;
  final p = await store.addList(
    r.$1,
    color: r.$2,
    parentId: area?.id,
    kind: ListKind.project,
  );
  if (relatedTo != null) await store.link(relatedTo, 'list:${p.id}');
  nav.push(ProjectScreen.route(p.id));
}

Future<(String, int)?> _askNameAndColor(
  BuildContext context, {
  required String title,
  required String hint,
  int? color,
  List<int> colors = listColors,
  bool custom = false,
  bool showColors = true,
}) => showDialog<(String, int)>(
  context: context,
  builder: (_) => _NameColorDialog(
    title: title,
    hint: hint,
    color: color ?? colors.first,
    colors: colors,
    showColors: showColors,
    custom: custom,
  ),
);

class _NameColorDialog extends StatefulWidget {
  const _NameColorDialog({
    required this.title,
    required this.hint,
    required this.color,
    this.colors = listColors,
    this.showColors = true,
    this.custom = false,
  });

  final String title;
  final String hint;
  final int color;
  final List<int> colors;

  /// Build 292: off for a new hobby (its own card sets its look).
  final bool showColors;

  /// A color wheel after the swatches: any color at all.
  final bool custom;

  @override
  State<_NameColorDialog> createState() => _NameColorDialogState();
}

class _NameColorDialogState extends State<_NameColorDialog> {
  final _c = TextEditingController();
  late int _picked = widget.color;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _done() {
    if (_c.text.trim().isNotEmpty) {
      Navigator.pop(context, (_c.text.trim(), _picked));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _c,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: widget.hint),
          onSubmitted: (_) => _done(),
        ),
        if (widget.showColors) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final col in [
                ...widget.colors.take(13),
                if (widget.custom && !widget.colors.contains(_picked)) _picked,
              ])
                GestureDetector(
                  onTap: () => setState(() => _picked = col),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(col),
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 3,
                        color: _picked == col
                            ? Theme.of(context).colorScheme.onSurface
                            : Colors.transparent,
                      ),
                    ),
                  ),
                ),
              if (widget.custom)
                GestureDetector(
                  key: const ValueKey('color-wheel'),
                  onTap: () async {
                    final c = await pickCustomColor(context, _picked);
                    if (c != null && mounted) setState(() => _picked = c);
                  },
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SweepGradient(
                        colors: [
                          Colors.red,
                          Colors.yellow,
                          Colors.green,
                          Colors.cyan,
                          Colors.blue,
                          Colors.purple,
                          Colors.red,
                        ],
                      ),
                    ),
                    child: const Icon(Icons.add, size: 18, color: Colors.white),
                  ),
                ),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Create')),
    ],
  );
}

/// One section of a project on Today: icon, name, how many entries.
class _SectionCount extends StatelessWidget {
  const _SectionCount({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = count == 0;
    return Material(
      color: empty ? scheme.surfaceContainer : color.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 6, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: empty ? scheme.onSurfaceVariant : color,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: empty ? scheme.onSurfaceVariant : scheme.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 20),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: empty ? scheme.surfaceContainerHighest : color,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: empty ? scheme.onSurfaceVariant : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
    final isProject = l != null && l.isProject;
    // Projects: what's in each section; plain lists: the next task.
    final sections = isProject ? blocksOf(store, l.id) : const <ProjectBlock>[];
    final next = isProject ? null : summary.next;
    final extras = isProject ? ProjectExtras(store, l.id) : null;
    final summaryText = extras?.summary ?? '';
    final hold = extras?.status;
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
      if (summary.open == 0 && summary.done > 0)
        (Icons.celebration_outlined, 'All done', scheme.primary),
    ];
    final asks = isProject && asksYou(context, l.id);

    final card = Bouncy(
      child: BubbleCard(
        tint: color,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            // Build 259: room for the icon peeking over the top.
            padding: const EdgeInsets.fromLTRB(16, 34, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  l?.name ?? 'Inbox',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (hold != null)
                                // Bigger, with a halo; tap to change it. Blue
                                // with a hand when Claude has a question: tap
                                // goes straight to it, hold to set a status.
                                StatusDot(
                                  key: ValueKey('status-dot-${l!.id}'),
                                  status: hold.status,
                                  question: asks,
                                  onTap: asks
                                      ? () => answerQuestion(context, l.id)
                                      : () => editProjectStatus(context, l.id),
                                  onLongPress: () =>
                                      editProjectStatus(context, l.id),
                                ),
                            ],
                          ),
                          // Build 253: Test Run for this project, by its name.
                          if (l != null &&
                              VibeSync.of(StoreScope.of(context))
                                      .repoOf(l.id) !=
                                  null)
                            CardTestRunChips(listId: l.id, color: color),
                          if (summaryText.isNotEmpty)
                            Text(
                              summaryText,
                              key: ValueKey('today-summary-${l!.id}'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium,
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
                    // + adds anything to it; the arrow opens it.
                    IconButton.filledTonal(
                      key: ValueKey('project-add-${l?.id}'),
                      tooltip: 'Add to ${l?.name ?? 'Inbox'}',
                      style: IconButton.styleFrom(
                        backgroundColor: color.withValues(alpha: 0.18),
                        foregroundColor: color,
                      ),
                      onPressed: () => l != null && l.isProject
                          ? addToProject(context, l)
                          : newTask(context, listId: l?.id, someday: true),
                      icon: const Icon(Icons.add_rounded),
                    ),
                    IconButton(
                      key: ValueKey('project-open-${l?.id}'),
                      tooltip: 'Open ${l?.name ?? 'Inbox'}',
                      onPressed: open,
                      icon: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                // Build 259: a gaming project shows what you're playing.
                if (isProject && showsGamingToday(store, l.id))
                  GamingTodayStrip(listId: l.id),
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
                // Build 357: a Vibe Code app's card shows its build view
                // (no Next build box, no yellow "ready to test" box).
                if (l != null && VibeSync.of(store).repoOf(l.id) != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10, right: 8),
                    child: CardBuildView(listId: l.id),
                  ),
                if (hold != null &&
                    hold.status != ProjectStatus.green &&
                    VibeSync.of(store).repoOf(l!.id) == null) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => editProjectStatus(context, l.id),
                      child: HoldupBanner(listId: l.id, dense: true),
                    ),
                  ),
                ],
                if (isProject)
                  VibePanel(
                    listId: l.id,
                    dense: true,
                    builds: const SizedBox.shrink(),
                  ),
                if (sections.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Wrap(
                      key: ValueKey('project-summary-${l!.id}'),
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in sections)
                          _SectionCount(
                            key: ValueKey('project-sum-${l.id}-${b.key}'),
                            icon: blockIcon(b.kind),
                            label: blockTitle(store, b),
                            count: blockCount(store, l.id, b),
                            color: color,
                            onTap: open,
                          ),
                        // Every test by build: the same list as Test Run.
                        if (isProject &&
                            VibeSync.of(store).repoOf(l.id) != null)
                          _SectionCount(
                            key: ValueKey('project-sum-${l.id}-changes'),
                            icon: Icons.history_rounded,
                            label: 'Changes',
                            count: runFor(store, l.id).toTest.length,
                            color: color,
                            onTap: () {
                              final run = runFor(store, l.id);
                              Navigator.of(context).push(
                                ChangelogScreen.route(
                                  run,
                                  l.name,
                                  readyBuild: readyBuildOf(store, run),
                                ),
                              );
                            },
                          ),
                      ],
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
                // Build 261: the project's shortcuts, at the bottom.
                if (isProject) MiniDock(store: store, listId: l.id),
              ],
            ),
          ),
        ),
      ),
    );
    // Build 259: the icon peeks over the card's top edge like a sticker.
    final icon = Stack(
      clipBehavior: Clip.none,
      children: [
        HoldToRefresh(
          listId: l?.id ?? -1,
          child: _PeekTile(
            color: color,
            progress: summary.progress,
            child: ProjectLogo(
              path: l == null ? null : logoPathOf(StoreScope.of(context), l.id),
              size: 40,
              fallback: Icon(
                (l == null
                        ? null
                        : projectIconOf(StoreScope.of(context), l.id)) ??
                    (l == null
                        ? Icons.inbox_rounded
                        : l.isProject
                        ? Icons.work_outline_rounded
                        : l.isFolder
                        ? Icons.folder_rounded
                        : Icons.checklist_rounded),
                size: 26,
                color: color,
              ),
            ),
          ),
        ),
        if (asks)
          Positioned(
            right: -6,
            top: -6,
            child: GestureDetector(
              key: ValueKey('asks-hand-${l.id}'),
              onTap: () => answerQuestion(context, l.id),
              child: const HandBadge(size: 26),
            ),
          )
        else if (l != null && handColor(context, l.id) != null)
          Positioned(
            right: -6,
            top: -6,
            child: ProjectHand(listId: l.id, size: 26),
          ),
      ],
    );
    Widget peek(Widget body) => Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsets.only(top: 22), child: body),
        Positioned(left: 14, top: 0, child: icon),
      ],
    );
    if (!asks) return peek(card);
    // Claude's waiting on you: a soft blue ring around the card.
    return peek(
      DecoratedBox(
        key: ValueKey('asks-ring-${l.id}'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: askColor, width: 2),
          boxShadow: [
            BoxShadow(color: askColor.withValues(alpha: 0.2), blurRadius: 14),
          ],
        ),
        child: card,
      ),
    );
  }
}

/// The project's icon on its own tile (build 259): tinted with its color,
/// a ring of the page's background around it, and a thin progress arc.
class _PeekTile extends StatelessWidget {
  const _PeekTile({
    required this.color,
    required this.progress,
    required this.child,
  });
  final Color color;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: 0.16),
          scheme.surfaceContainerLowest,
        ),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: scheme.surface, width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          child,
          if (progress > 0)
            Positioned(
              left: 8,
              right: 8,
              bottom: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress.clamp(0, 1),
                  minHeight: 3,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A deeper shade of [base]: richer primary, surfaces tinted with it.
ThemeData projectShade(ThemeData base) =>
    modeShade(base, todayModeColor('projects'));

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
    final today = bucket == Bucket.today;
    if (bucket == Bucket.overdue && count > 0) return _overdue(context);
    if (today) return _today(context);
    return InkWell(
      key: ValueKey('section-${bucket.name}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 20, 10),
        child: Row(
          children: [
            if (today) ...[
              Icon(Icons.wb_sunny_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
            ],
            Text(
              bucket.label.toUpperCase(),
              style: today
                  ? text.titleSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    )
                  : text.titleSmall,
            ),
            const SizedBox(width: 8),
            if (count > 0 && today)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: text.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
            else if (count > 0)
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

extension on _SectionHeader {
  /// Build 243: a soft red row with a big red dot, like a project's
  /// status: something overdue is holding you up.
  Widget _overdue(BuildContext context) {
    const red = Color(0xFFE0453A);
    const ink = Color(0xFFB23A2E);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Material(
        color: const Color(0xFFFBE9E7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFF2C1BA), width: 1.5),
        ),
        child: InkWell(
          key: ValueKey('section-${bucket.name}'),
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              children: [
                Text(
                  'OVERDUE',
                  style: text.titleSmall?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: text.titleSmall?.copyWith(
                    color: ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  key: const ValueKey('overdue-dot'),
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: red,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x44E0453A), spreadRadius: 4),
                    ],
                  ),
                ),
                if (collapsed) ...[
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'Holding you up',
                      overflow: TextOverflow.ellipsis,
                      style: text.labelMedium?.copyWith(
                        color: ink.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                AnimatedRotation(
                  turns: collapsed ? -0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    color: ink,
                    semanticLabel: collapsed ? 'Expand' : 'Collapse',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Build 243: a big, bold "Today" with the date and what's left.
  Widget _today(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final now = StoreScope.read(context).now;
    final ink = Color.lerp(scheme.primary, scheme.onSurface, 0.45)!;
    return InkWell(
      key: ValueKey('section-${bucket.name}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 20, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Today',
              style: text.headlineMedium?.copyWith(
                fontWeight: FontWeight.w900,
                color: ink,
                height: 1,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '${weekdayShort(now)}, ${monthShort(now)} ${now.day}'
                  '${count > 0 ? ' · $count task${count == 1 ? '' : 's'}' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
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

/// Red projects first, then yellow, then green, keeping your order.
/// "2 projects need your answer": shown when more than one is waiting on
/// you; Go opens the first question.
class _QuestionsStrip extends StatelessWidget {
  const _QuestionsStrip();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final waiting = [
      for (final id in sync.links.values)
        if (store.index.list(id) case final l? when !l.archived)
          if (sync.stateOf(id)?.kind == VibeKind.question) l,
    ];
    if (waiting.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        key: const ValueKey('questions-strip'),
        color: askColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => answerQuestion(context, waiting.first.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                const WavingHand(size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${waiting.length} projects need your answer',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        waiting.map((l) => l.name).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'Go ›',
                  style: TextStyle(
                    color: Color(0xFFB25E00),
                    fontWeight: FontWeight.w700,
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

/// Set once you've dragged projects into your own order in an area.
String _manualKey(TaskList? area) => 'projects.manual.${area?.id ?? 0}';

List<TaskList> stuckFirst(TaskStore store, List<TaskList> projects) {
  // Claude waiting on an answer comes first of all.
  int rank(TaskList l) =>
      VibeSync.of(store).stateOf(l.id)?.kind == VibeKind.question
      ? -1
      : switch (ProjectExtras(store, l.id).status.status) {
          ProjectStatus.red => 0,
          ProjectStatus.yellow => 1,
          ProjectStatus.green => 2,
        };
  final ranks = {for (final l in projects) l.id: rank(l)};
  final order = {for (final (i, l) in projects.indexed) l.id: i};
  return [...projects]..sort((a, b) {
    final r = ranks[a.id]!.compareTo(ranks[b.id]!);
    return r != 0 ? r : order[a.id]!.compareTo(order[b.id]!);
  });
}

/// "Vibe code" → "Vibe Code" (build 286, hobby headers only; the saved
/// name is unchanged).
String titleCase(String s) => s
    .split(' ')
    .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

/// Build 292: a hobby card's options (no header row any more): long
/// press the card.
class _HobbyOptions extends StatelessWidget {
  const _HobbyOptions({
    required this.area,
    required this.first,
    required this.last,
    required this.onMove,
    required this.onDelete,
    required this.child,
  });
  final TaskList area;
  final bool first;
  final bool last;
  final void Function(int) onMove;
  final VoidCallback onDelete;
  final Widget child;

  Future<void> _sheet(BuildContext context) async {
    final store = StoreScope.of(context);
    final a = area;
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(a.name, style: Theme.of(s).textTheme.titleMedium),
            ListTile(
              key: const ValueKey('hobby-opt-new'),
              leading: const Icon(Icons.add_rounded),
              title: const Text('New project'),
              onTap: () => Navigator.pop(s, 'new'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Rename'),
              onTap: () => Navigator.pop(s, 'edit'),
            ),
            if (!first)
              ListTile(
                leading: const Icon(Icons.arrow_upward_rounded),
                title: const Text('Move up'),
                onTap: () => Navigator.pop(s, 'up'),
              ),
            if (!last)
              ListTile(
                leading: const Icon(Icons.arrow_downward_rounded),
                title: const Text('Move down'),
                onTap: () => Navigator.pop(s, 'down'),
              ),
            for (final k in AreaKind.values)
              if (k != areaKindOf(store, a.id))
                ListTile(
                  leading: const Icon(Icons.drive_file_move_rounded),
                  title: Text('Move to ${k.label}'),
                  onTap: () => Navigator.pop(s, 'kind-${k.name}'),
                ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(s, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (pick == null || !context.mounted) return;
    switch (pick) {
      case 'new':
        await newProject(context, area: a);
      case 'edit':
        await showEditList(context, list: a);
      case 'up':
        onMove(-1);
      case 'down':
        onMove(1);
      case 'delete':
        onDelete();
      default:
        if (pick.startsWith('kind-')) {
          await setAreaKind(
            store,
            a.id,
            AreaKind.values.byName(pick.substring(5)),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    key: ValueKey('hobby-options-${area.id}'),
    onLongPress: () => _sheet(context),
    child: child,
  );
}
