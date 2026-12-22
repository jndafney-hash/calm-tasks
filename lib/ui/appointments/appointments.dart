import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/task_fields.dart';
import '../../data/task_store.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/bubble_card.dart';
import '../widgets/check_circle.dart';

/// Today's third tab: appointments. They are ordinary tasks in an
/// "Appointments" list (so reminders, the calendar, widgets and backups
/// all work), with the place kept as an Address detail. Their own color:
/// teal.
const appointmentColor = Color(0xFF2A9D8F);

/// The Appointments list's id, if it exists (pref `appt_list`).
int? appointmentListId(TaskStore store) {
  final id = int.tryParse(store.pref('appt_list') ?? '');
  final l = store.index.list(id);
  return l == null || l.archived ? null : l.id;
}

/// The Appointments list, made the first time.
Future<int> ensureAppointmentList(TaskStore store) async {
  final id = appointmentListId(store);
  if (id != null) return id;
  final made = await store.addList(
    'Appointments',
    color: appointmentColor.toARGB32(),
  );
  await store.setPref('appt_list', '${made.id}');
  return made.id;
}

bool isAppointment(TaskStore store, TaskItem t) {
  final id = appointmentListId(store);
  return id != null && t.listId == id && t.parentId == null;
}

/// The theme for the Appointments tab: teal, surfaces tinted with it.
ThemeData appointmentShade(ThemeData base) {
  final s = base.colorScheme;
  final dark = base.brightness == Brightness.dark;
  final primary = dark
      ? Color.lerp(appointmentColor, Colors.white, 0.25)!
      : appointmentColor;
  Color tint(Color c, double a) =>
      Color.alphaBlend(appointmentColor.withValues(alpha: a), c);
  return base.copyWith(
    colorScheme: s.copyWith(
      primary: primary,
      onPrimary: dark ? Colors.black : Colors.white,
      secondary: primary,
      surface: tint(s.surface, dark ? 0.10 : 0.08),
      surfaceContainerLowest: tint(s.surfaceContainerLowest, 0.03),
      surfaceContainerLow: tint(s.surfaceContainerLow, 0.08),
      surfaceContainer: tint(s.surfaceContainer, 0.10),
      surfaceContainerHigh: tint(s.surfaceContainerHigh, 0.12),
      secondaryContainer: tint(s.secondaryContainer, 0.20),
    ),
  );
}

String? placeOf(TaskStore store, int taskId) => store
    .fieldsFor(taskId)
    .where((f) => f.kind == FieldKind.address && f.value.trim().isNotEmpty)
    .map((f) => f.value.trim())
    .firstOrNull;

/// The Appointments tab's content, as slivers for Today's scroll view.
List<Widget> appointmentSlivers(BuildContext context) => const [
  SliverToBoxAdapter(child: _Appointments()),
];

class _Appointments extends StatefulWidget {
  const _Appointments();

  @override
  State<_Appointments> createState() => _AppointmentsState();
}

class _AppointmentsState extends State<_Appointments> {
  bool _showPast = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final now = store.now;
    final today = DateTime(now.year, now.month, now.day);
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

    final upcoming =
        all
            .where(
              (t) => !t.isDone && (t.due == null || !t.due!.isBefore(today)),
            )
            .toList()
          ..sort(order);
    final past =
        all
            .where((t) => t.isDone || (t.due != null && t.due!.isBefore(today)))
            .toList()
          ..sort((a, b) => order(b, a));

