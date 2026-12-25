import 'package:material_ui/material_ui.dart';

import '../home/home_screen.dart' show newProject;
import '../projects/project_extras_ui.dart' show StatusPill;
import '../projects/project_screen.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';

/// Tools › Projects: every project, searchable, with progress and status.
class AllProjectsScreen extends StatefulWidget {
  const AllProjectsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const AllProjectsScreen());

  @override
  State<AllProjectsScreen> createState() => _AllProjectsScreenState();
}

class _AllProjectsScreenState extends State<AllProjectsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final q = _q.toLowerCase();
    final projects = [
      for (final l in store.index.lists)
        if (l.isProject &&
            !l.archived &&
            (q.isEmpty || l.name.toLowerCase().contains(q)))
          l,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: const Text('Projects')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('allprojects-add'),
        onPressed: () => newProject(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New project'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          TextField(
            key: const ValueKey('allprojects-search'),
            decoration: const InputDecoration(
              hintText: 'Search projects',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 10),
          if (projects.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'No projects yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          for (final p in projects)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BubbleCard(
                tint: Color(p.color),
                strength: 0.6,
                child: InkWell(
                  key: ValueKey('allprojects-${p.id}'),
                  borderRadius: BorderRadius.circular(22),
                  onTap: () =>
                      Navigator.of(context).push(ProjectScreen.route(p.id)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Builder(
                      builder: (context) {
                        final s = store.index.summaryOf(p, store.now);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 12,
                                  color: Color(p.color),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    p.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                // Build 357: none on Vibe Code apps.
                                if (VibeSync.of(store).repoOf(p.id) == null)
                                  StatusPill(listId: p.id),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: s.progress,
                                minHeight: 7,
                                color: Color(p.color),
                                backgroundColor: Color(p.color)
                                    .withValues(alpha: 0.15),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                '${s.open} open · ${s.done} done',
                                if (s.overdue > 0) '${s.overdue} overdue',
                                if (s.next != null) 'next: ${s.next!.title}',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
