import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'when_picker.dart';
import '../theme.dart';
import 'check_circle.dart';

/// The answer of [pickList]: `listId` null = Inbox; [appointment] =
/// make it an appointment (the caller moves it to the Appointments list).
class ListChoice {
  const ListChoice(
    this.listId, {
    this.appointment = false,
    this.also = const [],
  });
  final int? listId;
  final bool appointment;

  /// More places a copy goes to ("Several places", build 157). null = Inbox.
  final List<int?> also;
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

/// Where an entry goes, as three pages you swipe between: Lists (Inbox and
/// to-do lists), Projects (hobbies, projects, goals; nested parts folded)
/// and Appointment. Opens on the page the entry is on now.
///
/// [several]: opens ticking places (Copy to…); [also] are places already
/// ticked as extra copies.
Future<ListChoice?> pickList(
  BuildContext context, {
  int? current,
  bool several = false,
  List<int?> also = const [],
  bool keepCurrent = true,
}) => showModalBottomSheet<ListChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _ListPicker(
    current: current,
    several: several,
    also: also,
    keepCurrent: keepCurrent,
  ),
);

/// The page of the picker an entry is on: 0 lists, 1 projects, 2 appointment.
int pickerPageOf(TaskStore store, int? listId) {
  if (listId == null) return 0;
  if ('$listId' == store.pref('appt_list')) return 2;
  final path = store.index.listPath(listId);
  if (path.isEmpty) return 0;
  return listGroupOf(store, path.first) == ListGroup.lists ? 0 : 1;
}

class _ListPicker extends StatefulWidget {
  const _ListPicker({
    this.current,
    this.several = false,
    this.also = const [],
    this.keepCurrent = true,
  });
  final int? current;
  final bool several;
  final List<int?> also;

  /// In several mode, start with the current place ticked.
  final bool keepCurrent;

  @override
  State<_ListPicker> createState() => _ListPickerState();
}

class _ListPickerState extends State<_ListPicker> {
  late final int _start = pickerPageOf(
    StoreScope.read(context),
    widget.current,
  );
  late final _pages = PageController(initialPage: _start);
  late int _page = _start;

  /// Ticking several places: the task stays (or goes) to the first and a
  /// copy goes to each other one.
  late var _several = widget.several || widget.also.isNotEmpty;
  late final List<int?> _chosen = [
    if (widget.keepCurrent) widget.current,
    for (final a in widget.also)
      if (!(widget.keepCurrent && a == widget.current)) a,
  ];

  void _toggle(int? id) => setState(
    () => _chosen.contains(id) ? _chosen.remove(id) : _chosen.add(id),
  );

  void _done() {
    if (_chosen.isEmpty) return;
    Navigator.pop(
      context,
      ListChoice(_chosen.first, also: _chosen.skip(1).toList()),
    );
  }

