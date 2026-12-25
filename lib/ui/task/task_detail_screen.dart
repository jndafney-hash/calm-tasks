import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../theme.dart';
import '../widgets/check_circle.dart';
import '../widgets/pickers.dart';
import '../widgets/big_add_button.dart';
import '../appointments/appointments.dart';
import '../widgets/reminder_permission.dart';
import '../widgets/task_tile.dart';
import 'subtask_list.dart';
import 'task_fields_card.dart';
import '../../core/smart_add.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../widgets/repeat_picker.dart';
import '../widgets/file_tile.dart';
import '../../core/focus.dart';
import '../focus/focus_screen.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';
import '../places/saved_places.dart';
import '../../core/task_fields.dart';
import '../../core/related.dart';
import '../related/related_card.dart';
import '../voice.dart';

/// One task: title, when / list / priority, subtasks (renamed in place,
/// dragged to reorder, each opens its own page, to any depth) and a note. Edits save as you type.
class TaskDetailScreen extends StatefulWidget with PlaceId {
  @override
  String get placeId => 'task.$taskId';

  const TaskDetailScreen({super.key, required this.taskId, this.isNew = false});

  final int taskId;

  /// Just made by [newTask]: the name is focused, dates typed into it
  /// ("call mom tomorrow 6pm") are picked up when you leave, and a task
  /// left with no name, note or subtasks is dropped.
  final bool isNew;

  static Route<void> route(int taskId, {bool isNew = false}) =>
      MaterialPageRoute(
        builder: (_) => TaskDetailScreen(taskId: taskId, isNew: isNew),
      );

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final _title = TagTextController();
  final _note = TagTextController();
  Timer? _debounce;
  var _ready = false;
  late TaskStore _store;

  /// New tasks: dates / times / repeats typed into the name (smart add),
  /// shown under it; ✕ keeps the words as typed.
  SmartParse? _smart;
  var _smartOff = false;

  /// New tasks: kept only once Save is tapped. Leaving any other way
  /// keeps the words as a draft (pop-up next time, or the Drafts box).
  var _saved = false;
  List<Draft> _drafts = const [];

