import 'package:material_ui/material_ui.dart';

import '../projects/vibe_panel.dart' show ShippedSummary;

import '../settings/test_run_link.dart';

import '../habits/goal_checkins.dart';

import '../../core/dates.dart';
import '../../core/journal.dart';
import '../../core/models.dart';
import '../../data/journal.dart';
import '../../data/task_store.dart';
import '../appointments/appointments.dart';
import '../habits/habit_widgets.dart';
import '../store_scope.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';

/// Which part of the calendar a task belongs to.
enum DayKind { tasks, appointments, projects }

/// Sorts tasks into Tasks / Appointments / Projects (projects = anything
/// in a project or hobby folder).
DayKind Function(TaskItem) dayKinds(TaskStore store) {
  final index = store.index;
  final inProj = <int>{
    for (final l in index.lists)
      if (l.isFolder || l.isProject) ...index.listAndDescendants(l.id),
  };
  return (t) => isAppointment(store, t)
      ? DayKind.appointments
      : t.listId != null && inProj.contains(t.listId)
      ? DayKind.projects
      : DayKind.tasks;
}

Color dayKindColor(DayKind k) => todayModeColor(k.name);

String dayKindLabel(DayKind k) => switch (k) {
  DayKind.tasks => 'Tasks',
  DayKind.appointments => 'Appointments',
  DayKind.projects => 'Projects',
};

/// Makes [day]'s summary from what happened (your mood and note kept).
DayEntry buildDayEntry(BuildContext context, DateTime day) {
  final store = StoreScope.read(context);
  final kind = dayKinds(store);
  return JournalStore.of(store).build(
    day,
    isAppointment: (t) => kind(t) == DayKind.appointments,
    inProject: (t) => kind(t) == DayKind.projects,
    firstWeekday: firstWeekdayOf(context),
  );
}

/// Once a day: saves the summaries of the last week's days that don't
/// have one yet, and refreshes today's. The journal fills itself.
Future<void> catchUpJournal(BuildContext context) async {
  final store = StoreScope.read(context);
  final journal = JournalStore.of(store);
  final today = dayOf(store.now);
  for (var i = 7; i >= 0; i--) {
    final d = today.subtract(Duration(days: i));
    if (i > 0 && journal.entry(d) != null) continue;
    if (!context.mounted) return;
    final e = buildDayEntry(context, d);
    if (!e.isEmpty || journal.entry(d) != null) await journal.save(e);
  }
}

const _moods = ['🤩', '😄', '🙂', '😐', '😔', '😴'];

/// A cute summary of one day: what got done, by section, with your mood
/// and a few words. Saved to the journal.
class DaySummaryScreen extends StatefulWidget {
  const DaySummaryScreen({super.key, required this.day});
  final DateTime day;

  static Route<void> route(DateTime day) =>
      MaterialPageRoute(builder: (_) => DaySummaryScreen(day: dayOf(day)));

  @override
  State<DaySummaryScreen> createState() => _DaySummaryScreenState();
}

class _DaySummaryScreenState extends State<DaySummaryScreen> {
  late DayEntry _e = buildDayEntry(context, widget.day);
  late final _note = TextEditingController(text: _e.note);
  late final JournalStore _journal = JournalStore.of(StoreScope.read(context));

