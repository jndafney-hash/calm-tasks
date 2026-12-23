import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../appointments/appointments.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';
import '../widgets/task_tile.dart';
import 'home_screen.dart';
import '../settings/test_run_link.dart';

/// Lists that belong to Projects or Appointments, not to Tasks.
Set<int> awayFromTasks(TaskStore store) {
  final index = store.index;
  final appts = appointmentListId(store);
  return {
    if (appts != null) ...index.listAndDescendants(appts),
    for (final l in index.lists)
      if (l.isFolder || l.isProject) ...index.listAndDescendants(l.id),
  };
}

/// The "All tasks / All projects / All appointments" screen for a Today
/// view ('tasks', 'projects', 'appointments').
Route<void> allRoute(String mode) => MaterialPageRoute(
  builder: (context) => Theme(
    data: modeShade(Theme.of(context), todayModeColor(mode)),
    child: switch (mode) {
      'projects' => const AllProjectsScreen(),
      'appointments' => const AllAppointmentsScreen(),
      _ => const AllTasksScreen(),
    },
  ),
);

Widget _heading(BuildContext context, String text, {int? count}) => Padding(
  padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
  child: Text(
    count == null ? text.toUpperCase() : '${text.toUpperCase()} · $count',
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    ),
  ),
);

/// Every open task (not appointments, not project tasks), by list, and
/// the done ones at the end.
class AllTasksScreen extends StatefulWidget {
  const AllTasksScreen({super.key});

  @override
  State<AllTasksScreen> createState() => _AllTasksScreenState();
}

class _AllTasksScreenState extends State<AllTasksScreen> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final away = awayFromTasks(store);
    final all = index.tasks
        .where(
          (t) =>
              t.parentId == null &&
              !away.contains(t.listId) &&
              !index.isArchived(t),
        )
        .toList();
    final open = all.where((t) => !t.isDone).toList();
    final done = all.where((t) => t.isDone).toList();
    final byList = <int?, List<TaskItem>>{};
    for (final t in open) {
      byList.putIfAbsent(t.listId, () => []).add(t);
    }
    int order(TaskItem a, TaskItem b) {
      final d = (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999));
      return d != 0 ? d : a.title.compareTo(b.title);
    }

    final listIds = byList.keys.toList()
      ..sort(
        (a, b) => (index.list(a)?.name ?? 'Inbox').compareTo(
          index.list(b)?.name ?? 'Inbox',
        ),
      );
    return Scaffold(
      appBar: AppBar(title: Text('All tasks · ${open.length}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (open.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('Nothing to do. Nice.')),
            ),
          for (final id in listIds) ...[
            _heading(
              context,
              index.list(id)?.name ?? 'Inbox',
              count: byList[id]!.length,
            ),
            for (final t in byList[id]!..sort(order))
              TaskTile(key: ValueKey(t.id), task: t, showList: false),
          ],
          if (done.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextButton.icon(
                onPressed: () => setState(() => _showDone = !_showDone),
                icon: Icon(
                  _showDone
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
                label: Text('Done · ${done.length}'),
              ),
            ),
          if (_showDone)
            for (final t in done.reversed)
              TaskTile(key: ValueKey(t.id), task: t),
          TestRunLink(page: 'All tasks'),
        ],
      ),
    );
  }
}

/// Every project, under its goal or hobby, finished and archived ones too.
class AllProjectsScreen extends StatelessWidget {
  const AllProjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final folders = [
      for (final l in index.lists)
        if (l.isFolder) l,
    ];
    final goals = folders.where((f) => isGoal(store, f.id)).toList();
    final hobbies = folders.where((f) => !isGoal(store, f.id)).toList();
    List<TaskList> projectsIn(int? parent) => [
      for (final l in index.lists)
        if (l.isProject && l.parentId == parent) l,
    ];
    final loose = projectsIn(null);
    final count = index.lists.where((l) => l.isProject).length;

