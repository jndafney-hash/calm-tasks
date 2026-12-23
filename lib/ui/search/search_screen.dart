import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/models.dart';
import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../settings/test_run_screen.dart';
import '../../core/notes.dart';
import '../notes/notes_screen.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../tags/tags_screen.dart';
import '../task/task_detail_screen.dart';
import '../widgets/task_tile.dart';

/// Search tasks (titles, notes, details, subtasks) and Notes. Empty: your #tags;
/// "#gym": tags starting that way.
///
/// "#changelog" (or "#change", "#changes") first: only the Test Run
/// changelog. Plain searches list matching changes last.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = ''});

  /// Typed in at the start (e.g. "#changelog ").
  final String initial;

  static Route<void> route({String initial = ''}) =>
      MaterialPageRoute(builder: (_) => SearchScreen(initial: initial));

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late var _query = widget.initial;
  late final _field = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final results = store.index.search(
      _query,
      extra: store.tasksWithFieldMatching(_query),
    );
    final notes = _query.trim().isEmpty
        ? const <ProjectNote>[]
        : store.allNotes.where((n) => n.matches(_query)).toList();
    final changeQ = changelogQuery(_query);
    final changes = _query.trim().length < 2 || _query.trim().startsWith('#')
        ? const <TestCase>[]
        : searchChanges(TestRun.of(store).cases, _query);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          key: const ValueKey('search-field'),
          controller: _field,
          autofocus: widget.initial.isNotEmpty,
          textInputAction: TextInputAction.search,
          onChanged: (q) => setState(() => _query = q),
          style: Theme.of(context).textTheme.titleMedium,
          decoration: const InputDecoration(
            hintText: 'Search, #tag, or #changelog',
          ),
        ),
      ),
      body: changeQ != null
          ? ChangeMatches(
              changes: searchChanges(TestRun.of(store).cases, changeQ),
              empty: changeQ.trim().isEmpty,
            )
          : _query.trim().isEmpty
          ? _TagCloud(tags: store.tags)
          : _query.trim().startsWith('#')
          ? _TagMatches(query: _query.trim().substring(1))
          : results.isEmpty && notes.isEmpty && changes.isEmpty
          ? Center(
              child: Text(
                'Nothing found',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount:
                  results.length +
                  (notes.isEmpty ? 0 : notes.length + 1) +
                  (changes.isEmpty ? 0 : 1) +
                  1,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final before =
                    results.length + (notes.isEmpty ? 0 : notes.length + 1);
                // Then a few changelog entries, then the Test Run link.
                if (i == before && changes.isNotEmpty) {
                  return _ChangesPreview(
                    changes: changes,
                    onAll: () {
                      final q = '#changelog ${_query.trim()}';
                      _field.text = q;
                      setState(() => _query = q);
                    },
                  );
                }
                if (i >= before) {
                  return const TestRunLink(page: 'Search');
                }
                if (i >= results.length) {
                  final j = i - results.length;
                  if (j == 0) {
                    return Padding(
                      padding: EdgeInsets.only(
                        top: results.isEmpty ? 0 : 12,
                        left: 8,
                      ),
                      child: Text(
                        'NOTES',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    );
                  }
                  return NoteCard(note: notes[j - 1], compact: true);
                }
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

/// A few changelog matches under a plain search, with "See all".
class _ChangesPreview extends StatelessWidget {
  const _ChangesPreview({required this.changes, required this.onAll});
  final List<TestCase> changes;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, left: 8),
          child: Row(
            children: [
              Text('CHANGELOG', style: Theme.of(context).textTheme.titleSmall),
              const Spacer(),
              TextButton(
                key: const ValueKey('changes-all'),
                onPressed: onAll,
                child: Text('See all ${changes.length}'),
              ),
            ],
          ),
        ),
        for (final c in changes.take(3)) ChangeTile(change: c),
      ],
    );
  }
}

/// "#changelog …": changes grouped by build, newest first.
class ChangeMatches extends StatelessWidget {
  const ChangeMatches({super.key, required this.changes, this.empty = false});
  final List<TestCase> changes;

  /// Nothing typed after #changelog yet.
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (changes.isEmpty) {
      return Center(
        child: Text(
          'No changes match',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }
    final rows = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
        child: Text(
          empty
              ? 'Every change, newest build first. Type words or a build '
                    'number to narrow it.'
              : '${changes.length} '
                    '${changes.length == 1 ? 'change' : 'changes'}',
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      ),
    ];
    int? last;
    for (final c in changes) {
      if (c.build != last) {
        last = c.build;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 2),
            child: Text('BUILD ${c.build}', style: text.titleSmall),
          ),
        );
      }
      rows.add(ChangeTile(change: c));
    }
    rows.add(const TestRunLink(page: 'Search · Changelog'));
    return ListView(padding: const EdgeInsets.all(16), children: rows);
  }
}

/// One change: its title, area and why; opens it in Test Run.
class ChangeTile extends StatelessWidget {
  const ChangeTile({super.key, required this.change});
  final TestCase change;

  @override
  Widget build(BuildContext context) {
    final c = change;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('change-${c.id}'),
      child: ListTile(
        leading: Icon(Icons.auto_awesome_rounded, color: scheme.primary),
        title: Text(c.title),
        subtitle: Text(
          [
            'Build ${c.build} · ${c.area}',
            if (c.why.trim().isNotEmpty) c.why.trim(),
          ].join('\n'),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () =>
            Navigator.of(context)
                .push(TestRunScreen.route(tab: 2, focus: c.id)),
      ),
    );
  }
}
