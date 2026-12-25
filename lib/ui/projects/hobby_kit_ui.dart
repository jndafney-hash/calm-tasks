import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/hobby_kit.dart';
import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'gaming_widgets.dart'
    show GamingCard, askGaming, chooseGaming, gamingAdd;
import 'page_theme_ui.dart';
import 'panel_home.dart';

/// The kit a page uses, from the theme it wears (null: none).
HobbyKit? kitFor(TaskStore store, int listId) =>
    switch (pageThemeOf(store, listId)?.motif) {
      PageMotif.printer => printingKit,
      PageMotif.terrarium => plantsKit,
      _ => null,
    };

KitData kitDataOf(TaskStore store, int listId) {
  final j = panelJson(store, 'kit', listId);
  if (j == null) return const KitData();
  return _memo[j] ??= KitData.fromJson(j);
}

final _memo = Expando<KitData>('kit');

Future<void> saveKitData(TaskStore store, int listId, KitData d) =>
    store.setPref('kit.$listId', jsonEncode(d.toJson()));

int kitModeOf(TaskStore store, int listId) =>
    int.tryParse(store.pref('kit.mode.$listId') ?? '') ?? 0;

String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

/// A kit page's own sections (build 261): a mode switch, then its cards.
class HobbyKitPanel extends StatelessWidget {
  const HobbyKitPanel({super.key, required this.listId, required this.kit});
  final int listId;
  final HobbyKit kit;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final mode = kitModeOf(store, listId).clamp(0, kit.modes.length - 1);
    final data = kitDataOf(store, listId);
    Future<void> save(KitData d) => saveKitData(store, listId, d);
    return Padding(
      key: ValueKey('kit-${kit.id}-$listId'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kit.modes.length > 1) ...[
            SegmentedButton<int>(
              key: const ValueKey('kit-mode'),
              showSelectedIcon: false,
              segments: [
                for (final (i, m) in kit.modes.indexed)
                  ButtonSegment(value: i, label: Text(m.label)),
              ],
              selected: {mode},
              onSelectionChanged: (s) =>
                  store.setPref('kit.mode.$listId', '${s.first}'),
            ),
            const SizedBox(height: 10),
          ],
          for (final c in kit.modes[mode].cards)
            _KitCardView(
              card: c,
              items: data.of(c.id),
              now: store.now,
              save: (items) => save(data.put(c.id, items)),
            ),
        ],
      ),
    );
  }
}

class _KitCardView extends StatelessWidget {
  const _KitCardView({
    required this.card,
    required this.items,
    required this.now,
    required this.save,
  });
  final KitCard card;
  final List<KitItem> items;
  final DateTime now;
  final Future<void> Function(List<KitItem>) save;

