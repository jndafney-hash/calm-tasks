import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/blocks.dart';
import '../../data/task_store.dart';
import 'project_screen.dart' show ensureBlock, blocksOf, blockIcon;

/// Build 332: a hobby page's own sections (Gaming's Backlog, Wishlist…)
/// can be reordered and removed like any field, per mode. Pref
/// `sections.<listId>.<mode>` = {"o": order, "h": hidden}.
class PageSections {
  PageSections(this.store, this.listId, this.mode);
  final TaskStore store;
  final int listId;
  final String mode;

  String get _key => 'sections.$listId.$mode';

  (List<String>, Set<String>) get _saved {
    try {
      final j = jsonDecode(store.pref(_key) ?? '{}');
      if (j is! Map) return (const [], const {});
      return (
        [for (final x in (j['o'] as List?) ?? const []) '$x'],
        {for (final x in (j['h'] as List?) ?? const []) '$x'},
      );
    } catch (_) {
      return (const [], const {});
    }
  }

  /// [all] in your order (new ones at their default spot), hidden left out.
  List<String> shown(List<String> all) {
    final (o, h) = _saved;
    return [
      for (final id in ordered(all, o))
        if (!h.contains(id)) id,
    ];
  }

  bool isHidden(String id) => _saved.$2.contains(id);

  /// [saved] first (the ones that still exist), then any new ones in
  /// their default places.
  static List<String> ordered(List<String> all, List<String> saved) {
    final out = [
      for (final id in saved)
        if (all.contains(id)) id,
    ];
    for (final (i, id) in all.indexed) {
      if (out.contains(id)) continue;
      // After the default one before it, if that's there.
      final before = i == 0 ? null : all[i - 1];
      final at = before == null ? 0 : out.indexOf(before) + 1;
      out.insert(at.clamp(0, out.length), id);
    }
    return out;
  }

  Future<void> save(List<String> order, Set<String> hidden) => store.setPref(
    _key,
    jsonEncode({'o': order, 'h': hidden.toList()..sort()}),
  );
}

/// The Fields sheet: drag to reorder, switch off to remove (switch back
/// on any time), and add a general field (Tasks, Notes, Files…).
Future<void> editPageSections(
  BuildContext context, {
  required PageSections sections,
  required List<(String, String)> all,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _SectionsSheet(sections: sections, all: all),
);

class _SectionsSheet extends StatefulWidget {
  const _SectionsSheet({required this.sections, required this.all});
  final PageSections sections;
  final List<(String, String)> all;

  @override
  State<_SectionsSheet> createState() => _SectionsSheetState();
}

class _SectionsSheetState extends State<_SectionsSheet> {
  late final List<String> _order = PageSections.ordered([
    for (final (id, _) in widget.all) id,
  ], widget.sections._saved.$1);
  late final Set<String> _hidden = {...widget.sections._saved.$2};

  String _label(String id) =>
      widget.all.where((x) => x.$1 == id).firstOrNull?.$2 ?? id;

  Future<void> _save() => widget.sections.save(_order, _hidden);

  @override
  Widget build(BuildContext context) {
    final store = widget.sections.store;
    final have = {
      for (final b in blocksOf(store, widget.sections.listId)) b.kind,
    };
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Fields on this page',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
            child: Text(
              'Drag to reorder. Switch one off to remove it; switch it back '
              'on any time.',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: ReorderableListView(
              buildDefaultDragHandles: false,
              onReorderItem: (from, to) {
                setState(() => _order.insert(to, _order.removeAt(from)));
                _save();
              },
              footer: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, 4),
                    child: Text(
                      'GENERAL FIELDS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                  for (final k in const [
                    BlockKind.tasks,
                    BlockKind.notes,
                    BlockKind.files,
                    BlockKind.shopping,
                    BlockKind.ideas,
                    BlockKind.log,
                    BlockKind.budget,
                    BlockKind.research,
                  ])
                    ListTile(
                      key: ValueKey('page-general-${k.name}'),
                      leading: Icon(blockIcon(k)),
                      title: Text(blockKindLabel(k)),
                      subtitle: Text(
                        have.contains(k)
                            ? 'On this page (below)'
                            : 'Every project can have it',
                      ),
                      trailing: have.contains(k)
                          ? const Icon(
                              Icons.check_rounded,
                              color: Color(0xFF2EAD6B),
                            )
                          : const Icon(Icons.add_rounded),
                      onTap: have.contains(k)
                          ? null
                          : () async {
                              await ensureBlock(
                                store,
                                widget.sections.listId,
                                k,
                              );
                              if (mounted) setState(() {});
                            },
                    ),
                  const SizedBox(height: 16),
                ],
              ),
              children: [
                for (final (i, id) in _order.indexed)
                  ListTile(
                    key: ValueKey('page-section-$id'),
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_indicator_rounded),
                    ),
                    title: Text(
                      _label(id),
                      style: TextStyle(
                        color: _hidden.contains(id)
                            ? scheme.onSurfaceVariant
                            : null,
                      ),
                    ),
                    trailing: Switch(
                      key: ValueKey('page-section-on-$id'),
                      value: !_hidden.contains(id),
                      onChanged: (on) {
                        setState(
                          () => on ? _hidden.remove(id) : _hidden.add(id),
                        );
                        _save();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
