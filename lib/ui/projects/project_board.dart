import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/supplies.dart';
import '../../data/shopping_list.dart';

import '../../core/blocks.dart';
import '../../core/models.dart';
import '../../data/project_extras.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import '../widgets/bubble_card.dart';
import 'project_screen.dart' show blockIcon, blockTitle;

/// Whether a project shows as a board (pref `proj.board.<id>`).
bool boardOn(TaskStore store, int id) => store.pref('proj.board.$id') == '1';
Future<void> setBoardOn(TaskStore store, int id, bool on) =>
    store.setPref('proj.board.$id', on ? '1' : '');

Set<String> _keys(TaskStore store, String pref) {
  try {
    final j = jsonDecode(store.pref(pref) ?? '[]');
    return {if (j is List) ...j.map((e) => '$e')};
  } catch (_) {
    return {};
  }
}

Future<void> _toggleKey(TaskStore store, String pref, String key) {
  final s = _keys(store, pref);
  s.contains(key) ? s.remove(key) : s.add(key);
  return store.setPref(pref, jsonEncode(s.toList()));
}

/// The project as a board: each part (tasks, notes, ideas…) is a card
/// with a peek inside, two to a row; wide cards take the whole row.
/// Hold a card to make it wide or small, move it or hide it. Tap one to
/// open it in the list view.
class ProjectBoard extends StatelessWidget {
  const ProjectBoard({
    super.key,
    required this.project,
    required this.blocks,
    required this.onOpen,
    required this.onMove,
  });
  final TaskList project;
  final List<ProjectBlock> blocks;
  final void Function(ProjectBlock b) onOpen;

  /// 'up' or 'down'.
  final void Function(ProjectBlock b, String dir) onMove;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final wide = _keys(store, 'proj.wide.${project.id}');
    final hidden = _keys(store, 'proj.boardhide.${project.id}');
    final shown = [
      for (final b in blocks)
        if (!hidden.contains(b.key)) b,
    ];
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: LayoutBuilder(
        builder: (context, box) {
          final half = (box.maxWidth - 10) / 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                key: ValueKey('board-${project.id}'),
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, b) in shown.indexed)
                    SizedBox(
                      width: wide.contains(b.key) ? box.maxWidth : half,
                      child: _BoardCard(
                        project: project,
                        block: b,
                        wide: wide.contains(b.key),
                        onTap: () => onOpen(b),
                        onHold: () => _menu(
                          context,
                          store,
                          b,
                          wide: wide.contains(b.key),
                          first: i == 0,
                          last: i == shown.length - 1,
                        ),
                      ),
                    ),
                ],
              ),
              if (hidden.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final b in blocks)
                        if (hidden.contains(b.key))
                          ActionChip(
                            key: ValueKey('board-show-${b.key}'),
                            avatar: Icon(
                              Icons.visibility_outlined,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                            label: Text(blockTitle(store, b)),
                            onPressed: () => _toggleKey(
                              store,
                              'proj.boardhide.${project.id}',
                              b.key,
                            ),
                          ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _menu(
    BuildContext context,
    TaskStore store,
    ProjectBlock b, {
    required bool wide,
    required bool first,
    required bool last,
  }) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('board-size'),
              leading: Icon(
                wide ? Icons.view_column_rounded : Icons.view_stream_rounded,
              ),
              title: Text(wide ? 'Make it small' : 'Make it wide'),
              onTap: () => Navigator.pop(c, 'size'),
            ),
            if (!first)
              ListTile(
                leading: const Icon(Icons.arrow_back_rounded),
                title: const Text('Move earlier'),
                onTap: () => Navigator.pop(c, 'up'),
              ),
            if (!last)
              ListTile(
                leading: const Icon(Icons.arrow_forward_rounded),
                title: const Text('Move later'),
                onTap: () => Navigator.pop(c, 'down'),
              ),
            ListTile(
              key: const ValueKey('board-hide'),
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide from the board'),
              onTap: () => Navigator.pop(c, 'hide'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    switch (pick) {
      case 'size':
        await _toggleKey(store, 'proj.wide.${project.id}', b.key);
      case 'hide':
        await _toggleKey(store, 'proj.boardhide.${project.id}', b.key);
      case 'up' || 'down':
        onMove(b, pick!);
    }
  }
}

class _BoardCard extends StatelessWidget {
  const _BoardCard({
    required this.project,
    required this.block,
    required this.wide,
    required this.onTap,
    required this.onHold,
  });
  final TaskList project;
  final ProjectBlock block;
  final bool wide;
  final VoidCallback onTap;
  final VoidCallback onHold;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = Color(project.color);
    final (count, lines) = _peek(store);
    return Bouncy(
      child: BubbleCard(
        key: ValueKey('board-card-${block.key}'),
        tint: color,
        strength: 0.5,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onHold,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(blockIcon(block.kind), size: 18, color: color),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        blockTitle(store, block),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (count != null)
                      Text(
                        '$count',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                if (lines.isEmpty)
                  Text(
                    count == 0 ? 'Nothing yet' : 'Tap to open',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  for (final l in lines.take(wide ? 5 : 3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '• $l',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// How many things are in it and the first few, where cheap to know.
  (int?, List<String>) _peek(TaskStore store) {
    final id = project.id;
    switch (block.kind) {
      case BlockKind.tasks || BlockKind.shopping:
        final open = store.index
            .tasksInList(block.sectionId ?? id, store.now)
            .where((t) => !t.isDone && t.parentId == null)
            .toList();
        return (open.length, [for (final t in open) t.title]);
      case BlockKind.notes:
        final n = store.notesFor(id);
        return (
          n.length,
          [
            for (final x in n)
              if (x.title.trim().isNotEmpty) x.title.trim(),
          ],
        );
      case BlockKind.files:
        final f = store.filesFor(id);
        return (f.length, const []);
      case BlockKind.ideas || BlockKind.contacts || BlockKind.specs:
        final e = ProjectExtras(store, id).entries(block.kind.name);
        return (e.length, [for (final x in e) x.text]);
      case BlockKind.supplies:
        final s = ShoppingList.of(store)
            .supplies(id, block.role ?? SupplyRole.materials)
            .where((i) => !i.done)
            .toList();
        return (s.length, [for (final i in s) i.name]);
      case BlockKind.research || BlockKind.budget || BlockKind.log:
        return (null, const []);
    }
  }
}