  /// Unfolded project rows (the current one's parents start open).
  late final Set<int> _open = {
    for (final l in StoreScope.read(context).index.listPath(widget.current))
      l.id,
  };

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) => _pages.animateToPage(
    i,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    const tabs = [
      ('Lists', Icons.checklist_rounded, Color(0xFF4A7FC1)),
      ('Projects', Icons.rocket_launch_outlined, Color(0xFF4E8F5B)),
      ('Appointment', Icons.event_rounded, Color(0xFFE07B5F)),
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                // Arrows step between the three pages (swiping works too).
                _StepArrow(
                  key: const ValueKey('picker-prev'),
                  icon: Icons.chevron_left_rounded,
                  tooltip: 'Previous',
                  onTap: _page == 0 ? null : () => _go(_page - 1),
                ),
                for (final (i, (label, icon, color)) in tabs.indexed)
                  Expanded(
                    flex: i == 2 ? 13 : 10,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _TabPill(
                        label: label,
                        icon: icon,
                        color: color,
                        on: _page == i,
                        onTap: () => _go(i),
                      ),
                    ),
                  ),
                _StepArrow(
                  key: const ValueKey('picker-next'),
                  icon: Icons.chevron_right_rounded,
                  tooltip: 'Next',
                  onTap: _page == tabs.length - 1 ? null : () => _go(_page + 1),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _several ? 'Tick every place it goes' : 'Tap where it goes',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                FilterChip(
                  key: const ValueKey('picker-several'),
                  avatar: const Icon(Icons.library_add_rounded, size: 18),
                  label: const Text('Several places'),
                  selected: _several,
                  showCheckmark: false,
                  onSelected: (v) => setState(() {
                    _several = v;
                    if (!v) {
                      _chosen
                        ..clear()
                        ..add(widget.current);
                    }
                  }),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                _listsPage(store, scheme),
                _projectsPage(store, scheme),
                _appointmentPage(scheme),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: !_several
                ? const SizedBox(width: double.infinity)
                : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: FilledButton.icon(
                        key: const ValueKey('picker-several-done'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: _chosen.isEmpty ? null : _done,
                        icon: const Icon(Icons.check_rounded),
                        label: Text(
                          _chosen.length == 1
                              ? 'Save to 1 place'
                              : 'Save to ${_chosen.length} places',
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    String name,
    Color color,
    int? id, {
    double indent = 0,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    if (_several) {
      final ticked = _chosen.contains(id);
      return ListTile(
        key: ValueKey('pick-place-${id ?? 'inbox'}'),
        contentPadding: EdgeInsets.only(left: 24 + indent, right: 12),
        leading: ListDot(color, size: 12),
        title: Text(
          name,
          style: TextStyle(fontWeight: ticked ? FontWeight.w700 : null),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?trailing,
            Checkbox(value: ticked, onChanged: (_) => _toggle(id)),
          ],
        ),
        onTap: () => _toggle(id),
      );
    }
    final on = widget.current == id;
    return ListTile(
      contentPadding: EdgeInsets.only(left: 24 + indent, right: 12),
      leading: ListDot(color, size: 12),
      title: Text(
        name,
        style: TextStyle(fontWeight: on ? FontWeight.w700 : null),
      ),
      trailing:
          trailing ??
          (on ? Icon(Icons.check_rounded, color: scheme.primary) : null),
      onTap: () => Navigator.pop(context, ListChoice(id)),
    );
  }

  Widget _listsPage(TaskStore store, ColorScheme scheme) {
    final appt = store.pref('appt_list');
    final rows = <Widget>[_row('Inbox', scheme.outline, null)];
    var inLists = false;
    for (final (l, depth) in store.index.listTree(sections: true)) {
      if (depth == 0) {
        inLists = listGroupOf(store, l) == ListGroup.lists && '${l.id}' != appt;
      }
      if (inLists) {
        rows.add(_row(l.name, Color(l.color), l.id, indent: depth * 22.0));
      }
    }
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: rows);
  }

  Widget _projectsPage(TaskStore store, ColorScheme scheme) {
    final index = store.index;
    final tops = [
      for (final l in index.subLists(null))
        if (!l.archived && listGroupOf(store, l) != ListGroup.lists) l,
    ];
    List<Widget> tree(TaskList l, int depth) {
      final kids = [
        for (final k in index.subLists(l.id))
          if (!k.archived) k,
      ];
      final open = _open.contains(l.id);
      return [
        _row(
          l.name,
          Color(l.color),
          l.id,
          indent: depth * 22.0,
          trailing: kids.isEmpty
              ? (!_several && widget.current == l.id
                    ? Icon(Icons.check_rounded, color: scheme.primary)
                    : null)
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_several && widget.current == l.id)
                      Icon(Icons.check_rounded, color: scheme.primary),
                    IconButton(
                      tooltip: open ? 'Fold ${l.name}' : 'Open ${l.name}',
                      onPressed: () => setState(
                        () => open ? _open.remove(l.id) : _open.add(l.id),
                      ),
                      icon: AnimatedRotation(
                        turns: open ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(Icons.expand_more_rounded),
                      ),
                    ),
                  ],
                ),
        ),
        if (open)
          for (final k in kids) ...tree(k, depth + 1),
      ];
    }

    final groups = [ListGroup.hobbies, ListGroup.projects, ListGroup.goals];
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final g in groups)
          if (tops.where((l) => listGroupOf(store, l) == g) case final ls
              when ls.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 2),
              child: Row(
                children: [
                  Icon(g.icon, size: 18, color: g.color),
                  const SizedBox(width: 8),
                  Text(
                    g.label,
                    style: TextStyle(
                      color: g.color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            for (final l in ls) ...tree(l, 0),
          ],
        if (tops.isEmpty)
          Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              'No projects, hobbies or goals yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }

  Widget _appointmentPage(ColorScheme scheme) {
    const coral = Color(0xFFE07B5F);
    final already = _start == 2;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: coral.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.event_rounded, color: coral, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            already ? 'This is an appointment' : 'Make it an appointment',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'It moves to Appointments and the calendar, with a day and '
            'time. Add where it is under Details.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          if (!already)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: coral,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              onPressed: () => Navigator.pop(
                context,
                const ListChoice(null, appointment: true),
              ),
              icon: const Icon(Icons.event_available_rounded),
              label: const Text('Make it an appointment'),
            ),
        ],
      ),
    );
  }
}

class _StepArrow extends StatelessWidget {
  const _StepArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 30,
    child: IconButton(
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(icon, size: 24),
    ),
  );
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.icon,
    required this.color,
    required this.on,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: ShapeDecoration(
        color: on ? color : color.withValues(alpha: 0.10),
        shape: const StadiumBorder(),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: on ? Colors.white : color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: on ? Colors.white : color,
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
    this.arrow = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final VoidCallback? onClear;

  /// Shows ▾: tap to pick something else.
  final bool arrow;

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
                if (arrow)
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: Icon(Icons.expand_more_rounded, size: 18, color: fg),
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

/// "Copied to Clay Project and Garden" after copying to several places.
void showCopiedTo(BuildContext context, TaskStore store, List<int?> places) {
  final names = [
    for (final id in places) store.index.list(id)?.name ?? 'Inbox',
  ];
  final text = names.length <= 2
      ? names.join(' and ')
      : '${names.take(names.length - 1).join(', ')} and ${names.last}';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('Copied to $text')));
}
