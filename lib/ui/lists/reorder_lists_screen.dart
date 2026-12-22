import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../store_scope.dart';

/// Drag lists into order, one level at a time: [parentId] null is the
/// top level; a list with lists inside opens the same page for those.
class ReorderListsScreen extends StatelessWidget {
  const ReorderListsScreen({super.key, this.parentId});

  final int? parentId;

  static Route<void> route({int? parentId}) =>
      MaterialPageRoute(builder: (_) => ReorderListsScreen(parentId: parentId));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final lists = index.subLists(parentId).toList();
    final parent = index.list(parentId);

    return Scaffold(
      appBar: AppBar(
        title: Text(parent == null ? 'Reorder lists' : 'Inside ${parent.name}'),
      ),
      body: lists.isEmpty
          ? Center(
              child: Text(
                'Nothing to reorder here.',
                style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              ),
            )
          : ReorderableListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              buildDefaultDragHandles: false,
              header: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Text(
                  'Drag ≡ to move a list. Tap one with lists inside to '
                  'reorder those.',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              onReorderItem: (from, to) {
                final ids = [for (final l in lists) l.id];
                final id = ids.removeAt(from);
                ids.insert(to, id);
                store.reorderLists(parentId, ids);
              },
              children: [
                for (final (i, l) in lists.indexed)
                  _Row(
                    key: ValueKey(l.id),
                    list: l,
                    index: i,
                    inside: index.subLists(l.id).length,
                  ),
              ],
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.list,
    required this.index,
    required this.inside,
  });

  final TaskList list;
  final int index;
  final int inside;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (list.kind) {
      ListKind.project => Icons.work_outline_rounded,
      _ when list.isFolder => Icons.folder_rounded,
      _ => Icons.circle,
    };
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 4),
        leading: Icon(
          icon,
          color: Color(list.color),
          size: icon == Icons.circle ? 14 : 22,
        ),
        title: Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: inside > 0
            ? Text('$inside inside · tap to reorder them')
            : null,
        onTap: inside > 0
            ? () =>
                  Navigator.of(context)
                      .push(ReorderListsScreen.route(parentId: list.id))
            : null,
        trailing: ReorderableDragStartListener(
          index: index,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(
              Icons.drag_handle_rounded,
              semanticLabel: 'Drag to move',
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
