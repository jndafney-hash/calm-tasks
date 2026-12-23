import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/task_fields.dart';
import '../../core/task_logic.dart';
import '../../data/project_extras.dart';
import '../projects/project_extras_ui.dart' show statusColor, flagTask;
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../task/task_fields_card.dart';
import '../../core/tags.dart';
import '../tags/tag_text.dart';
import '../task/subtask_list.dart';
import '../theme.dart';
import 'check_circle.dart';
import 'copy_text.dart';
import 'pickers.dart';
import 'bouncy.dart';
import 'bubble_card.dart';

/// A task card: tick box, title, and a quiet line of details (list,
/// subtasks, note, date/time, priority). Swipe left past halfway =
/// delete (with undo); there is no swipe to tick.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    this.showDate = true,
    this.showTime = true,
    this.showList = true,
    this.draggable = false,
  });

  final TaskItem task;

  /// Show the day as well as the time (off inside Today).
  final bool showDate;

  /// Off where the time is already shown beside the card.
  final bool showTime;

  /// Off inside a project, where the list is obvious.
  final bool showList;

  /// Hold and move to drag it into another section (project view). Hold
  /// without moving still opens the menu.
  final bool draggable;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final list = index.list(task.listId);
    final (done, total) = index.progress(task.id);
    final now = store.now;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final overdue = !task.isDone && bucketFor(task, now) == Bucket.overdue;

    String? when;
    if (task.due != null) {
      final day = relativeDay(task.due!, now);
      final time = task.dueMinutes == null
          ? null
          : formatMinutes(task.dueMinutes!, use24h: use24h);
      final isToday = daysBetween(now, task.due!) == 0;
      when = [if (showDate && !isToday) day, if (showTime) ?time].join(' · ');
      if (when.isEmpty) when = null;
    }
    final flag = taskFlag(store, task.id);
    final meta = <Widget>[
      if (flag != null && !task.isDone)
        _Meta(
          key: ValueKey('task-flag-${task.id}'),
          leading: Icon(Icons.circle, size: 9, color: statusColor(flag.$1)),
          label: [
            flag.$1 == ProjectStatus.red ? 'Blocked' : 'Waiting on me',
            if (flag.$2.isNotEmpty) flag.$2,
          ].join(': '),
        ),
      if (list != null && showList)
        _Meta(
          leading: ListDot(Color(list.color), size: 7),
          label: list.isSection
              ? '${index.list(list.parentId)?.name ?? ''} › ${list.name}'
              : list.name,
        ),
      for (final k in store.fieldKinds(task.id))
        Icon(
          fieldIcon(k),
          size: 14,
          color: scheme.onSurfaceVariant,
          semanticLabel: 'Has ${k.label.toLowerCase()}',
        ),
      if (store.filesForTask(task.id).isNotEmpty)
        Icon(
          Icons.attach_file_rounded,
          size: 14,
          color: scheme.onSurfaceVariant,
          semanticLabel: 'Has files',
        ),
      if (task.repeat != null)
        Icon(
          Icons.repeat_rounded,
          size: 14,
          color: scheme.onSurfaceVariant,
          semanticLabel: task.repeat!.label(due: task.due),
        ),
      if (task.reminder != null && !task.isDone)
        Icon(
          Icons.notifications_none_rounded,
          size: 14,
          color: scheme.onSurfaceVariant,
          semanticLabel: 'Has a reminder',
        ),
      if (total > 0) _SubsToggle(taskId: task.id, label: '$done/$total'),
      // Tags only in the note: show them here (the title colors its own).
      for (final t in tagsIn(
        task.note,
      ).where((t) => !tagsIn(task.title).contains(t)))
        Text(
          '#$t',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(store.tagColor(t)),
          ),
        ),
      if (task.note.trim().isNotEmpty)
        Icon(
          Icons.sticky_note_2_outlined,
          size: 14,
          color: scheme.onSurfaceVariant,
          semanticLabel: 'Has a note',
        ),
      if (when != null)
        Text(
          when,
          style: text.bodySmall?.copyWith(
            color: overdue ? overdueColor(context) : scheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      if (priorityColor(task.priority.index, scheme) case final c?)
        Icon(
          Icons.flag_rounded,
          size: 14,
          color: c,
          semanticLabel: '${task.priority.name} priority',
        ),
    ];

    final card = BubbleCard(
      tint: list == null ? null : Color(list.color),
      strength: 0.7,
      radius: 20,
      child: InkWell(
        onTap: () =>
            Navigator.of(context).push(TaskDetailScreen.route(task.id)),
        onLongPress: draggable ? null : () => taskCopyMenu(context, task),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckCircle(
                done: task.isDone,
                onTap: () => store.toggleDone(task.id),
                onSettled: store.refresh,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        style: text.bodyLarge!.copyWith(
                          fontWeight: FontWeight.w500,
                          color: task.isDone
                              ? scheme.onSurfaceVariant.withValues(alpha: 0.7)
                              : scheme.onSurface,
                          decoration: task.isDone
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          decorationColor: scheme.onSurfaceVariant,
                        ),
                        child: TagText(task.title),
                      ),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: meta,
                        ),
                      ],
                      ValueListenableBuilder(
                        valueListenable: openSubtasks,
                        builder: (context, open, _) =>
                            !open.contains(task.id) || task.isDone
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Column(
                                  children: [
                                    SubtaskList(
                                      parentId: task.id,
                                      compact: true,
                                    ),
                                    AddSubtaskField(
                                      parentId: task.id,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Swipe only deletes (ticking by swipe was removed: the user found it
    // too easy to trigger; tap the circle instead). It counts only when
    // dragged past halfway. Buzz at the point.
    var reached = false;
    return Dismissible(
      key: ValueKey('task-${task.id}'),
      direction: DismissDirection.endToStart,
      dismissThresholds: const {DismissDirection.endToStart: swipeThreshold},
      onUpdate: (d) {
        if (d.reached && !d.previousReached) HapticFeedback.mediumImpact();
        reached = d.progress >= swipeThreshold;
      },
      background: _SwipeBg(
        color: overdueColor(context),
        icon: Icons.delete_outline_rounded,
        alignment: Alignment.centerRight,
      ),
      confirmDismiss: (_) async => reached,
      onDismissed: (_) => deleteWithUndo(context, task.id),
      child: _popIfNew(
        task,
        StoreScope.of(context).now,
        Bouncy(
          child: draggable ? _DragTask(task: task, child: card) : card,
        ),
      ),
    );
  }
}

/// Long-press to lift [child] and drag it (data: the task id) onto a
/// section. Released without moving: the task menu instead.
class _DragTask extends StatefulWidget {
  const _DragTask({required this.task, required this.child});

  final TaskItem task;
  final Widget child;

  @override
  State<_DragTask> createState() => _DragTaskState();
}

class _DragTaskState extends State<_DragTask> {
  Offset? _down;
  var _moved = 0.0;

  void _ended() {
    if (_moved < 12 && mounted) taskCopyMenu(context, widget.task);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Listener(
      onPointerDown: (e) {
        _down = e.position;
        _moved = 0;
      },
      onPointerMove: (e) {
        final d = (e.position - (_down ?? e.position)).distance;
        if (d > _moved) _moved = d;
      },
      child: LongPressDraggable<int>(
        data: widget.task.id,
        hapticFeedbackOnStart: true,
        feedback: Transform.rotate(
          angle: -0.02,
          child: Transform.scale(
            scale: 1.04,
            child: Material(
              color: Colors.transparent,
              elevation: 10,
              shadowColor: Colors.black38,
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(width: box.maxWidth, child: widget.child),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: widget.child),
        onDraggableCanceled: (_, _) => _ended(),
        onDragEnd: (d) {
          if (!d.wasAccepted) return;
          _moved = 99;
        },
        child: widget.child,
      ),
    ),
  );
}

/// Hold a task: copy its name, or all of it (notes and subtasks too).
Future<void> taskCopyMenu(BuildContext context, TaskItem task) async {
  final store = StoreScope.read(context);
  final full = taskAsText(store.index, task);
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                task.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Copy name'),
              onTap: () => Navigator.pop(context, 'name'),
            ),
            if (full != task.title.trim())
              ListTile(
                leading: const Icon(Icons.content_copy_rounded),
                title: const Text('Copy with notes and subtasks'),
                onTap: () => Navigator.pop(context, 'all'),
              ),
            ListTile(
              key: const ValueKey('task-copy-to'),
              leading: const Icon(Icons.library_add_rounded),
              title: const Text('Copy to…'),
              subtitle: const Text('Another place, or several'),
              onTap: () => Navigator.pop(context, 'copyTo'),
            ),
            ListTile(
              key: const ValueKey('task-move-to'),
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('Move to…'),
              onTap: () => Navigator.pop(context, 'moveTo'),
            ),
            if (projectOfTask(store, task.id) != null)
              ListTile(
                key: const ValueKey('task-flag'),
                leading: Icon(
                  Icons.circle,
                  color: switch (taskFlag(store, task.id)?.$1) {
                    final s? => statusColor(s),
                    null => Theme.of(context).colorScheme.outline,
                  },
                ),
                title: const Text('Holding up the project?'),
                subtitle: const Text('Mark it yellow or red, with a note'),
                onTap: () => Navigator.pop(context, 'flag'),
              ),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Open'),
              onTap: () => Navigator.pop(context, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || pick == null) return;
  switch (pick) {
    case 'flag':
      await flagTask(context, task.id);
    case 'name':
      await copyText(context, task.title.trim(), what: 'the name');
    case 'all':
      await copyText(context, full, what: 'the task');
    case 'copyTo':
      final c = await pickList(
        context,
        current: task.listId,
        several: true,
        keepCurrent: false,
      );
      if (c == null || !context.mounted) return;
      final places = [c.listId, ...c.also];
      for (final id in places) {
        await store.copyTaskTo(task.id, id);
      }
      if (context.mounted) showCopiedTo(context, store, places);
    case 'moveTo':
      final c = await pickList(context, current: task.listId);
      if (c == null || c.appointment) return;
      await store.updateTask(
        (store.index.task(task.id) ?? task).copyWith(listId: c.listId),
      );
      for (final id in c.also) {
        await store.copyTaskTo(task.id, id);
      }
    case 'open':
      await Navigator.of(context).push(TaskDetailScreen.route(task.id));
    case 'delete':
      await deleteWithUndo(context, task.id);
  }
}

/// How far (of the row's width) a swipe must go to delete.
const swipeThreshold = 0.5;

/// A task made a moment ago pops into its list.
Widget _popIfNew(TaskItem task, DateTime now, Widget child) =>
    now.difference(task.createdAt).inMilliseconds.abs() < 2000
    ? PopIn(child: child)
    : child;

/// Deletes a task (and its subtasks) and offers Undo.
Future<void> deleteWithUndo(BuildContext context, int taskId) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final gone = await store.deleteTask(taskId);
  if (gone.isEmpty) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text(
          gone.length > 1
              ? 'Deleted “${gone.first.title}” and ${gone.length - 1} subtask${gone.length > 2 ? 's' : ''}'
              : 'Deleted “${gone.first.title}”',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.restore(gone),
        ),
      ),
    );
}

/// Task rows whose subtasks are showing (this run of the app only).
final openSubtasks = ValueNotifier<Set<int>>({});

/// "↳ 2/5 ⌄": shows or hides the subtasks inside the row.
class _SubsToggle extends StatelessWidget {
  const _SubsToggle({required this.taskId, required this.label});

  final int taskId;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder(
      valueListenable: openSubtasks,
      builder: (context, open, _) {
        final isOpen = open.contains(taskId);
        return Semantics(
          button: true,
          label: isOpen ? 'Hide subtasks' : 'Show subtasks',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => openSubtasks.value = isOpen
                ? ({...open}..remove(taskId))
                : {...open, taskId},
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.subdirectory_arrow_right_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({super.key, required this.leading, required this.label});

  final Widget leading;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      leading,
      const SizedBox(width: 5),
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}

class _SwipeBg extends StatelessWidget {
  const _SwipeBg({
    required this.color,
    required this.icon,
    required this.alignment,
  });

  final Color color;
  final IconData icon;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
    ),
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Icon(icon, color: Colors.white),
  );
}
