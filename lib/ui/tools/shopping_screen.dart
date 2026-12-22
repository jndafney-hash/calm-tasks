import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/shopping.dart';
import '../../data/shopping_list.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import '../widgets/check_circle.dart';
import '../widgets/task_tile.dart' show swipeThreshold;

const walmartBlue = Color(0xFF0071DC);
const walmartYellow = Color(0xFFFFC220);

/// The shopping list. Items linked to a Walmart product go into the
/// Walmart cart with one button (Walmart's add-to-cart link).
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const ShoppingScreen());

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final _add = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _add.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(ShoppingList list) async {
    final t = _add.text;
    _add.clear();
    await list.add(t);
    _focus.requestFocus();
  }

  Future<void> _send(ShoppingList list) async {
    final items = list.toSend;
    if (items.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final now = StoreScope.read(context).now;
    final ok = await Links.open(walmartCartUri(items));
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn’t open Walmart')),
      );
      return;
    }
    await list.markSent(items, now);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Sent ${items.length} item${items.length == 1 ? '' : 's'} to your '
          'Walmart cart. Tick them off as you get them.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = ShoppingList.of(StoreScope.of(context));
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final open = [
          for (final i in list.items)
            if (!i.done) i,
        ];
        final got = [
          for (final i in list.items)
            if (i.done) i,
        ];
        final unlinked = open.where((i) => i.walmartId == null).length;
        final send = list.toSend;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Shopping list'),
            actions: [
              if (got.isNotEmpty)
                TextButton(
                  onPressed: list.clearDone,
                  child: const Text('Clear checked'),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              BubbleCard(
                tint: walmartBlue,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: TextField(
                    controller: _add,
                    focusNode: _focus,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(list),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Add an item  (“2 milk”)',
                      suffixIcon: IconButton(
                        tooltip: 'Add',
                        icon: Icon(
                          Icons.add_circle_rounded,
                          color: walmartBlue,
                        ),
                        onPressed: () => _submit(list),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (list.items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 60),
                  child: Column(
                    children: [
                      const BubbleIcon(
                        icon: Icons.shopping_basket_outlined,
                        color: walmartBlue,
                        size: 84,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Nothing on the list',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Add what you need. Link items to Walmart products '
                        'once, then send the whole list to your cart.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              for (final i in open) _Row(item: i, list: list),
              if (unlinked > 0 && open.length > unlinked)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                  child: Text(
                    '$unlinked not linked to Walmart yet: tap one to link it.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (got.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                  child: Text(
                    'Got it · ${got.length}',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                for (final i in got) _Row(item: i, list: list),
              ],
            ],
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: send.isEmpty
              ? null
              : FloatingActionButton.extended(
                  backgroundColor: walmartBlue,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  onPressed: () => _send(list),
                  icon: const Icon(Icons.shopping_cart_checkout_rounded),
                  label: Text('Send ${send.length} to Walmart cart'),
                ),
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.list});

  final ShopItem item;
  final ShoppingList list;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linked = item.walmartId != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey(item.id),
        direction: DismissDirection.endToStart,
        dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.delete_outline_rounded, color: scheme.error),
        ),
        onDismissed: (_) {
          final at = list.items.indexOf(item);
          list.remove(item.id);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Removed ${item.name}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => list.restore(item, at),
              ),
            ),
          );
        },
        child: BubbleCard(
          tint: item.done ? scheme.outline : walmartBlue,
          strength: item.done ? 0.3 : 0.6,
          radius: 20,
          child: InkWell(
            onTap: () => showShopItem(context, item.id),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 8, 2),
              child: Row(
                children: [
                  CheckCircle(
                    done: item.done,
                    color: walmartBlue,
                    onTap: () => list.toggle(item.id),
                  ),
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        decoration: item.done
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.done ? scheme.onSurfaceVariant : null,
                      ),
                    ),
                  ),
                  if (item.qty > 1)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: walmartBlue.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '×${item.qty}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: walmartBlue,
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Icon(
                    item.sentAt != null && !item.done
                        ? Icons.shopping_cart_rounded
                        : linked
                        ? Icons.link_rounded
                        : Icons.add_link_rounded,
                    size: 20,
                    color: linked
                        ? walmartBlue
                        : scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    semanticLabel: item.sentAt != null
                        ? 'In Walmart cart'
                        : linked
                        ? 'Linked to Walmart'
                        : 'Not linked',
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

/// Edit one item: name, how many, its Walmart product.
Future<void> showShopItem(BuildContext context, String id) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(id: id),
    );

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.id});
  final String id;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final ShoppingList _list = ShoppingList.of(StoreScope.read(context));
  late final _name = TextEditingController(text: _item?.name ?? '');
  final _link = TextEditingController();
  String? _linkError;

  ShopItem? get _item =>
      _list.items.where((i) => i.id == widget.id).firstOrNull;

  @override
  void dispose() {
    _name.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final c = await Clipboard.getData(Clipboard.kTextPlain);
    if (c?.text != null) {
      _link.text = c!.text!;
      await _useLink();
    }
  }

  Future<void> _useLink() async {
    final id = walmartIdFrom(_link.text);
    if (id == null) {
      setState(() => _linkError = 'That isn’t a Walmart product link');
      return;
    }
    setState(() => _linkError = null);
    _link.clear();
    await _list.link(widget.id, id);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _list,
      builder: (context, _) {
        final item = _item;
        if (item == null) return const SizedBox(height: 80);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(border: InputBorder.none),
                onSubmitted: (v) => _list.rename(item.id, v),
                onTapOutside: (_) => _list.rename(item.id, _name.text),
              ),
              Row(
                children: [
                  const Text('How many'),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Fewer',
                    onPressed: item.qty > 1
                        ? () => _list.setQty(item.id, item.qty - 1)
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${item.qty}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'More',
                    onPressed: () => _list.setQty(item.id, item.qty + 1),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const Divider(height: 28),
              Row(
                children: [
                  const BubbleIcon(
                    icon: Icons.storefront_rounded,
                    color: walmartBlue,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      item.walmartId == null
                          ? 'Not linked to Walmart'
                          : 'Linked to Walmart item ${item.walmartId}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (item.walmartId == null) ...[
                Text(
                  '1. Find it on Walmart and tap Share → Copy link.\n'
                  '2. Come back and paste it here. Next time “${item.name}” '
                  'is linked by itself.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => Links.open(walmartSearchUri(item.name)),
                  icon: const Icon(Icons.search_rounded),
                  label: Text('Find “${item.name}” on Walmart'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  onSubmitted: (_) => _useLink(),
                  decoration: InputDecoration(
                    labelText: 'Walmart product link',
                    errorText: _linkError,
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      icon: const Icon(Icons.content_paste_rounded),
                      onPressed: _paste,
                    ),
                  ),
                ),
              ] else
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          Links.open(walmartProductUri(item.walmartId!)),
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('See product'),
                    ),
                    TextButton(
                      onPressed: () => _list.link(item.id, null),
                      child: const Text('Unlink'),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                onPressed: () {
                  _list.remove(item.id);
                  Navigator.pop(context);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove from list'),
              ),
            ],
          ),
        );
      },
    );
  }
}
