import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/task_tile.dart' show swipeThreshold;
import 'add_food_screen.dart';
import 'food_style.dart';
import 'goals_screen.dart';
import 'recipes_screen.dart';
import '../settings/test_run_link.dart';

/// The food journal: one day's meals, calories and every nutrient
/// against its goal.
class FoodJournalScreen extends StatefulWidget {
  const FoodJournalScreen({super.key, this.day});

  /// The day to open on; null = today.
  final DateTime? day;

  static Route<void> route({DateTime? day}) =>
      MaterialPageRoute(builder: (_) => FoodJournalScreen(day: day));

  @override
  State<FoodJournalScreen> createState() => _FoodJournalScreenState();
}

class _FoodJournalScreenState extends State<FoodJournalScreen> {
  late DateTime _day = dayOf(widget.day ?? StoreScope.read(context).now);
  bool _all = false;

  void _move(int days) =>
      setState(() => _day = dayOf(_day.add(Duration(days: days, hours: 2))));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final n = NutritionStore.of(store);
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final today = dayOf(store.now);
        final entries = n.entriesOn(_day);
        final totals = n.totalsOn(_day);
        final goals = n.goals;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Food journal'),
            actions: [
              IconButton(
                tooltip: 'Recipes',
                onPressed: () =>
                    Navigator.of(context).push(RecipesScreen.route()),
                icon: const Icon(Icons.menu_book_rounded),
              ),
              IconButton(
                tooltip: 'Goals',
                onPressed: () =>
                    Navigator.of(context).push(GoalsScreen.route()),
                icon: const Icon(Icons.flag_outlined),
              ),
            ],
          ),
          body: !n.loaded
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Day before',
                          onPressed: () => _move(-1),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Expanded(
                          child: Text(
                            _day == today
                                ? 'Today'
                                : relativeDay(_day, store.now),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next day',
                          onPressed: _day == today ? null : () => _move(1),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                    BubbleCard(
                      tint: foodColor,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            CalorieRing(
                              eaten: totals['kcal'] ?? 0,
                              goal: goals['kcal']!,
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${formatNutrient(totals['kcal'] ?? 0)} of '
                                    '${formatNutrient(goals['kcal']!)} kcal',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  for (final k in n.cardKeys)
                                    NutrientBar(
                                      nutrient: nutrientByKey[k]!,
                                      value: totals[k] ?? 0,
                                      goal: goals[k]!,
                                      dense: true,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final m in Meal.values)
                      _MealCard(
                        meal: m,
                        day: _day,
                        entries: [
                          for (final e in entries)
                            if (e.meal == m) e,
                        ],
                      ),
                    const SizedBox(height: 4),
                    BubbleCard(
                      tint: foodColor,
                      strength: 0.6,
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text('All nutrients'),
                            subtitle: const Text(
                              'Vitamins, minerals and the rest',
                            ),
                            trailing: AnimatedRotation(
                              turns: _all ? 0.5 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: const Icon(Icons.expand_more_rounded),
                            ),
                            onTap: () => setState(() => _all = !_all),
                          ),
                          if (_all)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final nu in nutrients)
                                    NutrientBar(
                                      nutrient: nu,
                                      value: totals[nu.key] ?? 0,
                                      goal: goals[nu.key]!,
                                      dense: true,
                                    ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Totals count only what the foods list. '
                                    'Many labels skip vitamins.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    TestRunLink(page: 'Food'),
                  ],
                ),
        );
      },
    );
  }
}

