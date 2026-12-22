import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/task_logic.dart';
import '../habits/habit_widgets.dart';
import '../settings/settings_screen.dart';
import '../store_scope.dart';
import '../widgets/check_circle.dart';
import '../widgets/search_button.dart';
import '../widgets/task_tile.dart';
import '../widgets/update_card.dart';
import '../lists/lists_screen.dart';

/// "Today": greeting, list filter chips, and tasks grouped into
/// Overdue / Today / Tomorrow / Upcoming / Someday.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onHabits});

  /// Opens the Habits tab.
  final VoidCallback? onHabits;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int? _filter;
  final _collapsed = <Bucket>{};

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final now = store.now;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (_filter != null && index.list(_filter) == null) _filter = null;
    final groups = index.home(now, listId: _filter);
    final left = index.leftToday(now);
    final topLists = index.subLists(null);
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

    return CustomScrollView(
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
                        icon: const Icon(Icons.format_list_bulleted_rounded),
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
                            Navigator.of(context).push(SettingsScreen.route()),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(greeting(now), style: text.displaySmall),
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
        SliverToBoxAdapter(
          child: HabitStrip(
            day: today,
            onSeeAll: widget.onHabits,
            waterCards: true,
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
          const SliverFillRemaining(hasScrollBody: false, child: _Empty())
        else
          for (final MapEntry(key: bucket, value: tasks) in groups.entries) ...[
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
            if (!_collapsed.contains(bucket))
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
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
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
    return AnimatedContainer(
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
