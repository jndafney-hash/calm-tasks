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
import '../../data/test_run.dart';
import '../settings/test_run_screen.dart';
import '../../core/money.dart';
import '../../data/money_store.dart';
import '../money/money_screen.dart';
import '../hub/home_tools.dart';
import '../hub/tools_hub.dart';

/// The pills this row always had (their own live labels).
const _classic = {
  'focus',
  'shopping',
  'money',
  'packages',
  'food',
  'plants',
  'testrun',
};

/// One productivity tool on the Today bar.
class ToolPill {
  const ToolPill(this.icon, this.label, this.color, this.open, {this.id = ''});

  /// Stable name for the saved order (pref `tools_order`).
  final String id;
  final IconData icon;
  final String label;
  final Color color;
  final void Function(BuildContext) open;
}

/// On Today: the running focus timer (when it runs) and a sideways row
/// of tool pills: Focus timer, Shopping, Packages, Food journal, Plants,
/// Test Run. Long-press a pill and drag to reorder (pref `tools_order`).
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
    final run = TestRun.of(store);
    final money = MoneyStore.of(store);
    return ListenableBuilder(
      listenable: Listenable.merge([
        shop,
        parcels,
        food,
        plants,
        run,
        money,
        ?focus,
      ]),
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
        final pills =
            <ToolPill>[
              if (focus != null && focus.run == null)
                ToolPill(
                  Icons.timer_outlined,
                  minutes == 0
                      ? 'Focus timer'
                      : 'Focus · ${formatFocusMinutes(minutes)}',
                  scheme.primary,
                  (c) => Navigator.of(c).push(FocusScreen.route()),
                  id: 'focus',
                ),
              ToolPill(
                Icons.shopping_basket_outlined,
                shop.left == 0 ? 'Shopping' : 'Shopping · ${shop.left}',
                walmartBlue,
                (c) => Navigator.of(c).push(ShoppingScreen.route()),
                id: 'shopping',
              ),
              ToolPill(
                Icons.account_balance_wallet_outlined,
                () {
                  if (money.locked) return 'Money';
                  final n = store.now;
                  final s = monthSums(money.ledger, n.year, n.month);
                  return s.spent == 0
                      ? 'Money'
                      : 'Money · ${cash(s.spent)} spent';
                }(),
                moneyGreen,
                MoneyScreen.open,
                id: 'money',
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
                id: 'packages',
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
                id: 'food',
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
                id: 'plants',
              ),
              ToolPill(
                Icons.fact_check_outlined,
                // Ideas waiting to send · cases waiting to be tested.
                'Test Run · ${run.unsent} idea${run.unsent == 1 ? '' : 's'} · '
                '${run.toTest.length} to test',
                const Color(0xFFCC8A2E),
                (c) => Navigator.of(c).push(TestRunScreen.route()),
                id: 'testrun',
              ),
              for (final e in extra) e(context),
              // Tools that weren't pills before: on the row if you chose Pill.
              for (final t in allTools)
                if (!_classic.contains(t.id) &&
                    homeShowOf(store, t.id) == HomeShow.pill)
                  ToolPill(
                    t.icon,
                    [t.label, ?toolBadge(store, t.id)].join(' · '),
                    t.color,
                    t.open,
                    id: t.id,
                  ),
            ]..removeWhere(
              (p) =>
                  _classic.contains(p.id) &&
                  homeShowOf(store, p.id) != HomeShow.pill,
            );
        // Your order first (long-press and drag), new pills at the end.
        final order = (store.pref('tools_order') ?? '')
            .split(',')
            .where((x) => x.isNotEmpty)
            .toList();
        int rank(ToolPill p) {
          final i = order.indexOf(p.id);
          return i < 0 ? order.length + pills.indexOf(p) : i;
        }

        final sorted = [...pills]..sort((a, b) => rank(a).compareTo(rank(b)));
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const FocusBar(chip: false),
            SizedBox(
              height: 52,
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
                itemCount: sorted.length,
                proxyDecorator: (child, i, anim) => AnimatedBuilder(
                  animation: anim,
                  builder: (context, child) => Transform.scale(
                    scale: 1 + 0.08 * Curves.easeOut.transform(anim.value),
                    child: Material(color: Colors.transparent, child: child),
                  ),
                  child: child,
                ),
                onReorderItem: (from, to) {
                  final l = [...sorted];
                  l.insert(to, l.removeAt(from));
                  store.setPref('tools_order', l.map((p) => p.id).join(','));
                },
                itemBuilder: (context, i) {
                  final p = sorted[i];
                  return ReorderableDelayedDragStartListener(
                    key: ValueKey('tool-${p.id.isEmpty ? p.label : p.id}'),
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Bouncy(
                        child: ActionChip(
                          avatar: Icon(p.icon, size: 18, color: p.color),
                          label: Text(p.label),
                          side: BorderSide(
                            color: p.color.withValues(alpha: 0.3),
                          ),
                          backgroundColor: Color.alphaBlend(
                            p.color.withValues(alpha: 0.07),
                            scheme.surface,
                          ),
                          onPressed: () => p.open(context),
                        ),
                      ),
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