  @override
  void initState() {
    super.initState();
    // Opening it saves the day to the journal.
    WidgetsBinding.instance.addPostFrameCallback((_) => _journal.save(_e));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _set({String? mood, String? note}) {
    setState(() => _e = _e.withYou(mood: mood, note: note));
    _journal.save(_e);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final d = widget.day;
    final e = _e;
    Widget section(DayKind k, IconData icon, List<String> items) {
      if (items.isEmpty) return const SizedBox.shrink();
      final c = dayKindColor(k);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: BubbleCard(
          tint: c,
          strength: 0.5,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: c),
                    const SizedBox(width: 6),
                    Text(
                      '${dayKindLabel(k).toUpperCase()} · ${items.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (final t in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          k == DayKind.appointments
                              ? Icons.event_available_rounded
                              : Icons.check_circle_rounded,
                          size: 16,
                          color: c,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(t)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Summary'),
        actions: [
          TextButton.icon(
            key: const ValueKey('open-journal'),
            onPressed: () => Navigator.of(context).push(JournalScreen.route()),
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Journal'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          // The day, big and friendly.
          BubbleCard(
            tint: scheme.primary,
            strength: 0.9,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${weekdayShort(d)}, ${monthShort(d)} ${d.day}, ${d.year}'
                        .toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(
                      letterSpacing: 1.1,
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dayHeadline(e),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (dayStats(e).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      dayStats(e),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                  if (e.habitsDue > 0) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: e.habitsDone.length / e.habitsDue),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) =>
                            LinearProgressIndicator(value: v, minHeight: 8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          section(DayKind.tasks, Icons.task_alt_rounded, e.tasksDone),
          section(DayKind.appointments, Icons.event_rounded, e.appointments),
          section(DayKind.projects, Icons.work_outline_rounded, e.projectsDone),
          GoalCheckInsSummary(day: d),
          ShippedSummary(day: d),
          if (e.habitsDone.isNotEmpty) ...[
            const SizedBox(height: 12),
            BubbleCard(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HABITS · ${e.habitsDone.length}/${e.habitsDue}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final h in e.habitsDone)
                          Chip(
                            shape: const StadiumBorder(),
                            avatar: const Icon(Icons.check_rounded, size: 16),
                            label: Text(h),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (e.tasksLeft > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
              child: Text(
                '${e.tasksLeft} still open, no rush.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 20),
          Text('How was it?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final m in _moods)
                AnimatedScale(
                  scale: e.mood == m ? 1.25 : 1,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: InkWell(
                    key: ValueKey('mood-$m'),
                    customBorder: const CircleBorder(),
                    onTap: () => _set(mood: e.mood == m ? '' : m),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: e.mood == m
                            ? scheme.primaryContainer
                            : Colors.transparent,
                      ),
                      child: Text(m, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('journal-note'),
            controller: _note,
            minLines: 3,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (v) => _set(note: v),
            decoration: const InputDecoration(
              labelText: 'A few words for your journal',
              hintText: 'Best part of the day…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          TestRunLink(page: 'Calendar · Summary'),
        ],
      ),
    );
  }
}

/// Every day's summary, newest first, like a journal.
class JournalScreen extends StatelessWidget {
  const JournalScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const JournalScreen());

  @override
  Widget build(BuildContext context) {
    final journal = JournalStore.of(StoreScope.of(context));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Journal')),
      body: ListenableBuilder(
        listenable: journal,
        builder: (context, _) {
          final all = journal.entries;
          if (all.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Your daily summaries collect here. Open Summary on any '
                  'day in the Calendar to start.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            );
          }
          String? month;
          final children = <Widget>[];
          for (final e in all) {
            final m = '${monthShort(e.day)} ${e.day.year}';
            if (m != month) {
              month = m;
              children.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                  child: Text(
                    m.toUpperCase(),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              );
            }
            children.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: BubbleCard(
                  child: InkWell(
                    onTap: () =>
                        Navigator.of(context)
                            .push(DaySummaryScreen.route(e.day)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 44,
                            child: Column(
                              children: [
                                Text(
                                  weekdayShort(e.day).toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  '${e.day.day}',
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${e.mood.isEmpty ? '' : '${e.mood} '}${dayHeadline(e)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (dayStats(e).isNotEmpty)
                                  Text(
                                    dayStats(e),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                if (e.note.trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '“${e.note.trim()}”',
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              ...children,
              TestRunLink(page: 'Calendar · Journal'),
            ],
          );
        },
      ),
    );
  }
}

/// Calendar's day list in three parts: Tasks, Appointments, Projects.
List<Widget> sectionedTaskSlivers(
  BuildContext context,
  List<TaskItem> tasks,
  Widget Function(List<TaskItem>) list,
) {
  final kind = dayKinds(StoreScope.of(context));
  final out = <Widget>[];
  for (final k in DayKind.values) {
    final l = [
      for (final t in tasks)
        if (kind(t) == k) t,
    ];
    if (l.isEmpty) continue;
    out.add(
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dayKindColor(k),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${dayKindLabel(k).toUpperCase()} · ${l.length}',
                key: ValueKey('cal-section-${k.name}'),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: dayKindColor(k),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    out.add(list(l));
  }
  return out;
}
