import 'package:material_ui/material_ui.dart';

import '../../platform/parcel_tracker.dart';
import '../store_scope.dart';
import 'packages_screen.dart';
import 'shopping_screen.dart';

/// Shopping: the list and packages as two tabs. The Today shortcut for
/// packages still opens straight on Packages.
class ShopTabs extends StatefulWidget {
  const ShopTabs({super.key, this.initial = 0});

  /// 0 the list, 1 packages.
  final int initial;

  static Route<void> route([int tab = 0]) =>
      MaterialPageRoute(builder: (_) => ShopTabs(initial: tab));

  @override
  State<ShopTabs> createState() => _ShopTabsState();
}

class _ShopTabsState extends State<ShopTabs> {
  late int _tab = widget.initial;

  @override
  Widget build(BuildContext context) {
    final tabs = _ShopSwitch(
      tab: _tab,
      onChanged: (t) => setState(() => _tab = t),
    );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(
            begin: Offset(
              child.key == const ValueKey('tab-packages') ? 0.04 : -0.04,
              0,
            ),
            end: Offset.zero,
          ).animate(a),
          child: child,
        ),
      ),
      child: _tab == 0
          ? ShoppingScreen(key: const ValueKey('tab-list'), tabs: tabs)
          : PackagesScreen(key: const ValueKey('tab-packages'), tabs: tabs),
    );
  }
}

class _ShopSwitch extends StatelessWidget implements PreferredSizeWidget {
  const _ShopSwitch({required this.tab, required this.onChanged});
  final int tab;
  final ValueChanged<int> onChanged;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tracker = ParcelTracker.of(StoreScope.of(context));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ListenableBuilder(
        listenable: tracker,
        builder: (context, _) {
          final coming = tracker.active.length;
          return SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              key: const ValueKey('shop-tab'),
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: scheme.secondaryContainer,
              ),
              segments: [
                const ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.shopping_basket_outlined),
                  label: Text('List', key: ValueKey('shop-tab-list')),
                ),
                ButtonSegment(
                  value: 1,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(
                    coming > 0 ? 'Packages · $coming' : 'Packages',
                    key: const ValueKey('shop-tab-packages'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: {tab},
              onSelectionChanged: (v) => onChanged(v.first),
            ),
          );
        },
      ),
    );
  }
}