class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.meal,
    required this.day,
    required this.entries,
  });

  final Meal meal;
  final DateTime day;
  final List<FoodEntry> entries;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = NutritionStore.of(StoreScope.of(context));
    final kcal = entries.fold(0.0, (t, e) => t + e.kcal);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BubbleCard(
        tint: foodColor,
        strength: 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 0),
              child: Row(
                children: [
                  Text(
                    mealLabel(meal),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(width: 8),
                  if (entries.isNotEmpty)
                    Text(
                      '${formatNutrient(kcal)} kcal',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  const Spacer(),
                  if (entries.isEmpty)
                    IconButton(
                      tooltip: 'Same as the day before',
                      icon: const Icon(Icons.history_rounded, size: 20),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final c = await n.copyMeal(
                          meal,
                          day.subtract(const Duration(hours: 22)),
                          day,
                        );
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              c == 0
                                  ? 'Nothing logged for ${mealLabel(meal).toLowerCase()} the day before'
                                  : 'Copied $c from the day before',
                            ),
                          ),
                        );
                      },
                    ),
                  IconButton(
                    tooltip: 'Add to ${mealLabel(meal)}',
                    icon: const Icon(
                      Icons.add_circle_rounded,
                      color: foodColor,
                    ),
                    onPressed: () =>
                        Navigator.of(context)
                            .push(AddFoodScreen.route(meal: meal, day: day)),
                  ),
                ],
              ),
            ),
            for (final e in entries) _EntryRow(entry: e),
            if (entries.isNotEmpty) const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});
  final FoodEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = NutritionStore.of(StoreScope.of(context));
    final e = entry;
    return Dismissible(
      key: ValueKey('fe${e.id}'),
      direction: DismissDirection.endToStart,
      dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: scheme.errorContainer,
        child: Icon(Icons.delete_outline_rounded, color: scheme.error),
      ),
      onDismissed: (_) {
        n.deleteEntry(e.id);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            persist: false,
            duration: const Duration(seconds: 10),
            content: Text('Removed ${e.name}'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => n.restoreEntry(e),
            ),
          ),
        );
      },
      child: ListTile(
        dense: true,
        title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: e.servingLabel.isEmpty
            ? null
            : Text(servingsText(e.servings, e.servingLabel)),
        trailing: Text(
          formatNutrient(e.kcal),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        onTap: () => showEntrySheet(context, e),
      ),
    );
  }
}

/// Change how much was eaten, move it to another meal, or remove it.
Future<void> showEntrySheet(BuildContext context, FoodEntry e) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _EntrySheet(entry: e),
    );

class _EntrySheet extends StatefulWidget {
  const _EntrySheet({required this.entry});
  final FoodEntry entry;

  @override
  State<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<_EntrySheet> {
  late double _servings = widget.entry.servings;
  late Meal _meal = widget.entry.meal;

  @override
  Widget build(BuildContext context) {
    final n = NutritionStore.of(StoreScope.read(context));
    final e = widget.entry;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(e.name, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            '${formatNutrient((e.perServing['kcal'] ?? 0) * _servings)} kcal',
          ),
          const SizedBox(height: 12),
          if (e.servingLabel.isNotEmpty)
            ServingsPicker(
              servings: _servings,
              label: e.servingLabel,
              onChanged: (v) => setState(() => _servings = v),
            ),
          const SizedBox(height: 12),
          SegmentedButton<Meal>(
            showSelectedIcon: false,
            segments: [
              for (final m in Meal.values)
                ButtonSegment(value: m, label: Text(mealLabel(m))),
            ],
            selected: {_meal},
            onSelectionChanged: (s) => setState(() => _meal = s.first),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton.icon(
                onPressed: () {
                  n.deleteEntry(e.id);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  n.updateEntry(e.copyWith(servings: _servings, meal: _meal));
                  Navigator.pop(context);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// − 1½ × 1 cup + with quick choices.
class ServingsPicker extends StatelessWidget {
  const ServingsPicker({
    super.key,
    required this.servings,
    required this.label,
    required this.onChanged,
  });

  final double servings;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String n(double v) => v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v == 0.5
        ? '½'
        : v == 0.25
        ? '¼'
        : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Less',
              onPressed: servings > 0.25
                  ? () => onChanged(
                      servings <= 1 ? servings - 0.25 : servings - 0.5,
                    )
                  : null,
              icon: const Icon(Icons.remove_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    n(servings),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    '× $label',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'More',
              onPressed: () =>
                  onChanged(servings < 1 ? servings + 0.25 : servings + 0.5),
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          children: [
            for (final v in const [0.5, 1.0, 1.5, 2.0, 3.0])
              ChoiceChip(
                label: Text(n(v)),
                selected: servings == v,
                onSelected: (_) => onChanged(v),
              ),
          ],
        ),
      ],
    );
  }
}