  void _parse() {
    if (!widget.isNew) return;
    final p = _smartOff ? null : smartParse(_title.text, _store.now);
    _smart = p != null && p.found ? p : null;
    _title.highlights = _smart?.spans ?? const [];
  }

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
      if (widget.isNew) {
        _drafts = [
          Draft.of(context, 'task.title', _title),
          Draft.of(context, 'task.note', _note),
        ];
      }
      _ready = true;
    }
  }

  @override
  void dispose() {
    if (widget.isNew) {
      _finishNew();
    } else {
      _flush();
    }
    for (final d in _drafts) {
      d.dispose();
    }
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  TaskItem? get _task => _store.index.task(widget.taskId);

  /// Leaving a new task: drop it if empty, else save it with what smart
  /// add finds in the name (dates, times, repeats), like quick add did.
  void _finishNew() {
    _debounce?.cancel();
    final t = _task;
    if (t == null) return;
    final title = _title.text.trim();
    final empty =
        title.isEmpty &&
        _note.text.trim().isEmpty &&
        _store.index.childrenOf(t.id).isEmpty;
    // Left without Save (and nothing hangs off it): not a task yet,
    // just a draft.
    if (empty || (!_saved && _store.index.childrenOf(t.id).isEmpty)) {
      _store.deleteTask(t.id, trash: false);
      return;
    }
    final p = _smartOff ? null : smartParse(title, _store.now);
    if (p == null || !p.found) {
      _flush();
      return;
    }
    final repeat = p.repeat ?? t.repeat;
    var due = p.due ?? t.due;
    if (repeat != null) due = repeat.firstOnOrAfter(due ?? _store.now);
    final minutes = p.minutes ?? t.dueMinutes;
    var next = t.copyWith(
      title: p.title.trim().isEmpty ? title : p.title.trim(),
      note: _note.text,
      due: due,
      dueMinutes: due == null ? null : minutes,
      repeat: repeat,
    );
    // A task with a time reminds you at that time (unless you set one).
    if (due != null && minutes != null && t.reminder == null) {
      next = next.copyWith(reminder: 0);
    }
    _store.updateTask(next);
  }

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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final task = index.task(widget.taskId);
    final scheme = Theme.of(context).colorScheme;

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

    // The page follows where the entry goes: task, project, appointment.
    final page = task.parentId == null ? pickerPageOf(store, task.listId) : 0;
    final shadeColor = switch (page) {
      1 => todayModeColor('projects'),
      2 => appointmentColor,
      _ => todayModeColor('tasks'),
    };
    return Theme(
      data: modeShade(Theme.of(context), shadeColor),
      child: Builder(
        builder: (context) => _page(context, task, page, shadeColor),
      ),
    );
  }

  Widget _page(BuildContext context, TaskItem task, int page, Color shade) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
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
    final kicker = task.parentId != null
        ? 'Subtask'
        : switch (page) {
            1 => 'Project task',
            2 => 'Appointment',
            _ => 'Task',
          };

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
          if (widget.isNew)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: FilledButton(
                key: const ValueKey('task-save'),
                onPressed: () {
                  _saved = true;
                  for (final d in _drafts) {
                    d.sent();
                  }
                  Navigator.of(context).pop();
                },
                child: const Text('Save'),
              ),
            ),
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
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  color: shade.withValues(alpha: 0.14),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  kicker.toUpperCase(),
                  style: TextStyle(
                    color: shade,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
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
                    onChanged: (_) {
                      if (widget.isNew) setState(_parse);
                      _scheduleSave();
                    },
                    onEditingComplete: _flush,
                    style: text.headlineMedium?.copyWith(
                      height: 1.2,
                      decoration: task.isDone
                          ? TextDecoration.lineThrough
                          : null,
                      color: task.isDone ? scheme.onSurfaceVariant : null,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.isNew
                          ? 'What needs doing? Try "pay rent friday 9am"'
                          : 'Task name',
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_smart case final p?)
            Padding(
              padding: const EdgeInsets.fromLTRB(52, 4, 0, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        if (p.title.isNotEmpty) '"${p.title}"',
                        ?(p.due == null
                            ? null
                            : relativeDay(p.due!, store.now)),
                        ?(p.minutes == null
                            ? null
                            : formatMinutes(p.minutes!, use24h: use24h)),
                        ?p.repeat?.label(due: p.due),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.primary),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Keep the words as typed',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _smartOff = true;
                      _parse();
                    }),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
          TagSuggestions(
            controller: _title,
            padding: const EdgeInsets.fromLTRB(52, 4, 8, 0),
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
                  onTap: () => changeDue(context, task),
                ),
                if (!task.isDone)
                  PropertyPill(
                    icon: Icons.timer_outlined,
                    color: scheme.primary,
                    label: () {
                      final m = store.focusOnTask(task.id);
                      return m == 0
                          ? 'Focus'
                          : 'Focus · ${formatFocusMinutes(m)}';
                    }(),
                    onTap: () =>
                        Navigator.of(context)
                            .push(FocusScreen.route(taskId: task.id)),
                  ),
                if (!task.isDone || task.repeat != null)
                  PropertyPill(
                    icon: Icons.repeat_rounded,
                    color: task.repeat == null ? null : scheme.primary,
                    label: task.repeat?.label(due: task.due) ?? 'Repeat',
                    onTap: () async {
                      final c = await pickRepeat(
                        context,
                        current: task.repeat,
                        due: task.due,
                        today: store.now,
                      );
                      if (c == null) return;
                      final fresh = store.index.task(task.id) ?? task;
                      final r = c.repeat;
                      await store.updateTask(
                        fresh.copyWith(
                          repeat: r,
                          due: r == null
                              ? fresh.due
                              : r.firstOnOrAfter(fresh.due ?? store.now),
                        ),
                      );
                    },
                  ),
                if (task.due != null && !task.isDone)
                  PropertyPill(
                    icon: task.reminder == null
                        ? Icons.notifications_none_rounded
                        : Icons.notifications_active_rounded,
                    label: task.reminder == null
                        ? 'Remind me'
                        : remindersLabel(
                            task.reminders,
                            timed: task.dueMinutes != null,
                          ),
                    onTap: () async {
                      final c = await pickReminders(
                        context,
                        current: task.reminders,
                        timed: task.dueMinutes != null,
                      );
                      if (c == null) return;
                      final fresh = store.index.task(task.id) ?? task;
                      await store.updateTask(fresh.withReminders(c));
                      if (c.isNotEmpty && context.mounted) {
                        await ensureReminderPermission(context);
                      }
                    },
                  ),
                if (task.parentId == null)
                  PropertyPill(
                    icon: Icons.circle,
                    color: list == null ? null : Color(list.color),
                    label: list?.name ?? 'Inbox',
                    arrow: true,
                    onTap: () async {
                      final c = await pickList(context, current: task.listId);
                      if (c == null) return;
                      if (c.appointment) {
                        // Appointments need a day: tomorrow 9:00 if none.
                        final id = await ensureAppointmentList(store);
                        final t = store.index.task(task.id) ?? task;
                        final day =
                            t.due ??
                            dayOf(store.now).add(const Duration(days: 1));
                        await store.updateTask(
                          t.copyWith(
                            listId: id,
                            due: day,
                            dueMinutes: t.dueMinutes ?? 9 * 60,
                          ),
                        );
                      } else {
                        await store.updateTask(task.copyWith(listId: c.listId));
                      }
                      // Several places: a copy in each of the others.
                      for (final id in c.also) {
                        await store.copyTaskTo(task.id, id);
                      }
                      if (c.also.isNotEmpty && context.mounted) {
                        showCopiedTo(context, store, c.also);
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
                  SubtaskList(parentId: task.id),
                  AddSubtaskField(parentId: task.id),
                  if (subs.length > 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                      child: Text(
                        'Tap a subtask to open it, ⋯ to edit its text, hold to drag it.',
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (page == 2) ...[
            const SizedBox(height: 14),
            _WhereCard(key: ValueKey('where${task.id}'), taskId: task.id),
          ],
          const SizedBox(height: 14),
          TaskFieldsCard(taskId: task.id),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text('Files and photos', style: text.titleMedium),
                  ),
                  const SizedBox(height: 4),
                  TaskFiles(task: task),
                ],
              ),
            ),
          ),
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
                      suffixIcon: micSuffix(context, _note),
                      hintText: 'Add details, links, ideas… #tags too',
                      hintStyle: TextStyle(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  TagSuggestions(controller: _note),
                  // Tags sit with the notes: a pill adds #tag to them.
                  TagsSection(
                    controller: _note,
                    others: [_title],
                    onChanged: _scheduleSave,
                    padding: const EdgeInsets.only(top: 12),
                  ),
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
          if (task.parentId == null) ...[
            const SizedBox(height: 14),
            RelatedCard(ref: taskRef(task.id)),
          ],
          TestRunLink(page: 'Task'),
        ],
      ),
    );
  }
}

