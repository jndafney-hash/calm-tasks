import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../store_scope.dart';
import 'edit_list_sheet.dart';
import 'list_detail_screen.dart';

/// Every list, nested under its parent, with open-task counts.
class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final tree = index.listTree();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return CustomScrollView(
      slivers: [
        SliverSafeArea(
          bottom: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(child: Text('Lists', style: text.displaySmall)),
                  IconButton.filledTonal(
                    tooltip: 'New list',
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerLowest,
                      foregroundColor: scheme.primary,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showEditList(context),
                    icon: const Icon(Icons.create_new_folder_outlined),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _ListRow(
                    name: 'Inbox',
                    icon: Icons.inbox_rounded,
                    color: scheme.outline,
                    depth: 0,
                    count: index.openCount(null),
                    onTap: () =>
                        Navigator.of(context)
                            .push(ListDetailScreen.route(null)),
                  ),
                  for (final (l, depth) in tree) ...[
                    Divider(indent: 56.0 + depth * 20, endIndent: 16),
                    _ListRow(
                      name: l.name,
                      color: Color(l.color),
                      depth: depth,
                      count: index.openCount(l.id),
                      onTap: () =>
                          Navigator.of(context)
                              .push(ListDetailScreen.route(l.id)),
                      onLongPress: () => showListActions(context, l),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
          sliver: SliverToBoxAdapter(
            child: Text(
              'Long-press a list to rename it, add a sub-list or delete it.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

class _ListRow extends StatelessWidget {
  const _ListRow({
    required this.name,
    required this.color,
    required this.depth,
    required this.count,
    required this.onTap,
    this.icon,
    this.onLongPress,
  });

  final String name;
  final Color color;
  final int depth;
  final int count;
  final IconData? icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18.0 + depth * 20, 14, 16, 14),
        child: Row(
          children: [
            if (depth > 0)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.subdirectory_arrow_right_rounded,
                  size: 16,
                  color: scheme.outline,
                ),
              ),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon ?? Icons.circle,
                size: icon == null ? 12 : 18,
                color: color,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: depth == 0 ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (count > 0)
              Text(
                '$count',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rename / add sub-list / delete, for one list.
Future<void> showListActions(BuildContext context, TaskList list) =>
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit list'),
              onTap: () {
                Navigator.pop(sheet);
                showEditList(context, list: list);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Add a sub-list'),
              onTap: () {
                Navigator.pop(sheet);
                showEditList(context, parentId: list.id);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete list'),
              onTap: () {
                Navigator.pop(sheet);
                confirmDeleteList(context, list);
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );

/// Asks first: deleting a list deletes its sub-lists and tasks. Returns
/// true if it was deleted.
Future<bool> confirmDeleteList(BuildContext context, TaskList list) async {
  final store = StoreScope.read(context);
  final ids = store.index.listAndDescendants(list.id);
  final tasks = store.index.tasks.where((t) => ids.contains(t.listId)).length;
  final subs = ids.length - 1;
  final what = [
    if (subs > 0) '$subs sub-list${subs == 1 ? '' : 's'}',
    if (tasks > 0) '$tasks task${tasks == 1 ? '' : 's'}',
  ].join(' and ');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Delete “${list.name}”?'),
      content: Text(
        what.isEmpty
            ? 'The list is empty.'
            : 'This also deletes its $what. This can’t be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await store.deleteList(list.id);
  return true;
}
