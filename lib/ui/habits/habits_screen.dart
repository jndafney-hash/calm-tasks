import 'package:material_ui/material_ui.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import '../widgets/search_button.dart';
import 'categories_screen.dart';
import 'edit_habit_screen.dart';
import 'goals_ui.dart';
import '../../data/goals.dart';
import 'habit_detail_screen.dart';
import 'habit_style.dart';
import 'habit_pickers.dart';
import 'habit_widgets.dart';
import '../tags/tag_text.dart';
import '../widgets/bubble_card.dart';
import '../settings/test_run_link.dart';

/// The Habits tab: today's progress, then a card per habit with its last
/// seven days. Tap a day to tick it; tap the card for its page.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final today = dayOf(store.now);
    final fw = firstWeekdayOf(context);
    final habits = store.habits.active;
    final goalsTab = store.pref('habits.tab') == 'goals';
    final (done, due) = store.habits.dayProgress(today, firstWeekday: fw);
    final days = [
      for (var i = 6; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i),
    ];

    return CustomScrollView(
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Habits', style: text.displaySmall),
                        if (due > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            done == due
                                ? 'All $due done today · lovely'
                                : '$done of $due done today',
                            style: text.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (due > 0)
                    ProgressRing(
                      value: done / due,
                      color: scheme.secondary,
                      size: 48,
                      stroke: 5,
                      child: Text(
                        '${(done * 100 / due).round()}%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const SearchButton(),
                  const SizedBox(width: 8),
                  const TrashButton(section: TrashSection.habits, tonal: true),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (_) =>
                        Navigator.of(context).push(CategoriesScreen.route()),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'categories',
                        child: Text('Categories'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        // Habits | Goals: goals get their own tab, so habits are right
        // there without scrolling past them.
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          sliver: SliverToBoxAdapter(
            child: _TabSwitch(
              goals: goalsTab,
              dueGoals: GoalStore.of(store).checkInsDue(today).length,
              onChanged: (v) => store.setPref('habits.tab', v ? 'goals' : ''),
            ),
          ),
        ),
        if (goalsTab) ...[
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            sliver: SliverToBoxAdapter(child: GoalsSection()),
          ),
          TestRunLink.sliver('Habits · Goals'),
          const SliverToBoxAdapter(child: SizedBox(height: 72)),
        ] else ...[
          if (habits.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 14, 16, 4),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Icon(
                      Icons.repeat_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'HABITS',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (habits.isEmpty)
            const SliverFillRemaining(hasScrollBody: false, child: _Empty())
          else ...[
            for (final (cat, group) in _groups(store.categories, habits))
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverList.list(
                  children: [
                    _GroupHeader(category: cat, count: group.length),
                    for (final h in group) ...[
                      _HabitCard(habit: h, days: days, today: today),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
          ],
          TestRunLink.sliver('Habits'),
          const SliverToBoxAdapter(child: SizedBox(height: 72)),
        ],
      ],
    );
  }
}

class _TabSwitch extends StatelessWidget {
  const _TabSwitch({
    required this.goals,
    required this.dueGoals,
    required this.onChanged,
  });
  final bool goals;
  final int dueGoals;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SegmentedButton<bool>(
      key: const ValueKey('habits-tab'),
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: goals
            ? goalGreen.withValues(alpha: 0.25)
            : scheme.secondaryContainer,
      ),
      segments: [
        const ButtonSegment(
          value: false,
          icon: Icon(Icons.repeat_rounded),
          label: Text('Habits', key: ValueKey('tab-habits')),
        ),
        ButtonSegment(
          value: true,
          icon: const Icon(Icons.flag_rounded),
          label: Text(
            dueGoals > 0 ? 'Goals · $dueGoals due' : 'Goals',
            key: const ValueKey('tab-goals'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      selected: {goals},
      onSelectionChanged: (v) => onChanged(v.first),
    );
  }
}

/// Habits by category (in category order), then those with none.
List<(HabitCategory?, List<Habit>)> _groups(
  List<HabitCategory> cats,
  List<Habit> habits,
) {
  final ids = cats.map((c) => c.id).toSet();
  return [
    for (final c in cats)
      if (habits.any((h) => h.categoryId == c.id))
        (c, habits.where((h) => h.categoryId == c.id).toList()),
    if (habits.any((h) => !ids.contains(h.categoryId)))
      (null, habits.where((h) => !ids.contains(h.categoryId)).toList()),
  ];
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.category, required this.count});

  final HabitCategory? category;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = category;
    final color = c == null ? scheme.outline : Color(c.color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 0, 6),
      child: Row(
        children: [
          if (c == null)
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            )
          else
            // Tap the category's icon to change its icon and color here.
            InkWell(
              key: ValueKey('cat-style-${c.id}'),
              customBorder: const CircleBorder(),
              onTap: () => showStyleSheet(
                context,
                title: c.name,
                icon: c.icon,
                color: c.color,
                onChanged: (i, col) =>
                    StoreScope.read(context)
                        .updateCategory(c.copyWith(icon: i, color: col)),
              ),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  habitIcons[c.icon.clamp(0, habitIcons.length - 1)],
                  size: 16,
                  color: color,
                ),
              ),
            ),
          const SizedBox(width: 10),
          Text(
            (c?.name ?? 'Other').toUpperCase(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Text('$count', style: TextStyle(fontSize: 13, color: scheme.outline)),
          const Spacer(),
          IconButton(
            tooltip: c == null ? 'New habit' : 'New ${c.name} habit',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.add_rounded, color: color),
            onPressed: () =>
                Navigator.of(context)
                    .push(EditHabitScreen.route(categoryId: c?.id)),
          ),
        ],
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.habit,
    required this.days,
    required this.today,
  });

  final Habit habit;
  final List<DateTime> days;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = Color(habit.color);
    final fw = firstWeekdayOf(context);
    final streak = store.habits.streak(habit, today, firstWeekday: fw);
    final value = store.habits.valueOn(habit.id, today);
    final last = habit.hasMeasures ? store.entriesFor(habit.id) : const [];

    return BubbleCard(
      tint: color,
      child: InkWell(
        onTap: () =>
            Navigator.of(context).push(HabitDetailScreen.route(habit.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Column(
            children: [
              Row(
                children: [
                  // Tap the icon to restyle the habit right here.
                  InkWell(
                    key: ValueKey('habit-style-${habit.id}'),
                    customBorder: const CircleBorder(),
                    onTap: () => showStyleSheet(
                      context,
                      title: habit.name,
                      icon: habit.icon,
                      color: habit.color,
                      onChanged: (i, c) =>
                          StoreScope.read(context)
                              .updateHabit(habit.copyWith(icon: i, color: c)),
                    ),
                    child: BubbleIcon(
                      icon: habitIcon(habit),
                      color: color,
                      size: 42,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TagText(
                          habit.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (habit.isAmount)
                              '${formatAmount(value)}/${formatAmount(habit.goal)} ${habit.unit}'
                                  .trim()
                            else if (last.isNotEmpty &&
                                entrySummary(habit, last.first).isNotEmpty)
                              'Last: ${entrySummary(habit, last.first)}'
                            else
                              repeatLabel(habit),
                            if (streak > 0)
                              '$streak-${store.habits.streakUnit(habit)} streak',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: streak > 0 ? color : scheme.onSurfaceVariant,
                            fontWeight: streak > 0 ? FontWeight.w600 : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final d in days)
                    Expanded(
                      child: _DayDot(
                        habit: habit,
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
    );
  }
}

/// One of the seven days on a card. Faint when the habit wasn't due.
class _DayDot extends StatelessWidget {
  const _DayDot({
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
    final due = store.habits.dueOn(habit, day, firstWeekday: firstWeekday);
    final partial = habit.isAmount && value > 0 && !done;
    final before = daysBetween(habit.createdAt, day) < 0;

    final isToday = daysBetween(day, today) == 0;
    return Column(
      children: [
        Text(
          isToday ? 'Today' : weekdayShort(day).substring(0, 2),
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
            color: isToday ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 36,
          child: Center(
            child: GestureDetector(
              onTap: before ? null : () => habitTap(context, habit, day),
              onLongPress: before
                  ? null
                  : () => habitLongPress(context, habit, day),
              child: Semantics(
                button: true,
                label:
                    '${habit.name}, ${weekdayName(day)}, ${done ? 'done' : 'not done'}',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done
                        ? color
                        : partial
                        ? color.withValues(alpha: 0.35)
                        : Colors.transparent,
                    border: done
                        ? null
                        : Border.all(
                            width: 2,
                            color: before
                                ? Colors.transparent
                                : due
                                ? color.withValues(alpha: 0.55)
                                : scheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: Colors.white,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ],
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
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 140),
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
            child: Icon(Icons.eco_outlined, size: 44, color: scheme.primary),
          ),
          const SizedBox(height: 20),
          Text('Small things, every day', style: text.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Start with one. Tap + or pick an idea.',
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final idea in habitIdeas)
                ActionChip(
                  avatar: Icon(
                    habitIcons[idea.icon],
                    size: 18,
                    color: Color(idea.color),
                  ),
                  label: Text(idea.name),
                  onPressed: () =>
                      Navigator.of(context)
                          .push(EditHabitScreen.route(idea: idea)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
