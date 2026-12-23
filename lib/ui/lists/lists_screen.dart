import 'package:material_ui/material_ui.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/models.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/search_button.dart';
import 'edit_list_sheet.dart';
import 'list_detail_screen.dart';
import 'reorder_lists_screen.dart';
import '../tags/tag_text.dart';
import '../tags/tags_screen.dart';
import 'archive.dart';
import '../widgets/bubble_card.dart';
import '../settings/test_run_link.dart';

/// Every list, nested under its parent, with open-task counts.
class ListsScreen extends StatelessWidget {
  const ListsScreen({super.key, this.page = false});

  /// Opened from Today's Lists button (has a back arrow), not a tab.
  final bool page;

  static Route<void> route() => MaterialPageRoute(
    builder: (_) => const Scaffold(body: ListsScreen(page: true)),
  );

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    // Projects get their own card; the tree shows lists and folders.
    final tree = index.listTree().where((e) => !e.$1.isProject).toList();
    final projects = index
        .listTree()
        .map((e) => e.$1)
        .where((l) => l.isProject)
        .toList();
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
                  if (page)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                  Expanded(child: Text('Lists', style: text.displaySmall)),
                  IconButton(
                    tooltip: 'Reorder lists',
                    onPressed: () =>
                        Navigator.of(context).push(ReorderListsScreen.route()),
                    icon: const Icon(Icons.swap_vert_rounded),
                  ),
                  const SearchButton(),
                  const SizedBox(width: 8),
                  const TrashButton(section: TrashSection.tasks, tonal: true),
                  const SizedBox(width: 8),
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
        if (StoreScope.of(context).tags case final tags when tags.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 4, 12, 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('TAGS', style: text.titleSmall),
                      const Spacer(),
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).push(TagsScreen.route()),
                        child: const Text('All tags'),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final (t, n) in tags.take(20))
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: TagChip(tag: t, count: n),
                          ),
                        TestRunLink(page: 'Lists'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (projects.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
            sliver: SliverToBoxAdapter(
              child: Text('PROJECTS', style: text.titleSmall),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            sliver: SliverToBoxAdapter(
              child: BubbleCard(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (final (i, p) in projects.indexed) ...[
                      if (i > 0) const Divider(indent: 60, endIndent: 16),
                      _ProjectRow(project: p),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            sliver: SliverToBoxAdapter(
              child: Text('LISTS', style: text.titleSmall),
            ),
          ),
        ],
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: BubbleCard(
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
                      icon: l.isFolder ? Icons.folder_rounded : null,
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
        if (index.archivedLists.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverToBoxAdapter(
              child: BubbleCard(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Icon(
                    Icons.inventory_2_outlined,
                    color: scheme.outline,
                  ),
                  title: const Text('Archived'),
                  subtitle: Text(
                    '${index.archivedLists.length} put away · out of Today '
                    'and the calendar',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.of(context).push(ArchivedScreen.route()),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 120),
          sliver: SliverToBoxAdapter(
            child: Text(
              'Long-press a list to edit it, add something inside it, or delete it. '
              'Tap ⇅ at the top to put your lists in order, '
              'and + to make a list, folder or project.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({required this.project});
  final TaskList project;

  @override
  Widget build(BuildContext context) {
    final index = StoreScope.of(context).index;
    final scheme = Theme.of(context).colorScheme;
    final (done, total) = index.listProgress(project.id);
    final path = index.listPath(project.parentId).map((l) => l.name);
    final sub = [
      if (path.isNotEmpty) path.join(' › '),
      total == 0 ? 'No tasks yet' : '$done of $total done',
    ].join('  ·  ');
    return InkWell(
      onTap: () => Navigator.of(context).push(ProjectScreen.route(project.id)),
      onLongPress: () => showListActions(context, project),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 16, 12),
        child: Row(
          children: [
            MiniProgressRing(
              done: done,
              total: total,
              color: Color(project.color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.outline),
          ],
        ),
      ),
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
              title: Text(
                list.isProject
                    ? 'Edit project'
                    : list.isFolder
                    ? 'Edit folder'
                    : 'Edit list',
              ),
              onTap: () {
                Navigator.pop(sheet);
                showEditList(context, list: list);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.create_new_folder_outlined),
              title: Text(
                list.isProject ? 'Add a list inside' : 'Add something inside',
              ),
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
