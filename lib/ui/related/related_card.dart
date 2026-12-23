import 'package:material_ui/material_ui.dart';

import '../../core/related.dart';
import '../../data/task_store.dart';
import '../appointments/appointments.dart';
import '../home/home_screen.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';

/// What an entry is, for the Related card.
enum RelatedKind {
  task('Task', Icons.check_circle_outline_rounded),
  appointment('Appointment', Icons.event_rounded),
  project('Project', Icons.rocket_launch_outlined);

  const RelatedKind(this.label, this.icon);
  final String label;
  final IconData icon;

  Color get color => switch (this) {
    RelatedKind.task => todayModeColor('tasks'),
    RelatedKind.appointment => appointmentColor,
    RelatedKind.project => todayModeColor('projects'),
  };
}

RelatedKind? kindOfRef(TaskStore store, String ref) {
  switch (parseRef(ref)) {
    case ('task', final id):
      final t = store.index.task(id);
      if (t == null) return null;
      if (t.listId == appointmentListId(store)) return RelatedKind.appointment;
      return RelatedKind.task;
    case ('list', final id):
      return store.index.list(id) == null ? null : RelatedKind.project;
  }
  return null;
}

String titleOfRef(TaskStore store, String ref) {
  final title = switch (parseRef(ref)) {
    ('task', final id) => store.index.task(id)?.title,
    ('list', final id) => store.index.list(id)?.name,
    _ => null,
  };
  return (title == null || title.trim().isEmpty) ? 'Untitled' : title.trim();
}

void openRef(BuildContext context, String ref) {
  final nav = Navigator.of(context);
  switch (parseRef(ref)) {
    case ('task', final id):
      nav.push(TaskDetailScreen.route(id));
    case ('list', final id):
      nav.push(ProjectScreen.route(id));
  }
}

/// At the bottom of a task, appointment or project: what's linked to it
/// (tap to open), and two buttons that make the other kinds, linked.
class RelatedCard extends StatelessWidget {
  const RelatedCard({super.key, required this.ref});

  /// This entry (`task:12`, `list:4`).
  final String ref;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final me = kindOfRef(store, ref);
    if (me == null) return const SizedBox.shrink();
    final related = store.relatedOf(ref);
    final day = switch (parseRef(ref)) {
      ('task', final id) => store.index.task(id)?.due,
      _ => null,
    };
    Future<void> add(RelatedKind k) => switch (k) {
      RelatedKind.task => newTask(
        context,
        relatedTo: ref,
        listId: me == RelatedKind.project ? parseRef(ref)!.$2 : null,
      ),
      RelatedKind.appointment => newTask(
        context,
        relatedTo: ref,
        appointment: true,
        day: day,
      ),
      RelatedKind.project => newProject(context, relatedTo: ref),
    };
    return BubbleCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.link_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Text('Related', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            if (related.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Make a ${me == RelatedKind.task
                      ? 'project or appointment'
                      : me == RelatedKind.appointment
                      ? 'task or project'
                      : 'task or appointment'} '
                  'from here and they stay linked both ways.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (final r in related)
              if (kindOfRef(store, r) case final k?)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: k.color.withValues(alpha: 0.16),
                    child: Icon(k.icon, size: 18, color: k.color),
                  ),
                  title: Text(
                    titleOfRef(store, r),
                    style: const TextStyle(
                      decoration: TextDecoration.underline,
                    ),
                  ),
                  subtitle: Text(k.label),
                  onTap: () => openRef(context, r),
                  trailing: IconButton(
                    tooltip: 'Unlink',
                    icon: const Icon(Icons.link_off_rounded, size: 20),
                    onPressed: () => store.unlink(ref, r),
                  ),
                ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final (i, k)
                    in RelatedKind.values.where((k) => k != me).indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.color.withValues(alpha: 0.16),
                        foregroundColor: k.color,
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => add(k),
                      icon: const Icon(Icons.add_rounded),
                      label: Text('Add ${k.label.toLowerCase()}'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
