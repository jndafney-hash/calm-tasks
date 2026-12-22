import 'package:material_ui/material_ui.dart';

import '../../core/focus.dart';
import '../../core/parcels.dart';
import '../../data/shopping_list.dart';
import '../../platform/parcel_tracker.dart';
import '../focus/focus_bar.dart';
import '../focus/focus_screen.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import 'packages_screen.dart';
import '../../data/plants.dart';
import '../plants/plants_screen.dart';
import 'shopping_screen.dart';
import '../../core/nutrition.dart';
import '../../data/nutrition_store.dart';
import '../food/food_journal_screen.dart';
import '../food/food_style.dart';

/// One productivity tool on the Today bar.
class ToolPill {
  const ToolPill(this.icon, this.label, this.color, this.open);
  final IconData icon;
  final String label;
  final Color color;
  final void Function(BuildContext) open;
}

/// On Today: the running focus timer (when it runs) and a sideways row
/// of tool pills: Focus timer, Shopping, Packages, Food journal.
class ToolsBar extends StatelessWidget {
  const ToolsBar({super.key, this.extra = const []});

  /// Pills added by other features (the food journal).
  final List<ToolPill Function(BuildContext)> extra;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final shop = ShoppingList.of(store);
    final parcels = ParcelTracker.of(store);
    final focus = focusTimer;
    final food = NutritionStore.of(store);
    final plants = PlantStore.of(store);
    return ListenableBuilder(
      listenable: Listenable.merge([shop, parcels, food, plants, ?focus]),
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final active = parcels.active;
        final soon = active
            .where(
              (p) =>
                  p.stage == ParcelStage.outForDelivery ||
                  p.stage == ParcelStage.pickup,
            )
            .length;
        final minutes = store.focusOnDay(store.now);
        final pills = <ToolPill>[
          if (focus != null && focus.run == null)
            ToolPill(
              Icons.timer_outlined,
              minutes == 0
                  ? 'Focus timer'
                  : 'Focus · ${formatFocusMinutes(minutes)}',
              scheme.primary,
              (c) => Navigator.of(c).push(FocusScreen.route()),
            ),
          ToolPill(
            Icons.shopping_basket_outlined,
            shop.left == 0 ? 'Shopping' : 'Shopping · ${shop.left}',
            walmartBlue,
            (c) => Navigator.of(c).push(ShoppingScreen.route()),
          ),
          ToolPill(
            Icons.local_shipping_outlined,
            soon > 0
                ? '$soon out for delivery'
                : active.isEmpty
                ? 'Packages'
                : 'Packages · ${active.length}',
            soon > 0 ? const Color(0xFFE08A1E) : const Color(0xFF8A6BBE),
            (c) => Navigator.of(c).push(PackagesScreen.route()),
          ),
          ToolPill(
            Icons.restaurant_rounded,
            () {
              final k = food.loaded
                  ? food.totalsOn(store.now)['kcal'] ?? 0
                  : 0.0;
              return k == 0
                  ? 'Food journal'
                  : 'Food · ${formatNutrient(k)} kcal';
            }(),
            foodColor,
            (c) => Navigator.of(c).push(FoodJournalScreen.route()),
          ),
          ToolPill(
            Icons.local_florist_outlined,
            plants.plants.isEmpty
                ? 'Plants'
                : plants.thirsty == 0
                ? 'Plants · ${plants.plants.length}'
                : '${plants.thirsty} thirsty',
            plants.thirsty > 0 ? waterBlue : plantGreen,
            (c) => Navigator.of(c).push(PlantsScreen.route()),
          ),
          for (final e in extra) e(context),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FocusBar(chip: false),
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                itemCount: pills.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final p = pills[i];
                  return Bouncy(
                    child: ActionChip(
                      avatar: Icon(p.icon, size: 18, color: p.color),
                      label: Text(p.label),
                      side: BorderSide(color: p.color.withValues(alpha: 0.3)),
                      backgroundColor: Color.alphaBlend(
                        p.color.withValues(alpha: 0.07),
                        scheme.surface,
                      ),
                      onPressed: () => p.open(context),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
