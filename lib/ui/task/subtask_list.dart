import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/task_logic.dart';
import '../store_scope.dart';
import '../theme.dart';
import '../widgets/check_circle.dart';
import '../widgets/copy_text.dart';
import '../widgets/pickers.dart';
import '../widgets/reminder_permission.dart';
import '../widgets/task_tile.dart';
import 'task_detail_screen.dart';
import 'task_fields_card.dart';
import '../widgets/keep_place.dart';

/// Asks for a date / time and saves it. A new time gets an on-time
/// reminder; no date, none.
Future<void> changeDue(BuildContext context, TaskItem task) async {
  final store = StoreScope.read(context);
  final c = await pickDue(context, due: task.due, minutes: task.dueMinutes);
  if (c == null) return;
  final reminder = c.due == null
      ? null
      : (c.minutes != null && task.dueMinutes == null && task.reminder == null)
      ? 0
      : task.reminder;
  await store.updateTask(
    task.copyWith(due: c.due, dueMinutes: c.minutes, reminder: reminder),
  );
  if (reminder != null && task.reminder == null && context.mounted) {
    await ensureReminderPermission(context);
  }
}

/// A task's subtasks: tick, tap the words to rename right there, hold and
/// drag to reorder, ⋯ for date, reminder, priority, "make it a task" and
/// delete, › opens the subtask's own page (notes, details, its own
/// subtasks…). [compact] is the smaller version inside a task row.
class SubtaskList extends StatelessWidget {
  const SubtaskList({super.key, required this.parentId, this.compact = false});

  final int parentId;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    // Ticked subtasks leave once their check has popped; they're in
    // Trash › Finished.
    final subs = [
      for (final s in store.index.childrenOf(parentId))
        if (visibleDone(s, store.now)) s,
    ];
    if (subs.isEmpty) return const SizedBox.shrink();
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      padding: EdgeInsets.zero,
      proxyDecorator: (child, _, anim) => Material(
        elevation: 6 * anim.value,
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        child: child,
      ),
      onReorderItem: (from, to) {
        final ids = [for (final s in subs) s.id];
        ids.insert(to, ids.removeAt(from));
        store.reorderSubtasks(parentId, ids);
      },
      children: [
        for (final (i, s) in subs.indexed)
          ReorderableDelayedDragStartListener(
            key: ValueKey('sub-${s.id}'),
            index: i,
            child: SubtaskRow(task: s, compact: compact),
          ),
      ],
    );
  }
}

class SubtaskRow extends StatefulWidget {
  const SubtaskRow({super.key, required this.task, this.compact = false});

  final TaskItem task;
  final bool compact;

  @override
  State<SubtaskRow> createState() => _SubtaskRowState();
}

