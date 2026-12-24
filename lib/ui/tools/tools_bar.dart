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
  const ToolPill(
    this.icon,
    this.label,
    this.color,
    this.open, {
    this.id = '',
    this.status,
  });

  /// The small line under the name (build 243): "4 items", "Ready"…
  final String? status;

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
                  'Focus timer',
                  scheme.primary,
                  (c) => Navigator.of(c).push(FocusScreen.route()),
                  id: 'focus',
                  status: minutes == 0
                      ? null
                      : '${formatFocusMinutes(minutes)} today',
                ),
              ToolPill(
                Icons.shopping_basket_outlined,
                'Shopping',
                walmartBlue,
                (c) => Navigator.of(c).push(ShoppingScreen.route()),
                id: 'shopping',
                status: shop.left == 0
                    ? null
                    : '${shop.left} item${shop.left == 1 ? '' : 's'}',
              ),
              ToolPill(
                Icons.account_balance_wallet_outlined,
                'Money',
                moneyGreen,
                MoneyScreen.open,
                id: 'money',
                status: () {
                  if (money.locked) return null;
                  final n = store.now;
                  final s = monthSums(money.ledger, n.year, n.month);
                  return s.spent == 0 ? null : '${cash(s.spent)} spent';
                }(),
              ),
              ToolPill(
                Icons.local_shipping_outlined,
                'Packages',
                soon > 0 ? const Color(0xFFE08A1E) : const Color(0xFF8A6BBE),
                (c) => Navigator.of(c).push(PackagesScreen.route()),
                id: 'packages',
                status: soon > 0
                    ? '$soon out for delivery'
                    : active.isEmpty
                    ? null
                    : '${active.length} on the way',
              ),
              ToolPill(
                Icons.restaurant_rounded,
                'Food journal',
                foodColor,
                (c) => Navigator.of(c).push(FoodJournalScreen.route()),
                id: 'food',
                status: () {
                  final k = food.loaded
                      ? food.totalsOn(store.now)['kcal'] ?? 0
                      : 0.0;
                  return k == 0 ? null : '${formatNutrient(k)} kcal';
                }(),
              ),
              ToolPill(
                Icons.local_florist_outlined,
                'Plants',
                plants.thirsty > 0 ? waterBlue : plantGreen,
                (c) => Navigator.of(c).push(PlantsScreen.route()),
                id: 'plants',
                status: plants.plants.isEmpty
                    ? null
                    : plants.thirsty == 0
                    ? '${plants.plants.length} happy'
                    : '${plants.thirsty} thirsty',
              ),
              ToolPill(
                Icons.fact_check_outlined,
                'Test Run',
                const Color(0xFFCC8A2E),
                (c) => Navigator.of(c).push(TestRunScreen.route()),
                id: 'testrun',
                // Ideas waiting to send · cases waiting to be tested.
                status:
                    '${run.unsent} idea${run.unsent == 1 ? '' : 's'} · '
                    '${run.toTest.length} to test',
              ),
              for (final e in extra) e(context),
              // Tools that weren't pills before: on the row if you chose Pill.
              for (final t in allTools)
                if (!_classic.contains(t.id) &&
                    homeShowOf(store, t.id) == HomeShow.pill)
                  ToolPill(
                    t.icon,
                    t.label,
                    t.color,
                    t.open,
                    id: t.id,
                    status: toolBadge(store, t.id),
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
              height: 56,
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
                      // Its own height, not the row's (smaller pills).
                      child: Center(child: Bouncy(child: _Pill(p, scheme))),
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

/// Build 243: a smaller pill, the name on top and its status under it
/// (just the name, centered, when there's nothing to report). Same font
/// as the rest of the app, only smaller sizes.
class _Pill extends StatelessWidget {
  const _Pill(this.p, this.scheme);
  final ToolPill p;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final ink = Color.lerp(p.color, scheme.onSurface, 0.45)!;
    return Material(
      color: Color.alphaBlend(p.color.withValues(alpha: 0.08), scheme.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.color.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => p.open(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 5, 12, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(p.icon, size: 17, color: p.color),
              const SizedBox(width: 7),
              Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.label,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (p.status case final s? when s.isNotEmpty)
                    Text(
                      s,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: ink,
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
