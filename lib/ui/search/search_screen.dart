import 'package:material_ui/material_ui.dart';

import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/task_tile.dart';

/// Search titles and notes, subtasks included.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SearchScreen());

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final results = store.index.search(
      _query,
      extra: store.tasksWithFieldMatching(_query),
    );
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (q) => setState(() => _query = q),
          style: Theme.of(context).textTheme.titleMedium,
          decoration: const InputDecoration(
            hintText: 'Search tasks, notes and details',
          ),
        ),
      ),
      body: _query.trim().isEmpty
          ? null
          : results.isEmpty
          ? Center(
              child: Text(
                'Nothing found',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final t = results[i];
                if (t.parentId == null) return TaskTile(task: t);
                final parent = store.index.task(t.parentId!);
                return Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.subdirectory_arrow_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                    title: Text(
                      t.title,
                      style: TextStyle(
                        decoration: t.isDone
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    subtitle: parent == null
                        ? null
                        : Text('in ${parent.title}'),
                    onTap: () =>
                        Navigator.of(context)
                            .push(TaskDetailScreen.route(t.id)),
                  ),
                );
              },
            ),
    );
  }
}
