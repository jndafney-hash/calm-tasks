import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/link_import.dart';
import '../../core/shop_options.dart';
import '../../platform/link_fetch.dart';
import '../projects/supplies_ui.dart';
import '../widgets/bubble_card.dart';

const _best = Color(0xFF2E9E5B);

/// Paste one or more links (a product page, or a page listing several):
/// shows each product's picture, name, stores and prices, pack size and a
/// quantity, then adds the ones you keep. Pops with (product, quantity)s.
class LinkImportScreen extends StatefulWidget {
  const LinkImportScreen({super.key, required this.where, this.qty = true});

  /// "Shopping", "Materials"… (for the title and button).
  final String where;

  /// Show the quantity stepper (not when adding options to one item).
  final bool qty;

  static Future<List<(LinkProduct, int)>?> open(
    BuildContext context, {
    required String where,
    bool qty = true,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LinkImportScreen(where: where, qty: qty),
    ),
  );

  @override
  State<LinkImportScreen> createState() => _LinkImportScreenState();
}

class _Row {
  _Row(this.p) : qty = 1;
  LinkProduct p;
  int qty;
  bool keep = true;
}

class _LinkImportScreenState extends State<LinkImportScreen> {
  final _text = TextEditingController();
  var _reading = false;
  var _read = false;
  final _rows = <_Row>[];
  final _failed = <Uri>[];

