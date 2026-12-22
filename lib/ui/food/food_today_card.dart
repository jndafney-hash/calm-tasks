import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/bouncy.dart';
import 'add_food_screen.dart';
import 'food_journal_screen.dart';
import 'food_style.dart';

/// On Today (once the journal is used): calories left and the pinned
/// nutrients. Tap opens the journal, + adds to the current meal.
class FoodTodayCard extends StatelessWidget {
  const FoodTodayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final n = NutritionStore.of(store);
    return ListenableBuilder(
      listenable: n,
      builder: (context, _) {
        if (!n.loaded || !n.onToday) return const SizedBox.shrink();
        final day = dayOf(store.now);
        final totals = n.totalsOn(day);
        final goals = n.goals;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Bouncy(
            child: BubbleCard(
              tint: foodColor,
              child: InkWell(
                onTap: () =>
                    Navigator.of(context).push(FoodJournalScreen.route()),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                  child: Row(
                    children: [
                      CalorieRing(
                        eaten: totals['kcal'] ?? 0,
                        goal: goals['kcal']!,
                        size: 78,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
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
                      IconButton(
                        tooltip: 'Add food',
                        onPressed: () => Navigator.of(context).push(
                          AddFoodScreen.route(
                            meal: mealAt(store.now),
                            day: day,
                          ),
                        ),
                        icon: const Icon(
                          Icons.add_circle_rounded,
                          color: foodColor,
                          size: 30,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
