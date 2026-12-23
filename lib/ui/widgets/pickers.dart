import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'when_picker.dart';
import '../theme.dart';
import 'check_circle.dart';

/// The answer of [pickList]: `listId` null = Inbox.
class ListChoice {
  const ListChoice(this.listId);
  final int? listId;
}

/// The answer of [pickDue]: `due` null = someday (no date).
class DueChoice {
  const DueChoice(this.due, this.minutes);
  final DateTime? due;
  final int? minutes;
}

/// The part of the app a list belongs to, by its top-level parent: plain
/// lists (with Inbox), projects, hobbies (folders) or goals.
enum ListGroup {
  lists('Lists', Icons.checklist_rounded, Color(0xFF4A7FC1)),
  projects('Projects', Icons.rocket_launch_outlined, Color(0xFF4E8F5B)),
  hobbies('Hobbies', Icons.palette_outlined, Color(0xFF7BAE5F)),
  goals('Goals', Icons.flag_rounded, Color(0xFF2F6B4A));

  const ListGroup(this.label, this.icon, this.color);
  final String label;
  final IconData icon;
  final Color color;
}

/// [ListGroup] of a top-level list.
ListGroup listGroupOf(TaskStore store, TaskList top) => top.isProject
    ? ListGroup.projects
    : top.isFolder
    ? (store.pref('goal.${top.id}') == '1'
          ? ListGroup.goals
          : ListGroup.hobbies)
    : ListGroup.lists;

/// Bottom sheet to move a task: tabs for Lists (with Inbox), Projects,
/// Hobbies and Goals, so a task doesn't land in a project by mistake.
/// Opens on the tab the task is in.
Future<ListChoice?> pickList(BuildContext context, {int? current}) =>
    showModalBottomSheet<ListChoice>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ListPicker(current: current),
    );

class _ListPicker extends StatefulWidget {
  const _ListPicker({this.current});
  final int? current;

  @override
  State<_ListPicker> createState() => _ListPickerState();
}

class _ListPickerState extends State<_ListPicker> {
  ListGroup? _group;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    // Every list, nested, under its top-level group.
    final byGroup = {for (final g in ListGroup.values) g: <(TaskList, int)>[]};
    ListGroup? currentGroup;
    var top = ListGroup.lists;
    for (final (l, depth) in store.index.listTree(sections: true)) {
      if (depth == 0) top = listGroupOf(store, l);
      byGroup[top]!.add((l, depth));
      if (l.id == widget.current) currentGroup = top;
    }
    final group = _group ?? currentGroup ?? ListGroup.lists;

    Widget row(String name, Color color, int depth, int? id) {
      final on = widget.current == id;
      return ListTile(
        contentPadding: EdgeInsets.only(left: 24.0 + depth * 22, right: 24),
        leading: ListDot(color, size: 12),
        title: Text(
          name,
          style: TextStyle(fontWeight: on ? FontWeight.w700 : null),
        ),
        trailing: on ? Icon(Icons.check_rounded, color: scheme.primary) : null,
        onTap: () => Navigator.pop(context, ListChoice(id)),
      );
    }

