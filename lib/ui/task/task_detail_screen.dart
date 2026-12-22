import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../theme.dart';
import '../widgets/check_circle.dart';
import '../widgets/pickers.dart';
import '../widgets/reminder_permission.dart';
import '../widgets/task_tile.dart';
import 'task_fields_card.dart';
import '../../core/tags.dart';
import '../tags/tag_text.dart';

/// One task: title, when / list / priority, subtasks (each opens its own
/// page, to any depth) and a note. Edits save as you type.
class TaskDetailScreen extends StatefulWidget {
  const TaskDetailScreen({super.key, required this.taskId});

  final int taskId;

  static Route<void> route(int taskId) =>
      MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: taskId));

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _title = TagTextController();
  final _note = TagTextController();
  final _newSub = TextEditingController();
  final _newSubFocus = FocusNode();
  Timer? _debounce;
  var _ready = false;
  late TaskStore _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = StoreScope.read(context);
    if (!_ready) {
      final t = _store.index.task(widget.taskId);
      if (t != null) {
        _title.text = t.title;
        _note.text = t.note;
      }
      _ready = true;
    }
  }

  @override
  void dispose() {
    _flush();
    _title.dispose();
    _note.dispose();
    _newSub.dispose();
    _newSubFocus.dispose();
    super.dispose();
  }

  TaskItem? get _task => _store.index.task(widget.taskId);

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _flush);
  }

  void _flush() {
    _debounce?.cancel();
    _debounce = null;
    final t = _task;
    if (t == null) return;
    final title = _title.text.trim();
    final note = _note.text;
    if ((title.isEmpty || title == t.title) && note == t.note) return;
    _store.updateTask(
      t.copyWith(title: title.isEmpty ? t.title : title, note: note),
    );
  }

  Future<void> _addSubtask() async {
    final title = _newSub.text.trim();
    if (title.isEmpty) return;
    _newSub.clear();
    await _store.addTask(title: title, parentId: widget.taskId);
    _newSubFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final task = index.task(widget.taskId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    if (task == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'This task was deleted.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final path = index.listPath(task.listId);
    final ancestors = index.ancestorsOf(task.id);
    final subs = index.childrenOf(task.id);
    final (done, total) = index.progress(task.id);
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final list = index.list(task.listId);
    final dueLabel = task.due == null
        ? 'No date'
        : [
            relativeDay(task.due!, store.now),
            if (task.dueMinutes != null)
              formatMinutes(task.dueMinutes!, use24h: use24h),
          ].join(' · ');

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text.rich(
          TextSpan(
            children: [
              if (path.isEmpty)
                const TextSpan(text: 'Inbox')
              else
                for (final (i, l) in path.indexed) ...[
                  if (i > 0) const TextSpan(text: '  ›  '),
                  TextSpan(
                    text: l.name,
                    style: i == path.length - 1
                        ? TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                          )
                        : null,
                  ),
                ],
            ],
          ),
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (v) async {
              if (v == 'delete') {
                final nav = Navigator.of(context);
                _debounce?.cancel();
                await deleteWithUndo(context, task.id);
                if (nav.mounted) nav.pop();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline_rounded),
                  title: Text('Delete task'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          if (ancestors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Part of ',
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  for (final a in ancestors) ...[
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      onPressed: () =>
                          Navigator.of(context)
                              .push(TaskDetailScreen.route(a.id)),
                      child: Text(a.title, overflow: TextOverflow.ellipsis),
                    ),
                    if (a != ancestors.last)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: scheme.onSurfaceVariant,
                      ),
                  ],
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CheckCircle(
                done: task.isDone,
                size: 28,
                onTap: () => store.toggleDone(task.id),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: TextField(
                    controller: _title,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => _scheduleSave(),
                    onEditingComplete: _flush,
                    style: text.headlineMedium?.copyWith(
                      height: 1.2,
                      decoration: task.isDone
                          ? TextDecoration.lineThrough
                          : null,
                      color: task.isDone ? scheme.onSurfaceVariant : null,
                    ),
                    decoration: const InputDecoration(hintText: 'Task name'),
                  ),
                ),
              ),
            ],
          ),
          TagSuggestions(
            controller: _title,
            padding: const EdgeInsets.fromLTRB(52, 4, 8, 0),
          ),
          if (tagsIn('${task.title}\n${task.note}') case final tags
              when tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in tags) TagChip(tag: t)],
              ),
            ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PropertyPill(
                  icon: Icons.calendar_today_rounded,
                  label: dueLabel,
                  onTap: () async {
                    final c = await pickDue(
                      context,
                      due: task.due,
                      minutes: task.dueMinutes,
                    );
                    if (c != null) {
                      // A new time gets an on-time reminder; no date, none.
                      final reminder = c.due == null
                          ? null
                          : (c.minutes != null &&
                                task.dueMinutes == null &&
                                task.reminder == null)
                          ? 0
                          : task.reminder;
                      await store.updateTask(
                        task.copyWith(
                          due: c.due,
                          dueMinutes: c.minutes,
                          reminder: reminder,
                        ),
                      );
                      if (reminder != null &&
                          task.reminder == null &&
                          context.mounted) {
                        await ensureReminderPermission(context);
                      }
                    }
                  },
                ),
                if (task.due != null && !task.isDone)
                  PropertyPill(
                    icon: task.reminder == null
                        ? Icons.notifications_none_rounded
                        : Icons.notifications_active_rounded,
                    label: task.reminder == null
                        ? 'Remind me'
                        : reminderLabel(
                            task.reminder,
                            timed: task.dueMinutes != null,
                          ),
                    onTap: () async {
                      final c = await pickReminder(
                        context,
                        current: task.reminder,
                        timed: task.dueMinutes != null,
                      );
                      if (c == null) return;
                      final fresh = store.index.task(task.id) ?? task;
                      await store.updateTask(
                        fresh.copyWith(reminder: c.minutes),
                      );
                      if (c.minutes != null && context.mounted) {
                        await ensureReminderPermission(context);
                      }
                    },
                  ),
                if (task.parentId == null)
                  PropertyPill(
                    icon: Icons.circle,
                    color: list == null ? null : Color(list.color),
                    label: list?.name ?? 'Inbox',
                    onTap: () async {
                      final c = await pickList(context, current: task.listId);
                      if (c != null) {
                        await store.updateTask(task.copyWith(listId: c.listId));
                      }
                    },
                  ),
                PropertyPill(
                  icon: task.priority == Priority.none
                      ? Icons.outlined_flag_rounded
                      : Icons.flag_rounded,
                  color: priorityColor(task.priority.index, scheme),
                  label: task.priority == Priority.none
                      ? 'Priority'
                      : '${task.priority.name[0].toUpperCase()}${task.priority.name.substring(1)}',
                  onTap: () async {
                    final p = await pickPriority(context, task.priority);
                    if (p != null) {
                      await store.updateTask(task.copyWith(priority: p));
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      children: [
                        Text('Subtasks', style: text.titleMedium),
                        const Spacer(),
                        if (total > 0)
                          Text(
                            '$done of $total',
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (total > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: done / total),
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            color: doneColor(context),
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ),
                  for (final s in subs) _SubtaskRow(task: s),
                  Row(
                    children: [
                      const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(Icons.add_rounded, size: 22),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _newSub,
                          focusNode: _newSubFocus,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _addSubtask(),
                          decoration: InputDecoration(
                            hintText: 'Add subtask',
                            hintStyle: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          TaskFieldsCard(taskId: task.id),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Notes', style: text.titleMedium),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _note,
                    maxLines: null,
                    minLines: 3,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => _scheduleSave(),
                    style: text.bodyMedium?.copyWith(height: 1.55),
                    decoration: InputDecoration(
                      hintText: 'Add details, links, ideas… #tags too',
                      hintStyle: TextStyle(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  TagSuggestions(controller: _note),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Created ${relativeDay(task.createdAt, store.now).toLowerCase()}'
              '${task.completedAt == null ? '' : ' · done ${relativeDay(task.completedAt!, store.now).toLowerCase()}'}',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubtaskRow extends StatelessWidget {
  const _SubtaskRow({required this.task});

  final TaskItem task;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (done, total) = store.index.progress(task.id);
    final hasNote = task.note.trim().isNotEmpty;
    return Dismissible(
      key: ValueKey('sub-${task.id}'),
      direction: DismissDirection.endToStart,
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
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () =>
            Navigator.of(context).push(TaskDetailScreen.route(task.id)),
        child: Row(
          children: [
            CheckCircle(
              done: task.isDone,
              square: true,
              size: 22,
              onTap: () => store.toggleDone(task.id),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  task.title,
                  style: TextStyle(
                    fontSize: 15,
                    color: task.isDone
                        ? scheme.onSurfaceVariant.withValues(alpha: 0.7)
                        : scheme.onSurface,
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                    decorationColor: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (hasNote)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(
                  Icons.sticky_note_2_outlined,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (total > 0)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  '$done/$total',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}
