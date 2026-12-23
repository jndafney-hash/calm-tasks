import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/task_tile.dart';

enum TaskShow {
  open('Open'),
  today('Today'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  noDate('No date'),
  done('Done');

  const TaskShow(this.label);
  final String label;
}

enum TaskSort {
  due('Due date'),
  added('Newest'),
  az('A–Z'),
  priority('Priority');

  const TaskSort(this.label);
  final String label;
}

/// Tools › Tasks: every task in one place, with search, filters (when,
/// which list) and sort. Choices are kept (pref `alltasks.*`).
class AllTasksScreen extends StatefulWidget {
  const AllTasksScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const AllTasksScreen());

  @override
  State<AllTasksScreen> createState() => _AllTasksScreenState();
}

class _AllTasksScreenState extends State<AllTasksScreen> {
  late final _store = StoreScope.read(context);
  late TaskShow _show = TaskShow.values.firstWhere(
    (s) => s.name == _store.pref('alltasks.show'),
    orElse: () => TaskShow.open,
  );
  late TaskSort _sort = TaskSort.values.firstWhere(
    (s) => s.name == _store.pref('alltasks.sort'),
    orElse: () => TaskSort.due,
  );

  /// null = everywhere, 0 = Inbox, else a list / project id.
  int? _list;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final index = store.index;
    bool inList(TaskItem t) {
      if (_list == null) return true;
      if (_list == 0) return t.listId == null;
      final ids = index.listAndDescendants(_list!);
      return ids.contains(t.listId);
    }

    bool when(TaskItem t) => switch (_show) {
      TaskShow.open => !t.isDone,
      TaskShow.done => t.isDone,
      TaskShow.today => !t.isDone && t.due != null && t.due!.isBefore(tomorrow),
      TaskShow.upcoming =>
        !t.isDone && t.due != null && !t.due!.isBefore(tomorrow),
      TaskShow.overdue => !t.isDone && t.due != null && t.due!.isBefore(today),
      TaskShow.noDate => !t.isDone && t.due == null,
    };

    final q = _q.toLowerCase();
    final tasks = [
      for (final t in index.tasks)
        if (t.parentId == null &&
            !index.isArchived(t) &&
            when(t) &&
            inList(t) &&
            (q.isEmpty ||
                t.title.toLowerCase().contains(q) ||
                t.note.toLowerCase().contains(q)))
          t,
    ];
    int byDue(TaskItem a, TaskItem b) {
      if (a.due == null && b.due == null) return 0;
      if (a.due == null) return 1;
      if (b.due == null) return -1;
      return a.due!.compareTo(b.due!);
    }

    tasks.sort(switch (_sort) {
      TaskSort.due => byDue,
      TaskSort.added => (a, b) => b.createdAt.compareTo(a.createdAt),
      TaskSort.az => (a, b) => a.title.toLowerCase().compareTo(
        b.title.toLowerCase(),
      ),
      TaskSort.priority => (a, b) {
        final c = b.priority.index.compareTo(a.priority.index);
        return c != 0 ? c : byDue(a, b);
      },
    });
    final lists = index.lists
        .where((l) => !l.archived && !l.isFolder && !l.isSection)
        .toList();
    final listName = _list == null
        ? 'All lists'
        : _list == 0
        ? 'Inbox'
        : index.list(_list)?.name ?? 'All lists';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          PopupMenuButton<TaskSort>(
            key: const ValueKey('alltasks-sort'),
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (s) {
              setState(() => _sort = s);
              store.setPref('alltasks.sort', s.name);
            },
            itemBuilder: (_) => [
              for (final s in TaskSort.values)
                PopupMenuItem(
                  key: ValueKey('alltasks-sort-${s.name}'),
                  value: s,
                  child: Text(s.label),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('alltasks-add'),
        onPressed: () => newTask(
          context,
          listId: _list == null || _list == 0 ? null : _list,
        ),
        child: const Icon(Icons.add_rounded),
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('alltasks-search'),
                    decoration: const InputDecoration(
                      hintText: 'Search tasks',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in TaskShow.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              key: ValueKey('alltasks-show-${s.name}'),
                              shape: const StadiumBorder(),
                              showCheckmark: false,
                              label: Text(s.label),
                              selected: _show == s,
                              onSelected: (_) {
                                setState(() => _show = s);
                                store.setPref('alltasks.show', s.name);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      ActionChip(
                        key: const ValueKey('alltasks-list'),
                        shape: const StadiumBorder(),
                        avatar: const Icon(Icons.filter_list_rounded, size: 18),
                        label: Text(listName),
                        onPressed: () async {
                          final v = await showModalBottomSheet<int>(
                            context: context,
                            showDragHandle: true,
                            isScrollControlled: true,
                            builder: (c) => SafeArea(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: MediaQuery.sizeOf(c).height * 0.7,
                                ),
                                child: ListView(
                                  shrinkWrap: true,
                                  children: [
                                    ListTile(
                                      title: const Text('All lists'),
                                      onTap: () => Navigator.pop(c, -1),
                                    ),
                                    ListTile(
                                      leading: const Icon(Icons.inbox_rounded),
                                      title: const Text('Inbox'),
                                      onTap: () => Navigator.pop(c, 0),
                                    ),
                                    for (final l in lists)
                                      ListTile(
                                        key: ValueKey('alltasks-list-${l.id}'),
                                        leading: Icon(
                                          l.isProject
                                              ? Icons.work_rounded
                                              : Icons.list_rounded,
                                          color: Color(l.color),
                                        ),
                                        title: Text(l.name),
                                        onTap: () => Navigator.pop(c, l.id),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                          if (v != null) {
                            setState(() => _list = v < 0 ? null : v);
                          }
                        },
                      ),
                      const Spacer(),
                      Text(
                        '${tasks.length} · ${_sort.label}',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (tasks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Text(
                  'Nothing here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 100),
            sliver: SliverList.builder(
              itemCount: tasks.length,
              itemBuilder: (_, i) => TaskTile(task: tasks[i]),
            ),
          ),
        ],
      ),
    );
  }
}