class _SubtaskRowState extends State<SubtaskRow> {
  TextEditingController? _edit;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
  }

  @override
  void dispose() {
    _edit?.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _startEdit() {
    setState(() {
      _edit = TextEditingController(text: widget.task.title)
        ..selection = TextSelection.collapsed(offset: widget.task.title.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _save() {
    final c = _edit;
    if (c == null) return;
    final title = c.text.trim();
    final store = StoreScope.read(context);
    final t = store.index.task(widget.task.id);
    if (t != null && title.isNotEmpty && title != t.title) {
      store.updateTask(t.copyWith(title: title));
    }
    setState(() => _edit = null);
    c.dispose();
  }

  void _open() =>
      Navigator.of(context).push(TaskDetailScreen.route(widget.task.id));

  Future<void> _menu() async {
    final store = StoreScope.read(context);
    final t = store.index.task(widget.task.id);
    if (t == null) return;
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                t.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final (id, icon, label) in [
              ('rename', Icons.edit_outlined, 'Edit text'),
              (
                'open',
                Icons.open_in_new_rounded,
                'Open (notes, details, subtasks)',
              ),
              ('copy', Icons.copy_rounded, 'Copy text'),
              ('due', Icons.calendar_today_rounded, 'Date and time'),
              ('reminder', Icons.notifications_none_rounded, 'Reminder'),
              ('priority', Icons.flag_outlined, 'Priority'),
              ('top', Icons.north_west_rounded, 'Make it a task of its own'),
              ('delete', Icons.delete_outline_rounded, 'Delete'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(context, id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'open':
        _open();
      case 'copy':
        await copyText(
          context,
          taskAsText(StoreScope.read(context).index, t),
          what: 'the subtask',
        );
      case 'rename':
        _startEdit();
      case 'due':
        await changeDue(context, t);
      case 'reminder':
        final c = await pickReminders(
          context,
          current: t.reminders,
          timed: t.dueMinutes != null,
        );
        if (c != null) {
          await store.updateTask(store.index.task(t.id)!.withReminders(c));
          if (c.isNotEmpty && mounted) {
            await ensureReminderPermission(context);
          }
        }
      case 'priority':
        final p = await pickPriority(context, t.priority);
        if (p != null) {
          await store.updateTask(store.index.task(t.id)!.copyWith(priority: p));
        }
      case 'top':
        await store.makeTopLevel(t.id);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(content: Text('“${t.title}” is a task of its own now')),
            );
        }
      case 'delete':
        await deleteWithUndo(context, t.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final task = store.index.task(widget.task.id) ?? widget.task;
    final scheme = Theme.of(context).colorScheme;
    final compact = widget.compact;
    final (done, total) = store.index.progress(task.id);
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final now = store.now;
    final overdue = !task.isDone && bucketFor(task, now) == Bucket.overdue;
    final small = TextStyle(fontSize: 12, color: scheme.onSurfaceVariant);

    final chips = <Widget>[
      if (task.due != null)
        Text(
          [
            relativeDay(task.due!, now),
            if (task.dueMinutes != null)
              formatMinutes(task.dueMinutes!, use24h: use24h),
          ].join(' · '),
          style: small.copyWith(
            color: overdue ? overdueColor(context) : scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      if (task.reminder != null && !task.isDone)
        Icon(
          Icons.notifications_none_rounded,
          size: 13,
          color: scheme.onSurfaceVariant,
        ),
      if (priorityColor(task.priority.index, scheme) case final c?)
        Icon(Icons.flag_rounded, size: 13, color: c),
      for (final k in store.fieldKinds(task.id))
        Icon(fieldIcon(k), size: 13, color: scheme.onSurfaceVariant),
      if (task.note.trim().isNotEmpty)
        Icon(
          Icons.sticky_note_2_outlined,
          size: 13,
          color: scheme.onSurfaceVariant,
        ),
      if (total > 0) Text('↳ $done/$total', style: small),
    ];

    final titleStyle = TextStyle(
      fontSize: compact ? 14 : 15,
      color: task.isDone
          ? scheme.onSurfaceVariant.withValues(alpha: 0.7)
          : scheme.onSurface,
      decoration: task.isDone ? TextDecoration.lineThrough : null,
      decorationColor: scheme.onSurfaceVariant,
    );

    var reached = false;
    return Dismissible(
      key: ValueKey('subrow-${task.id}'),
      direction: DismissDirection.endToStart,
      dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
      onUpdate: (d) {
        if (d.reached && !d.previousReached) HapticFeedback.mediumImpact();
        reached = d.progress >= swipeThreshold;
      },
      confirmDismiss: (_) async => reached,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: overdueColor(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      onDismissed: (_) => deleteWithUndo(context, task.id),
      child: Row(
        children: [
          CheckCircle(
            done: task.isDone,
            square: true,
            size: compact ? 20 : 22,
            onTap: () => store.toggleDone(task.id),
            onSettled: store.refresh,
          ),
          Expanded(
            child: _edit != null
                ? TextField(
                    controller: _edit,
                    focusNode: _focus,
                    style: titleStyle,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _focus.unfocus(),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  )
                : Semantics(
                    button: true,
                    hint: 'Tap to open',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // Renaming is in the ⋯ menu: a tap was too easy to
                      // set off by accident.
                      onTap: _open,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 8 : 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(task.title, style: titleStyle),
                            if (chips.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 8,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: chips,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          IconButton(
            tooltip: 'More',
            visualDensity: VisualDensity.compact,
            onPressed: _menu,
            icon: Icon(
              Icons.more_horiz_rounded,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ),
          IconButton(
            tooltip: 'Open',
            visualDensity: VisualDensity.compact,
            onPressed: _open,
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Add subtask" field: Enter adds one and stays ready for the next.
class AddSubtaskField extends StatefulWidget {
  const AddSubtaskField({
    super.key,
    required this.parentId,
    this.compact = false,
  });

  final int parentId;
  final bool compact;

  @override
  State<AddSubtaskField> createState() => _AddSubtaskFieldState();
}

class _AddSubtaskFieldState extends State<AddSubtaskField> {
  final _c = TextEditingController();
  final _focus = FocusNode();

  late final List<Draft> _drafts = [
    Draft.of(context, 'subtask.${widget.parentId}', _c),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _drafts; // brings back unsent text
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final title = _c.text.trim();
    if (title.isEmpty) return;
    for (final d in _drafts) {
      d.sent();
    }
    _c.clear();
    await StoreScope.read(context)
        .addTask(title: title, parentId: widget.parentId);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: widget.compact ? 40 : 44,
          height: widget.compact ? 40 : 44,
          child: Icon(Icons.add_rounded, size: 22, color: scheme.primary),
        ),
        Expanded(
          child: TextField(
            controller: _c,
            focusNode: _focus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _add(),
            style: TextStyle(fontSize: widget.compact ? 14 : 15),
            decoration: InputDecoration(
              isDense: widget.compact,
              hintText: 'Add subtask',
              hintStyle: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
