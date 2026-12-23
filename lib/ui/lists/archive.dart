import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/models.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import 'list_detail_screen.dart';
import '../widgets/bubble_card.dart';

/// Archives [list] (with Undo) or brings it back.
Future<void> toggleArchive(BuildContext context, TaskList list) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final on = !list.archived;
  await store.setArchived(list.id, on);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text(
          on
              ? '“${list.name}” archived · find it under Lists › Archived'
              : '“${list.name}” is back',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.setArchived(list.id, !on),
        ),
      ),
    );
}

/// Lists › Archived: projects and lists put away, to open or bring back.
class ArchivedScreen extends StatelessWidget {
  const ArchivedScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const ArchivedScreen());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final lists = index.archivedLists;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived')),
      body: lists.isEmpty
          ? Center(
              child: Text(
                'Nothing archived',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                BubbleCard(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, l) in lists.indexed) ...[
                        if (i > 0) const Divider(indent: 60, endIndent: 16),
                        ListTile(
                          leading: Icon(
                            l.isProject
                                ? Icons.work_outline_rounded
                                : l.isFolder
                                ? Icons.folder_rounded
                                : Icons.checklist_rounded,
                            color: Color(l.color),
                          ),
                          title: Text(l.name),
                          subtitle: Text(() {
                            final (done, total) = index.listProgress(l.id);
                            return total == 0
                                ? 'No tasks'
                                : '$done of $total done';
                          }()),
                          onTap: () => Navigator.of(context).push(
                            l.isProject
                                ? ProjectScreen.route(l.id)
                                : ListDetailScreen.route(l.id),
                          ),
                          trailing: TextButton(
                            onPressed: () => toggleArchive(context, l),
                            child: const Text('Bring back'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                  child: Text(
                    'Archived projects keep everything (tasks, notes, files) '
                    'but stay out of Today, the calendar, the widgets and '
                    'reminders.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                TestRunLink(page: 'Lists · Archived'),
              ],
            ),
    );
  }
}