/// Makes a task and opens its full page (notes, subtasks, files,
/// reminders…). Starts on [day] (else today, or no date with [someday])
/// in [listId].
///
/// [relatedTo] (a ref like `task:3`) links the new one to it. With
/// [appointment] it's an appointment: [day] (else tomorrow) at [minutes]
/// (else 9:00).
Future<void> newTask(
  BuildContext context, {
  int? listId,
  bool someday = false,
  DateTime? day,
  String? relatedTo,
  bool appointment = false,
  int? minutes,
}) async {
  final store = StoreScope.read(context);
  final nav = Navigator.of(context);
  if (appointment) {
    listId = await ensureAppointmentList(store);
    day ??= dayOf(store.now).add(const Duration(days: 1));
  }
  final t = await store.addTask(
    title: '',
    listId: listId,
    due: day != null ? dayOf(day) : (someday ? null : dayOf(store.now)),
    dueMinutes: appointment ? (minutes ?? 9 * 60) : null,
  );
  if (relatedTo != null) await store.link(relatedTo, taskRef(t.id));
  await nav.push(TaskDetailScreen.route(t.id, isNew: true));
}

/// An appointment's place: type or search, or tap a saved place. Kept as
/// the task's first address detail.
class _WhereCard extends StatefulWidget {
  const _WhereCard({super.key, required this.taskId});
  final int taskId;

  @override
  State<_WhereCard> createState() => _WhereCardState();
}

class _WhereCardState extends State<_WhereCard> {
  final _place = TextEditingController();
  var _started = false;

  TaskField? _field(TaskStore store) {
    for (final f in store.fieldsFor(widget.taskId)) {
      if (f.kind == FieldKind.address) return f;
    }
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _place.text = _field(StoreScope.read(context))?.value ?? '';
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Future<void> _commit(String v) async {
    final store = StoreScope.read(context);
    final f = _field(store);
    if (v.isEmpty) {
      if (f != null) await store.deleteField(f.id);
    } else if (f == null) {
      await store.addField(widget.taskId, FieldKind.address, v);
    } else if (f.value != v) {
      await store.updateField(f.copyWith(value: v));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: AddressInput(
        controller: _place,
        label: 'Where (optional)',
        onChanged: () => setState(() {}),
        onCommit: _commit,
      ),
    ),
  );
}
