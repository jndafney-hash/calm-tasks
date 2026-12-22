import 'package:material_ui/material_ui.dart';

import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../tags/tags_screen.dart';
import '../task/task_detail_screen.dart';
import '../widgets/task_tile.dart';

/// Search titles and notes, subtasks included. Empty: your #tags;
/// "#gym": tags starting that way.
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
          decoration: const InputDecoration(hintText: 'Search, or #tag'),
        ),
      ),
      body: _query.trim().isEmpty
          ? _TagCloud(tags: store.tags)
          : _query.trim().startsWith('#')
          ? _TagMatches(query: _query.trim().substring(1))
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

/// Your tags, when nothing is typed yet.
class _TagCloud extends StatelessWidget {
  const _TagCloud({required this.tags});

  final List<(String, int)> tags;

  @override
  Widget build(BuildContext context) {
    if (tags.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Text('TAGS', style: text.titleSmall),
            const Spacer(),
            TextButton(
              onPressed: () => Navigator.of(context).push(TagsScreen.route()),
              child: const Text('All tags'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (t, n) in tags.take(30)) TagChip(tag: t, count: n),
          ],
        ),
      ],
    );
  }
}

/// "#gy": the tags that start so; one exact match shows its things.
class _TagMatches extends StatelessWidget {
  const _TagMatches({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final q = query.toLowerCase();
    final tags = [
      for (final (t, n) in store.tags)
        if (t.startsWith(q)) (t, n),
    ];
    if (tags.isEmpty) {
      return Center(
        child: Text(
          q.isEmpty ? 'Type a tag' : 'No #$q yet',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final (t, n) in tags) TagChip(tag: t, count: n)],
        ),
        if (tags.any((x) => x.$1 == q)) ...[
          const SizedBox(height: 18),
          for (final t in store.tagged(q).tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TaskTile(task: t),
            ),
        ],
      ],
    );
  }
}
