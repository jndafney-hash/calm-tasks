import 'package:material_ui/material_ui.dart';

import '../../core/shop_options.dart';
import '../../core/shopping.dart';
import '../../data/shopping_list.dart';
import '../../platform/links.dart';

/// H-E-B's red.
const hebCheckRed = Color(0xFFE31837);

/// "checked today", "checked yesterday", "checked Dec 3".
String checkedLabel(DateTime at, DateTime now) {
  final d = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (d <= 0) return 'checked today';
  if (d == 1) return 'checked yesterday';
  if (d < 7) return 'checked $d days ago';
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return 'checked ${m[at.month - 1]} ${at.day}';
}

/// Opens H-E-B (your saved product, else a search for it); when you come
/// back to Calm Tasks, asks what it cost there and remembers it.
Future<void> checkOnHeb(
  BuildContext context,
  ShoppingList list,
  ShopItem item,
) async {
  final heb = list.storeById('heb');
  if (heb == null) return;
  var away = false;
  late final AppLifecycleListener l;
  l = AppLifecycleListener(
    onStateChange: (s) {
      if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
        away = true;
      } else if (s == AppLifecycleState.resumed && away) {
        l.dispose();
        if (context.mounted) askHebPrice(context, list, item);
      }
    },
  );
  final ok = await Links.open(list.linkFor(item, heb));
  if (!ok) {
    l.dispose();
    if (context.mounted) await askHebPrice(context, list, item);
  }
}

/// "What did it cost at H-E-B?" (prefilled with the last price).
Future<void> askHebPrice(
  BuildContext context,
  ShoppingList list,
  ShopItem item,
) async {
  final last = list.optionOf(item)?.priceAt('heb');
  final c = TextEditingController(text: last?.toStringAsFixed(2) ?? '');
  final at = list.checkedAt(item, 'heb');
  final p = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.storefront_rounded, color: hebCheckRed),
      title: Text('H-E-B price for ${item.name}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('heb-price-field'),
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              prefixText: '\$ ',
              hintText: '3.48',
              helperText: 'For one. Saved for next time.',
            ),
            onSubmitted: (v) => Navigator.pop(ctx, parsePrice(v)),
          ),
          if (at != null && last != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Last time: ${money(last)} · '
                '${checkedLabel(at, DateTime.now())}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Skip'),
        ),
        FilledButton(
          key: const ValueKey('heb-price-save'),
          style: FilledButton.styleFrom(backgroundColor: hebCheckRed),
          onPressed: () => Navigator.pop(ctx, parsePrice(c.text)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  // Dispose after the dialog's closing animation.
  Future<void>.delayed(const Duration(seconds: 1), c.dispose);
  if (p == null) return;
  await list.setPrice(item, 'heb', p);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      persist: false,
      content: Text('Saved ${money(p)} at H-E-B for ${item.name}'),
    ),
  );
}

/// The little red "H-E-B" button on a shopping row.
class HebCheckButton extends StatelessWidget {
  const HebCheckButton({super.key, required this.list, required this.item});
  final ShoppingList list;
  final ShopItem item;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Check the price on H-E-B',
    child: Material(
      color: hebCheckRed.withValues(alpha: 0.1),
      shape: const StadiumBorder(),
      child: InkWell(
        key: ValueKey('heb-check-${item.id}'),
        customBorder: const StadiumBorder(),
        onTap: () => checkOnHeb(context, list, item),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_rounded, size: 15, color: hebCheckRed),
              SizedBox(width: 3),
              Text(
                'H-E-B',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: hebCheckRed,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