    final rows = byGroup[group]!;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SheetTitle('Move to'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              runSpacing: 8,
              children: [
                for (final g in ListGroup.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      shape: const StadiumBorder(),
                      showCheckmark: false,
                      avatar: Icon(
                        g.icon,
                        size: 18,
                        color: g == group ? Colors.white : g.color,
                      ),
                      label: Text(
                        g == ListGroup.lists
                            ? g.label
                            : '${g.label} · ${byGroup[g]!.length}',
                      ),
                      labelStyle: TextStyle(
                        color: g == group ? Colors.white : null,
                        fontWeight: FontWeight.w600,
                      ),
                      selectedColor: g.color,
                      backgroundColor: g.color.withValues(alpha: 0.10),
                      side: BorderSide(color: g.color.withValues(alpha: 0.3)),
                      selected: g == group,
                      onSelected: (_) => setState(() => _group = g),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (group == ListGroup.lists)
                  row('Inbox', scheme.outline, 0, null),
                for (final (l, depth) in rows)
                  row(l.name, Color(l.color), depth, l.id),
                if (rows.isEmpty && group != ListGroup.lists)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No ${group.label.toLowerCase()} yet.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet: quick dates, a calendar, and an optional time.
Future<DueChoice?> pickDue(
  BuildContext context, {
  DateTime? due,
  int? minutes,
}) {
  final now = StoreScope.read(context).now;
  final today = dayOf(now);
  return showModalBottomSheet<DueChoice>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _DueSheet(today: today, due: due, minutes: minutes),
  );
}

class _DueSheet extends StatefulWidget {
  const _DueSheet({required this.today, this.due, this.minutes});

  final DateTime today;
  final DateTime? due;
  final int? minutes;

  @override
  State<_DueSheet> createState() => _DueSheetState();
}

class _DueSheetState extends State<_DueSheet> {
  late DateTime? _due = widget.due;
  late int? _minutes = widget.minutes;

  void _done() =>
      Navigator.pop(context, DueChoice(_due, _due == null ? null : _minutes));

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetTitle('When?'),
              WhenPicker(
                day: _due,
                minutes: _due == null ? null : _minutes,
                allowNoDate: true,
                onDay: (d) => setState(() => _due = d),
                onMinutes: (m) => setState(() => _minutes = m),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                onPressed: _done,
                child: const Text(
                  'Done',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet of priorities.
Future<Priority?> pickPriority(BuildContext context, Priority current) =>
    showModalBottomSheet<Priority>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        const names = ['No priority', 'Low', 'Medium', 'High'];
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetTitle('Priority'),
              for (final p in Priority.values.reversed)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(
                    p == Priority.none
                        ? Icons.outlined_flag_rounded
                        : Icons.flag_rounded,
                    color: priorityColor(p.index, scheme) ?? scheme.outline,
                  ),
                  title: Text(names[p.index]),
                  trailing: p == current
                      ? Icon(Icons.check_rounded, color: scheme.primary)
                      : null,
                  onTap: () => Navigator.pop(context, p),
                ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );

/// Bottom sheet where any number of reminder times can be ticked.
/// Returns the chosen minutes-before (empty = none), or null if dismissed.
/// Untimed tasks remind counting from 9:00.
Future<List<int>?> pickReminders(
  BuildContext context, {
  required List<int> current,
  required bool timed,
}) => showModalBottomSheet<List<int>>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _RemindersSheet(current: current, timed: timed),
);

class _RemindersSheet extends StatefulWidget {
  const _RemindersSheet({required this.current, required this.timed});
  final List<int> current;
  final bool timed;

  @override
  State<_RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends State<_RemindersSheet> {
  late final Set<int> _on = {...widget.current};

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = normalizeReminders({...reminderChoices, ...widget.current})
        .reversed;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            _SheetTitle('Remind me'),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                widget.timed
                    ? 'Tick as many as you like.'
                    : 'Tick as many as you like. No time set, so they count '
                          'from 9:00 AM.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in options)
                    CheckboxListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _on.contains(m),
                      title: Text(reminderLabel(m, timed: widget.timed)),
                      onChanged: (v) => setState(
                        () => v == true ? _on.add(m) : _on.remove(m),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, const <int>[]),
                    child: const Text('No reminders'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, normalizeReminders(_on)),
                    child: Text(_on.isEmpty ? 'Done' : 'Set ${_on.length}'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

/// A rounded "pill" button used for task properties.
class PropertyPill extends StatelessWidget {
  const PropertyPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ?? scheme.onPrimaryContainer;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: EdgeInsets.only(left: 12, right: onClear == null ? 14 : 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (onClear != null)
                  IconButton(
                    tooltip: 'Clear',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    color: fg,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: onClear,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