    Widget project(TaskList p) {
      final (done, total) = index.listProgress(p.id);
      return ListTile(
        leading: MiniProgressRing(
          done: done,
          total: total,
          color: Color(p.color),
        ),
        title: Text(p.name),
        subtitle: Text(
          [
            total == 0 ? 'No tasks yet' : '$done of $total done',
            if (p.archived) 'archived',
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push(ProjectScreen.route(p.id)),
      );
    }

    Widget group(TaskList? f) {
      final ps = projectsIn(f?.id);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading(context, f?.name ?? 'No hobby', count: ps.length),
          BubbleCard(
            clipBehavior: Clip.antiAlias,
            child: ps.isEmpty
                ? ListTile(
                    title: Text(
                      'No projects yet',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    trailing: f == null
                        ? null
                        : TextButton(
                            onPressed: () => newProject(context, area: f),
                            child: const Text('Add one'),
                          ),
                  )
                : Column(children: [for (final p in ps) project(p)]),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('All projects · $count')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          if (hobbies.isNotEmpty) ...[
            _bigLabel(context, 'Hobbies', Icons.palette_outlined, hobbyColor),
            for (final h in hobbies) group(h),
          ],
          if (loose.isNotEmpty) group(null),
          if (goals.isNotEmpty) ...[
            _bigLabel(context, 'Goals', Icons.flag_rounded, goalColor),
            for (final g in goals) group(g),
          ],
          if (count == 0 && folders.isEmpty)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: Text('No projects yet')),
            ),
          TestRunLink(page: 'All projects'),
        ],
      ),
    );
  }

  Widget _bigLabel(
    BuildContext context,
    String text,
    IconData icon,
    Color color,
  ) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 8),
        Text(
          text,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: color, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// Every appointment, coming up first, then past ones by month.
class AllAppointmentsScreen extends StatelessWidget {
  const AllAppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final today = dayOf(store.now);
    final id = appointmentListId(store);
    final all = id == null
        ? const <TaskItem>[]
        : store.index.tasks
              .where((t) => t.listId == id && t.parentId == null)
              .toList();
    int order(TaskItem a, TaskItem b) {
      final d = (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999));
      return d != 0 ? d : (a.dueMinutes ?? -1).compareTo(b.dueMinutes ?? -1);
    }

    bool isPast(TaskItem t) =>
        t.isDone || (t.due != null && t.due!.isBefore(today));
    final coming = all.where((t) => !isPast(t)).toList()..sort(order);
    final past = all.where(isPast).toList()..sort((a, b) => order(b, a));

    Widget row(TaskItem t, {bool dim = false}) {
      final place = placeOf(store, t.id);
      final d = t.due;
      return ListTile(
        leading: SizedBox(
          width: 52,
          child: d == null
              ? const Icon(Icons.event_outlined)
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      monthShort(d).toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: dim ? scheme.onSurfaceVariant : scheme.primary,
                      ),
                    ),
                    Text(
                      '${d.day}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: dim ? scheme.onSurfaceVariant : null,
                      ),
                    ),
                  ],
                ),
        ),
        title: Text(
          t.title,
          style: dim ? TextStyle(color: scheme.onSurfaceVariant) : null,
        ),
        subtitle: Text(
          [
            if (d != null) weekdayShort(d),
            if (t.dueMinutes != null)
              formatMinutes(t.dueMinutes!, use24h: use24h)
            else
              'All day',
            ?place,
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.of(context).push(TaskDetailScreen.route(t.id)),
      );
    }

    final byMonth = <String, List<TaskItem>>{};
    for (final t in past) {
      final d = t.due;
      final k = d == null ? 'No date' : '${monthName(d)} ${d.year}';
      byMonth.putIfAbsent(k, () => []).add(t);
    }
    return Scaffold(
      appBar: AppBar(title: Text('All appointments · ${all.length}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: BigAddButton(
              color: todayModeColor('appointments'),
              icon: Icons.event_available_rounded,
              label: 'New appointment',
              onPressed: () => showAppointmentSheet(context),
            ),
          ),
          _heading(context, 'Coming up', count: coming.length),
          BubbleCard(
            clipBehavior: Clip.antiAlias,
            child: coming.isEmpty
                ? const ListTile(title: Text('Nothing coming up'))
                : Column(children: [for (final t in coming) row(t)]),
          ),
          for (final e in byMonth.entries) ...[
            _heading(context, e.key, count: e.value.length),
            BubbleCard(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [for (final t in e.value) row(t, dim: true)],
              ),
            ),
          ],
          TestRunLink(page: 'All appointments'),
        ],
      ),
    );
  }
}
