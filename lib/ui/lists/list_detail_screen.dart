import 'package:material_ui/material_ui.dart';

import '../task/task_detail_screen.dart';

import '../../core/models.dart';
import '../store_scope.dart';
import '../widgets/task_tile.dart';
import '../projects/project_screen.dart';
import 'edit_list_sheet.dart';
import 'lists_screen.dart';
import 'archive.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';

/// One list: its own tasks, then each sub-list's tasks under a header.
/// `listId` null = Inbox.
class ListDetailScreen extends StatefulWidget with PlaceId {
  @override
  String get placeId => 'list.${listId ?? 'inbox'}';

  const ListDetailScreen({super.key, required this.listId});

  final int? listId;

  static Route<void> route(int? listId) =>
      MaterialPageRoute(builder: (_) => ListDetailScreen(listId: listId));

  @override
  State<ListDetailScreen> createState() => _ListDetailScreenState();
}

class _ListDetailScreenState extends State<ListDetailScreen> {
  var _showDone = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final list = index.list(widget.listId);
    if (widget.listId != null && list == null) {
      return Scaffold(appBar: AppBar());
    }
    final color = list == null ? scheme.outline : Color(list.color);
    final path = index.listPath(widget.listId);

    // This list, then every sub-list below it (depth first).
    final sections = <(TaskList?, int, List<TaskItem>)>[
      (
        list,
        0,
        index.tasksInList(widget.listId, store.now, showDone: _showDone),
      ),
    ];
    if (list != null) {
      void walk(int parent, int depth) {
        for (final sub in index.subLists(parent)) {
          sections.add((
            sub,
            depth,
            index.tasksInList(sub.id, store.now, showDone: _showDone),
          ));
          walk(sub.id, depth + 1);
        }
      }

      walk(list.id, 1);
    }
    final empty = sections.every((s) => s.$3.isEmpty) && sections.length == 1;

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add task',
        onPressed: () => newTask(context, listId: widget.listId, someday: true),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            actions: [
              IconButton(
                tooltip: _showDone ? 'Hide finished' : 'Show finished',
                icon: Icon(
                  _showDone
                      ? Icons.check_circle_rounded
                      : Icons.check_circle_outline_rounded,
                ),
                onPressed: () => setState(() => _showDone = !_showDone),
              ),
              if (list != null)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (v) async {
                    switch (v) {
                      case 'edit':
                        await showEditList(context, list: list);
                      case 'sub':
                        await showEditList(context, parentId: list.id);
                      case 'archive':
                        await toggleArchive(context, list);
                      case 'delete':
                        final nav = Navigator.of(context);
                        if (await confirmDeleteList(context, list)) nav.pop();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit list'),
                    ),
                    const PopupMenuItem(
                      value: 'sub',
                      child: Text('Add a sub-list'),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(
                        list.archived
                            ? 'Bring back from archive'
                            : 'Archive list',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete list'),
                    ),
                  ],
                ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (path.length > 1)
                    Text(
                      path
                          .take(path.length - 1)
                          .map((l) => l.name)
                          .join('  ›  '),
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  Row(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          list?.name ?? 'Inbox',
                          style: text.displaySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (empty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 120),
                  child: Text(
                    'No tasks here yet.',
                    style: text.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else
            for (final (sub, depth, tasks) in sections) ...[
              if (sub != null && sub.id != widget.listId)
                SliverToBoxAdapter(
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                      sub.isProject
                          ? ProjectScreen.route(sub.id)
                          : sub.isSection
                          ? ProjectScreen.route(sub.parentId!)
                          : ListDetailScreen.route(sub.id),
                    ),
                    onLongPress: () => showListActions(context, sub),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24.0 + (depth - 1) * 16,
                        22,
                        20,
                        10,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: Color(sub.color),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(sub.name.toUpperCase(), style: text.titleSmall),
                          const Spacer(),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.separated(
                  itemCount: tasks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) =>
                      TaskTile(key: ValueKey(tasks[i].id), task: tasks[i]),
                ),
              ),
            ],
          TestRunLink.sliver('Lists'),
          const SliverToBoxAdapter(child: SizedBox(height: 72)),
        ],
      ),
    );
  }
}