  Future<void> _add(BuildContext context) async {
    final c = card;
    switch (c.kind) {
      case CardKind.layers:
        final i = await chooseGaming(context, 'Add a layer', [
          for (final (n, _) in layerPresets) n,
          'Something else…',
        ]);
        if (i == null || !context.mounted) return;
        if (i < layerPresets.length) {
          final (n, col) = layerPresets[i];
          await save([...items, KitItem(id: _newId(), name: n, color: col)]);
        } else {
          final n = await askGaming(context, 'Layer');
          if (n == null || n.isEmpty) return;
          await save([
            ...items,
            KitItem(id: _newId(), name: n, color: 0xFF9E9E9E),
          ]);
        }
        return;
      case CardKind.amounts:
        final name = await askGaming(context, 'Spool', hint: 'Silk green PLA');
        if (name == null || name.isEmpty || !context.mounted) return;
        final ci = await chooseGaming(context, 'Color', [
          for (final (n, _) in filamentColors) n,
        ]);
        if (!context.mounted) return;
        final q = await askGaming(
          context,
          'How much is left (${c.unit})',
          initial: '1000',
          keyboard: TextInputType.number,
        );
        await save([
          ...items,
          KitItem(
            id: _newId(),
            name: name,
            color: ci == null ? 0xFF9E9E9E : filamentColors[ci].$2,
            amount: double.tryParse(q ?? '') ?? 1000,
          ),
        ]);
        return;
      default:
        break;
    }
    if (!context.mounted) return;
    final name = await askGaming(
      context,
      c.title,
      hint: c.kind == CardKind.links ? 'Printables · Dragon' : '',
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    var item = KitItem(id: _newId(), name: name);
    if (c.kind == CardKind.pairs) {
      final v = await askGaming(context, name, hint: c.valueHint);
      item = item.copyWith(value: v ?? '');
    } else if (c.kind == CardKind.links) {
      final v = await askGaming(context, 'Link', hint: 'https://…');
      if (v == null || v.isEmpty) return;
      item = item.copyWith(value: v.contains('://') ? v : 'https://$v');
    } else if (c.kind == CardKind.reminders) {
      final v = await askGaming(
        context,
        'Every how many days?',
        initial: '${c.everyDays}',
        keyboard: TextInputType.number,
      );
      item = item.copyWith(every: int.tryParse(v ?? '') ?? c.everyDays);
    }
    await save([...items, item]);
  }

  Future<void> _menu(BuildContext context, KitItem it) async {
    final i = await chooseGaming(context, it.name, [
      'Rename',
      if (card.kind == CardKind.pairs) 'Change value',
      if (card.kind == CardKind.amounts) 'Set amount',
      if (card.kind == CardKind.reminders) 'Change how often',
      if (card.kind == CardKind.chips) it.low ? 'Not low' : 'Running low',
      if (card.kind == CardKind.layers || card.kind == CardKind.stages)
        'Move up',
      'Remove',
    ]);
    if (i == null || !context.mounted) return;
    final opts = [
      'rename',
      if (card.kind == CardKind.pairs) 'value',
      if (card.kind == CardKind.amounts) 'amount',
      if (card.kind == CardKind.reminders) 'every',
      if (card.kind == CardKind.chips) 'low',
      if (card.kind == CardKind.layers || card.kind == CardKind.stages) 'up',
      'remove',
    ];
    Future<void> put(KitItem n) =>
        save([for (final x in items) x.id == it.id ? n : x]);
    switch (opts[i]) {
      case 'rename':
        final n = await askGaming(context, 'Rename', initial: it.name);
        if (n != null && n.isNotEmpty) await put(it.copyWith(name: n));
      case 'value':
        final v = await askGaming(
          context,
          it.name,
          initial: it.value,
          hint: card.valueHint,
        );
        if (v != null) await put(it.copyWith(value: v));
      case 'amount':
        final v = await askGaming(
          context,
          'How much is left (${card.unit})',
          initial: _num(it.amount),
          keyboard: TextInputType.number,
        );
        final q = double.tryParse(v ?? '');
        if (q != null) await put(it.copyWith(amount: q));
      case 'every':
        final v = await askGaming(
          context,
          'Every how many days?',
          initial: '${it.every}',
          keyboard: TextInputType.number,
        );
        final e = int.tryParse(v ?? '');
        if (e != null && e > 0) await put(it.copyWith(every: e));
      case 'low':
        await put(it.copyWith(low: !it.low));
      case 'up':
        final l = [...items];
        final k = l.indexWhere((x) => x.id == it.id);
        if (k > 0) {
          l.insert(k - 1, l.removeAt(k));
          await save(l);
        }
      case 'remove':
        await save([
          for (final x in items)
            if (x.id != it.id) x,
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = card;
    final empty = items.isEmpty;
    Widget body;
    switch (c.kind) {
      case CardKind.stages:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final it in items)
              InkWell(
                key: ValueKey('kit-item-${it.id}'),
                onLongPress: () => _menu(context, it),
                onTap: () => save([
                  for (final x in items)
                    x.id == it.id
                        ? x.copyWith(stage: (x.stage + 1) % c.stages.length)
                        : x,
                ]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              it.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                for (var k = 0; k < c.stages.length; k++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    width: 18,
                                    height: 5,
                                    margin: const EdgeInsets.only(right: 3),
                                    decoration: BoxDecoration(
                                      color: k <= it.stage
                                          ? scheme.primary
                                          : scheme.outlineVariant,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          c.stages[it.stage.clamp(0, c.stages.length - 1)],
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case CardKind.reminders:
        final sorted = [...items]
          ..sort((a, b) => a.dueIn(now).compareTo(b.dueIn(now)));
        body = Column(
          children: [
            for (final it in sorted)
              InkWell(
                key: ValueKey('kit-item-${it.id}'),
                onTap: () => save([
                  for (final x in items)
                    x.id == it.id ? x.copyWith(lastDone: now) : x,
                ]),
                onLongPress: () => _menu(context, it),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        it.dueIn(now) <= 0
                            ? Icons.radio_button_unchecked_rounded
                            : Icons.check_circle_rounded,
                        size: 20,
                        color: it.dueIn(now) <= 0
                            ? scheme.primary
                            : const Color(0xFF3CB371),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(it.name)),
                      Text(
                        'every ${it.every} d · ${_due(it.dueIn(now))}',
                        style: TextStyle(
                          fontSize: 12,
                          color: it.dueIn(now) < 0
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                          fontWeight: it.dueIn(now) <= 0
                              ? FontWeight.w700
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case CardKind.amounts:
        body = Wrap(
          spacing: 14,
          runSpacing: 10,
          children: [
            for (final it in items)
              InkWell(
                key: ValueKey('kit-item-${it.id}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => _menu(context, it),
                child: SizedBox(
                  width: 70,
                  child: Column(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Color(it.color),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: it.amount <= c.lowBelow
                                ? scheme.error
                                : scheme.outlineVariant,
                            width: it.amount <= c.lowBelow ? 3 : 1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        it.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        '${_num(it.amount)} ${c.unit}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: it.amount <= c.lowBelow
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case CardKind.chips:
        body = Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final it in items)
              GestureDetector(
                key: ValueKey('kit-item-${it.id}'),
                onLongPress: () => save([
                  for (final x in items)
                    x.id == it.id ? x.copyWith(low: !x.low) : x,
                ]),
                child: InputChip(
                  label: Text(it.low ? '${it.name} · low' : it.name),
                  side: it.low ? BorderSide(color: scheme.error) : null,
                  labelStyle: it.low ? TextStyle(color: scheme.error) : null,
                  onPressed: () => _menu(context, it),
                ),
              ),
          ],
        );
      case CardKind.pairs:
        body = Column(
          children: [
            for (final it in items)
              InkWell(
                key: ValueKey('kit-item-${it.id}'),
                onTap: () => _menu(context, it),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Text(it.name)),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          it.value,
                          textAlign: TextAlign.end,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      case CardKind.links:
        body = Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final it in items)
              InputChip(
                key: ValueKey('kit-item-${it.id}'),
                label: Text(it.name),
                onPressed: () {
                  final u = Uri.tryParse(it.value);
                  if (u != null) Links.open(u);
                },
                onDeleted: () => _menu(context, it),
                deleteIcon: const Icon(Icons.more_horiz_rounded, size: 18),
              ),
          ],
        );
      case CardKind.layers:
        body = ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              for (final it in items)
                InkWell(
                  key: ValueKey('kit-item-${it.id}'),
                  onTap: () => _menu(context, it),
                  child: Container(
                    height: 30,
                    color: Color(it.color),
                    alignment: Alignment.center,
                    child: Text(
                      it.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color:
                            ThemeData.estimateBrightnessForColor(
                                  Color(it.color),
                                ) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
    }
    return GamingCard(
      id: 'kit-${c.id}',
      title: c.title,
      trailing: gamingAdd('kit-${c.id}', c.add, () => _add(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!empty) body,
          if (c.hint.isNotEmpty || empty)
            Padding(
              padding: EdgeInsets.only(top: empty ? 2 : 6),
              child: Text(
                c.hint.isEmpty ? 'Nothing yet.' : c.hint,
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
            ),
        ],
      ),
    );
  }
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

String _due(int d) => switch (d) {
  < 0 => '${-d} d late',
  0 => 'today',
  1 => 'tomorrow',
  _ => 'in $d d',
};
