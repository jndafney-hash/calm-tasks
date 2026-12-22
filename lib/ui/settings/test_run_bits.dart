import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../habits/habit_detail_screen.dart';
import '../notes/note_editor_screen.dart';
import '../plants/plants_screen.dart';
import '../tools/packages_screen.dart';
import '../tools/shopping_screen.dart';
import '../task/task_detail_screen.dart';

/// The route that shows where an idea came from (`task:12`, `note:4`,
/// `habit:3`, `log:9`, `plant:<id>`…), or null (typed in Test Run, or
/// gone since).
Route<void>? sourceRoute(TaskStore store, String key) {
  final i = key.indexOf(':');
  if (i < 0) return null;
  final kind = key.substring(0, i), id = key.substring(i + 1);
  final n = int.tryParse(id);
  switch (kind) {
    case 'task':
      return n != null && store.index.task(n) != null
          ? TaskDetailScreen.route(n)
          : null;
    case 'note':
      return n != null && store.allNotes.any((x) => x.id == n)
          ? NoteEditorScreen.route(n)
          : null;
    case 'habit':
      return n != null && store.habits.habits.any((h) => h.id == n)
          ? HabitDetailScreen.route(n)
          : null;
    case 'log':
      final e = store.allEntries.where((e) => e.id == n).firstOrNull;
      return e == null ? null : HabitDetailScreen.route(e.habitId);
    case 'plant':
      return PlantDetailScreen.route(id);
    case 'shopping':
      return ShoppingScreen.route();
    case 'package':
      return PackagesScreen.route();
  }
  return null;
}

/// "From: Appointment ›": opens the source when there is one.
class SourceLink extends StatelessWidget {
  const SourceLink({
    super.key,
    required this.store,
    required this.ideaKey,
    required this.label,
  });

  final TaskStore store;
  final String ideaKey;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final route = sourceRoute(store, ideaKey);
    final style = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);
    if (route == null) return Text('From: $label', style: style);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => Navigator.of(context).push(route),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('From: ', style: style),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: scheme.primary,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

/// "#2" (or "Set order"): tap to pick its queue number.
class QueueChip extends StatelessWidget {
  const QueueChip({super.key, required this.run, required this.id});

  final TestRun run;
  final String id;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = run.queue[id];
    return Tooltip(
      message: 'Queue order',
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => pickQueue(context, run, id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: n == null
                ? scheme.surfaceContainerHigh
                : scheme.primaryContainer,
          ),
          child: Text(
            n == null ? 'Set order' : '#$n',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: n == null
                  ? scheme.onSurfaceVariant
                  : scheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> pickQueue(BuildContext context, TestRun run, String id) async {
  final now = run.queue[id];
  final used = run.queue.values.toList();
  final next = used.isEmpty ? 1 : used.reduce((a, b) => a > b ? a : b) + 1;
  final r = await showDialog<int>(
    context: context,
    builder: (_) => _QueueDialog(now: now, next: next),
  );
  if (r == null || r < 0) return;
  await run.setQueue(id, r == 0 ? null : r);
}

class _QueueDialog extends StatefulWidget {
  const _QueueDialog({required this.now, required this.next});
  final int? now;
  final int next;

  @override
  State<_QueueDialog> createState() => _QueueDialogState();
}

class _QueueDialogState extends State<_QueueDialog> {
  late final _text = TextEditingController(
    text: '${widget.now ?? widget.next}',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set() => Navigator.pop(context, int.tryParse(_text.text.trim()) ?? -1);

  @override
  Widget build(BuildContext context) {
    final next = widget.next;
    return AlertDialog(
      title: const Text('Queue order'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('1 is first. Sort by Queue order to see them in line.'),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              prefixText: '#',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _set(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final q in {1, 2, 3, next})
                ActionChip(
                  label: Text(q == next && q > 3 ? 'Last (#$q)' : '#$q'),
                  onPressed: () => Navigator.pop(context, q),
                ),
            ],
          ),
        ],
      ),
      actions: [
        if (widget.now != null)
          TextButton(
            onPressed: () => Navigator.pop(context, 0),
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _set, child: const Text('Set')),
      ],
    );
  }
}

/// The sort menu at the top of Test Run.
class SortButton extends StatelessWidget {
  const SortButton({super.key, required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) => PopupMenuButton<TestRunSort>(
    tooltip: 'Sort',
    icon: const Icon(Icons.sort_rounded),
    initialValue: run.sort,
    onSelected: run.setSort,
    itemBuilder: (_) => [
      for (final v in TestRunSort.values)
        CheckedPopupMenuItem(
          value: v,
          checked: run.sort == v,
          child: Text(v.label),
        ),
    ],
  );
}