  @override
  void initState() {
    super.initState();
    // A link you just copied fills in by itself.
    Clipboard.getData(Clipboard.kTextPlain).then((d) {
      final t = d?.text ?? '';
      if (mounted && _text.text.isEmpty && extractLinks(t).isNotEmpty) {
        setState(() => _text.text = t.trim());
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (extractLinks(_text.text).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paste a link that starts with https://')),
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _reading = true);
    final (found, failed) = await LinkFetch.read(_text.text);
    if (!mounted) return;
    setState(() {
      _reading = false;
      _read = true;
      final have = {for (final r in _rows) r.p.name.toLowerCase()};
      _rows.addAll([
        for (final p in found)
          if (have.add(p.name.toLowerCase())) _Row(p),
      ]);
      _failed
        ..clear()
        ..addAll(failed);
      _text.clear();
    });
  }

  /// A page that couldn't be read: add it by its link anyway.
  void _plain(Uri u) {
    final tail = u.pathSegments
        .where((s) => s.length > 3 && !RegExp(r'^\d+$').hasMatch(s))
        .lastOrNull;
    final name = tail == null
        ? storeFromHost(u.host)
        : tail
              .replaceAll(RegExp(r'[-_+]'), ' ')
              .replaceAll(RegExp(r'\.\w+$'), '')
              .trim();
    setState(() {
      _failed.remove(u);
      _rows.add(
        _Row(
          LinkProduct(
            name: name.isEmpty
                ? u.host
                : name[0].toUpperCase() + name.substring(1),
            link: u.toString(),
            prices: [
              StorePrice(storeFromHost(u.host), null, link: u.toString()),
            ],
          ),
        ),
      );
    });
  }

  Future<void> _rename(_Row r) async {
    final c = TextEditingController(text: r.p.name);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Name'),
        content: TextField(
          key: const ValueKey('import-name'),
          controller: c,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
        ),
        actions: [
          FilledButton(
            key: const ValueKey('import-name-save'),
            onPressed: () => Navigator.pop(d, c.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    if (v != null && v.isNotEmpty) setState(() => r.p = r.p.copyWith(name: v));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final keep = _rows.where((r) => r.keep).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Import to ${widget.where}')),
      bottomNavigationBar: keep.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: FilledButton.icon(
                  key: const ValueKey('import-add'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(context, [
                    for (final r in keep) (r.p, r.qty),
                  ]),
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: Text('Add ${keep.length} to ${widget.where}'),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          BubbleCard(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('import-links'),
                    controller: _text,
                    minLines: 1,
                    maxLines: 5,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      hintText: 'Paste links (one or several)',
                      border: InputBorder.none,
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                  Row(
                    children: [
                      TextButton.icon(
                        key: const ValueKey('import-paste'),
                        onPressed: () async {
                          final d = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (d?.text != null) {
                            setState(
                              () => _text.text = [
                                _text.text.trim(),
                                d!.text!.trim(),
                              ].where((s) => s.isNotEmpty).join('\n'),
                            );
                          }
                        },
                        icon: const Icon(Icons.content_paste_rounded),
                        label: const Text('Paste'),
                      ),
                      const Spacer(),
                      FilledButton(
                        key: const ValueKey('import-read'),
                        onPressed: _reading ? null : _go,
                        child: _reading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(_read ? 'Read more' : 'Read'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!_read && !_reading)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
              child: Text(
                'Works with most store pages (Amazon, Walmart, Target, '
                'Michaels, The Home Depot, IKEA…). It reads the name, '
                'picture, price and pack size the page shares. Only the '
                'link is sent, to that store.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
            ),
          for (final u in _failed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: BubbleCard(
                tint: scheme.error,
                strength: 0.5,
                child: ListTile(
                  key: ValueKey('import-failed-${u.host}'),
                  leading: Icon(Icons.link_off_rounded, color: scheme.error),
                  title: Text('Couldn’t read ${storeFromHost(u.host)}'),
                  subtitle: Text(
                    u.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: TextButton(
                    onPressed: () => _plain(u),
                    child: const Text('Add link only'),
                  ),
                ),
              ),
            ),
          for (final (i, r) in _rows.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _ProductCard(
                key: ValueKey('import-row-$i'),
                index: i,
                row: r,
                showQty: widget.qty,
                onChanged: () => setState(() {}),
                onRename: () => _rename(r),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    super.key,
    required this.index,
    required this.row,
    required this.showQty,
    required this.onChanged,
    required this.onRename,
  });
  final int index;
  final _Row row;
  final bool showQty;
  final VoidCallback onChanged;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = row.p;
    final best = p.best;
    final priced = p.prices.where((x) => x.price != null).length;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: row.keep ? 1 : 0.45,
      child: BubbleCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: ValueKey('import-keep-$index'),
                value: row.keep,
                onChanged: (v) {
                  row.keep = v ?? false;
                  onChanged();
                },
              ),
              OfferImage(p.image, size: 72),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: onRename,
                      child: Text(
                        p.name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (p.size.isNotEmpty || p.brand.isNotEmpty)
                      Text(
                        [
                          p.brand,
                          p.size,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final sp in p.prices)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (priced > 1 && sp == best
                                          ? _best
                                          : scheme.primary)
                                      .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              [
                                if (sp.store.isNotEmpty) sp.store,
                                sp.price == null ? 'no price' : money(sp.price),
                                if (priced > 1 && sp == best) 'best',
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: priced > 1 && sp == best ? _best : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (showQty)
                      Row(
                        children: [
                          Text(
                            'Quantity',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                          const Spacer(),
                          IconButton(
                            key: ValueKey('import-qty-down-$index'),
                            visualDensity: VisualDensity.compact,
                            onPressed: row.qty <= 1
                                ? null
                                : () {
                                    row.qty--;
                                    onChanged();
                                  },
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          Text(
                            '${row.qty}',
                            key: ValueKey('import-qty-$index'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            key: ValueKey('import-qty-up-$index'),
                            visualDensity: VisualDensity.compact,
                            onPressed: row.qty >= 99
                                ? null
                                : () {
                                    row.qty++;
                                    onChanged();
                                  },
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                    if (showQty && best?.price != null && row.qty > 1)
                      Text(
                        '${money(best!.price! * row.qty)} for ${row.qty}'
                        '${p.pack > 1 ? ' (${p.pack * row.qty} pieces)' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