    final days = <String, List<TaskItem>>{};
    for (final t in upcoming) {
      final label = t.due == null
          ? 'No date yet'
          : '${daysBetween(now, t.due!) < 7 ? relativeDay(t.due!, now) : weekdayName(t.due!)}'
                ' · ${monthShort(t.due!)} ${t.due!.day}';
      (days[label] ??= []).add(t);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: () => showAppointmentSheet(context),
            style: FilledButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.event_available_rounded),
            label: const Text('New appointment'),
          ),
          if (upcoming.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 40, 24, 8),
              child: Column(
                children: [
                  Icon(
                    Icons.event_note_rounded,
                    size: 48,
                    color: scheme.primary.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 10),
                  Text('No appointments coming up', style: text.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Doctor, haircut, car service… add them here with the '
                    'time and place, and get a reminder before.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          for (final e in days.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 8),
              child: Text(
                e.key.toUpperCase(),
                style: text.labelMedium?.copyWith(
                  color: scheme.primary,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final t in e.value) _AppointmentCard(task: t),
          ],
          if (past.isNotEmpty) ...[
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => setState(() => _showPast = !_showPast),
              icon: Icon(
                _showPast
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              ),
              label: Text('Past · ${past.length}'),
            ),
            if (_showPast)
              for (final t in past.take(30))
                _AppointmentCard(task: t, past: true),
          ],
        ],
      ),
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({required this.task, this.past = false});
  final TaskItem task;
  final bool past;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final place = placeOf(store, task.id);
    final time = task.dueMinutes == null
        ? (task.due == null ? '–' : 'All day')
        : formatMinutes(task.dueMinutes!, use24h: use24h);
    final note = task.note.trim().split('\n').first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: past ? 0.7 : 1,
        child: BubbleCard(
          tint: appointmentColor,
          strength: past ? 0.4 : 0.9,
          child: InkWell(
            onTap: () =>
                Navigator.of(context).push(TaskDetailScreen.route(task.id)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 74,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          time,
                          style: text.titleMedium?.copyWith(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                        if (past && task.due != null)
                          Text(
                            '${monthShort(task.due!)} ${task.due!.day}',
                            style: text.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          style: text.titleMedium?.copyWith(
                            decoration: task.isDone
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        if (place != null)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              final u = fieldUri(FieldKind.address, place);
                              if (u != null) Links.open(u);
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.place_outlined,
                                    size: 16,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      place,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (note.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              note,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (task.reminder != null && !past)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.notifications_active_outlined,
                                  size: 14,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  reminderLabel(task.reminder!),
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  CheckCircle(
                    done: task.isDone,
                    color: appointmentColor,
                    onTap: () => store.toggleDone(task.id),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const reminderChoices = <int?>[null, 0, 15, 60, 120, 1440];

String reminderLabel(int? m) => switch (m) {
  null => 'No reminder',
  0 => 'At the time',
  15 => '15 min before',
  60 => '1 hour before',
  120 => '2 hours before',
  1440 => '1 day before',
  final m when m % 1440 == 0 => '${m ~/ 1440} days before',
  final m when m % 60 == 0 => '${m ~/ 60} hours before',
  final m => '$m min before',
};

/// New appointment: what, when, where, a note, a reminder.
Future<void> showAppointmentSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Theme(
        data: appointmentShade(Theme.of(context)),
        child: const _AppointmentSheet(),
      ),
    );

class _AppointmentSheet extends StatefulWidget {
  const _AppointmentSheet();

  @override
  State<_AppointmentSheet> createState() => _AppointmentSheetState();
}

class _AppointmentSheetState extends State<_AppointmentSheet> {
  final _title = TextEditingController();
  final _place = TextEditingController();
  final _note = TextEditingController();
  late DateTime _day;
  TimeOfDay? _time = const TimeOfDay(hour: 9, minute: 0);
  int? _reminder = 60;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = StoreScope.read(context).now;
    _day = DateTime(now.year, now.month, now.day + 1);
  }

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final list = await ensureAppointmentList(store);
    final t = await store.addTask(
      title: _title.text,
      listId: list,
      due: _day,
      dueMinutes: _time == null ? null : _time!.hour * 60 + _time!.minute,
      note: _note.text.trim(),
      reminder: _reminder,
    );
    if (_place.text.trim().isNotEmpty) {
      await store.addField(t.id, FieldKind.address, _place.text.trim());
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final now = StoreScope.of(context).now;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'New appointment',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'What',
                hintText: 'Dentist, haircut, car service…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: Text(
                    '${relativeDay(_day, now)} · ${monthShort(_day)} ${_day.day}',
                  ),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _day,
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 5),
                    );
                    if (d != null) setState(() => _day = d);
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text(
                    _time == null
                        ? 'All day'
                        : formatMinutes(
                            _time!.hour * 60 + _time!.minute,
                            use24h: use24h,
                          ),
                  ),
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
                    );
                    if (t != null) setState(() => _time = t);
                  },
                ),
                if (_time != null)
                  ActionChip(
                    label: const Text('All day'),
                    onPressed: () => setState(() => _time = null),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _place,
              keyboardType: TextInputType.streetAddress,
              decoration: const InputDecoration(
                labelText: 'Where (optional)',
                prefixIcon: Icon(Icons.place_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Bring insurance card…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              initialValue: _reminder,
              decoration: const InputDecoration(
                labelText: 'Reminder',
                prefixIcon: Icon(Icons.notifications_outlined),
                border: OutlineInputBorder(),
              ),
              items: [
                for (final m in reminderChoices)
                  DropdownMenuItem(value: m, child: Text(reminderLabel(m))),
              ],
              onChanged: (v) => setState(() => _reminder = v),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _title.text.trim().isEmpty || _saving ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: const StadiumBorder(),
              ),
              child: const Text('Add appointment'),
            ),
          ],
        ),
      ),
    );
  }
}
