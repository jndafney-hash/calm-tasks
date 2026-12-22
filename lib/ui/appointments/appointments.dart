import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/places.dart';
import '../../core/task_fields.dart';
import '../../data/task_store.dart';
import '../../platform/links.dart';
import '../../platform/place_search.dart';
import '../store_scope.dart';
import '../tags/tag_text.dart';
import '../task/task_detail_screen.dart';
import '../widgets/big_add_button.dart';
import '../widgets/when_picker.dart';
import '../widgets/bubble_card.dart';
import '../widgets/check_circle.dart';

/// Today's third tab: appointments. They are ordinary tasks in an
/// "Appointments" list (so reminders, the calendar, widgets and backups
/// all work), with the place kept as an Address detail. Their own color:
/// teal.
const appointmentColor = Color(0xFFE07B5F);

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
ThemeData appointmentShade(ThemeData base) => modeShade(base, appointmentColor);

/// A remote appointment's link is a Website detail with this label.
const meetingLabel = 'Meeting link';

/// The meeting link (Zoom, Meet, Teams…) of a remote appointment.
String? meetingOf(TaskStore store, int taskId) => store
    .fieldsFor(taskId)
    .where(
      (f) =>
          f.kind == FieldKind.website &&
          f.label == meetingLabel &&
          f.value.trim().isNotEmpty,
    )
    .map((f) => f.value.trim())
    .firstOrNull;

/// "Zoom", "Google Meet", "Teams" or "Video call", from the link.
String meetingKind(String link) {
  final l = link.toLowerCase();
  if (l.contains('zoom.')) return 'Zoom';
  if (l.contains('meet.google.')) return 'Google Meet';
  if (l.contains('teams.')) return 'Teams';
  if (l.contains('webex.')) return 'Webex';
  return 'Video call';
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
          BigAddButton(
            color: todayModeColor('appointments'),
            icon: Icons.event_available_rounded,
            label: 'New appointment',
            onPressed: () => showAppointmentSheet(context),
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
    final meeting = meetingOf(store, task.id);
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
                        TagText(
                          task.title,
                          style: text.titleMedium?.copyWith(
                            decoration: task.isDone
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        if (meeting != null) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.videocam_outlined,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'Remote · ${meetingKind(meeting)}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!past)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: FilledButton.icon(
                                onPressed: () {
                                  final u = fieldUri(
                                    FieldKind.website,
                                    meeting,
                                  );
                                  if (u != null) Links.open(u);
                                },
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: scheme.primary,
                                  foregroundColor: scheme.onPrimary,
                                ),
                                icon: const Icon(
                                  Icons.video_call_rounded,
                                  size: 18,
                                ),
                                label: Text('Join ${meetingKind(meeting)}'),
                              ),
                            ),
                        ],
                        if (place != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.place_outlined,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                                // Only the words are the link.
                                Flexible(
                                  child: GestureDetector(
                                    onTap: () =>
                                        Links.open(mapsSearchUri(place)),
                                    child: Text(
                                      place,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: scheme.primary,
                                        decoration: TextDecoration.underline,
                                        decorationColor: scheme.primary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (place != null && !past)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => Links.open(directionsUri(place)),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                              ),
                              icon: const Icon(
                                Icons.directions_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Directions',
                                style: TextStyle(
                                  decoration: TextDecoration.underline,
                                ),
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
                        if (task.repeat != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.repeat_rounded,
                                  size: 14,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    task.repeat!.label(due: task.due),
                                    style: text.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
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
                                  remindersLabel(task.reminders),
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

/// Reminder times offered for appointments, minutes before.
const appointmentReminderChoices = <int>[0, 15, 60, 120, 1440, 2880];

/// New appointment: what, when, where, a note, a reminder.
Future<void> showAppointmentSheet(BuildContext context, {DateTime? day}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Theme(
        data: appointmentShade(Theme.of(context)),
        child: _AppointmentSheet(day: day),
      ),
    );

class _AppointmentSheet extends StatefulWidget {
  const _AppointmentSheet({this.day});

  /// Starting day (from the Calendar); else tomorrow.
  final DateTime? day;

  @override
  State<_AppointmentSheet> createState() => _AppointmentSheetState();
}

class _AppointmentSheetState extends State<_AppointmentSheet> {
  final _title = TagTextController();
  final _place = TextEditingController();
  final _link = TextEditingController();
  bool _remote = false;
  final _note = TagTextController();
  DateTime? _day;
  TimeOfDay? _time = const TimeOfDay(hour: 9, minute: 0);
  Repeat? _repeat;
  final Set<int> _reminders = {60};
  bool _saving = false;

  /// Address suggestions for [_place] (typed text only, after a pause).
  List<PlaceHit> _hits = const [];
  bool _looking = false;
  Timer? _wait;
  String _picked = '';

  void _onPlace(String text) {
    _wait?.cancel();
    if (text.trim() == _picked) return;
    if (text.trim().length < 4) {
      setState(() => _hits = const []);
      return;
    }
    _wait = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _looking = true);
      final hits = await placeSearch.find(text);
      if (!mounted || _place.text != text) return;
      setState(() {
        _looking = false;
        _hits = hits;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only the first time: this runs again whenever the sheet redraws
    // (keyboard, a dialog closing), which used to undo a picked date.
    if (_day != null) return;
    final now = StoreScope.read(context).now;
    _day = widget.day ?? DateTime(now.year, now.month, now.day + 1);
  }

  @override
  void dispose() {
    _title.dispose();
    _wait?.cancel();
    _place.dispose();
    _link.dispose();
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
      due: _day!,
      dueMinutes: _time == null ? null : _time!.hour * 60 + _time!.minute,
      repeat: _repeat,
      note: _note.text.trim(),
      reminder: normalizeReminders(_reminders).firstOrNull,
      moreReminders: normalizeReminders(_reminders).skip(1).toList(),
    );
    if (_remote && _link.text.trim().isNotEmpty) {
      await store.addField(
        t.id,
        FieldKind.website,
        _link.text.trim(),
        label: meetingLabel,
      );
    } else if (!_remote && _place.text.trim().isNotEmpty) {
      await store.addField(t.id, FieldKind.address, _place.text.trim());
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
            TagSuggestions(controller: _title),
            const SizedBox(height: 12),
            WhenPicker(
              day: _day,
              minutes: _time == null ? null : _time!.hour * 60 + _time!.minute,
              noTimeLabel: 'All day',
              repeat: _repeat,
              onRepeat: (r) => setState(() => _repeat = r),
              onDay: (d) => setState(() => _day = d ?? _day),
              onMinutes: (m) => setState(
                () => _time = m == null
                    ? null
                    : TimeOfDay(hour: m ~/ 60, minute: m % 60),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.place_outlined),
                  label: Text('In person'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.videocam_outlined),
                  label: Text('Remote'),
                ),
              ],
              selected: {_remote},
              onSelectionChanged: (v) => setState(() => _remote = v.first),
            ),
            const SizedBox(height: 12),
            if (_remote)
              TextField(
                controller: _link,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'Zoom or meeting link (optional)',
                  hintText: 'https://zoom.us/j/…',
                  prefixIcon: const Icon(Icons.link_rounded),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Paste link',
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: () async {
                      final d = await Clipboard.getData(Clipboard.kTextPlain);
                      final t = d?.text?.trim() ?? '';
                      if (t.isNotEmpty) setState(() => _link.text = t);
                    },
                  ),
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _place,
                    keyboardType: TextInputType.streetAddress,
                    onChanged: _onPlace,
                    decoration: InputDecoration(
                      labelText: 'Where (optional)',
                      hintText: 'Search a place or address',
                      prefixIcon: const Icon(Icons.place_outlined),
                      suffixIcon: _looking
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : null,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  for (final h in _hits)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 8),
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(h.title),
                      subtitle: h.detail.isEmpty ? null : Text(h.detail),
                      onTap: () => setState(() {
                        _picked = h.full;
                        _place.text = h.full;
                        _hits = const [];
                        FocusManager.instance.primaryFocus?.unfocus();
                      }),
                    ),
                  if (_place.text.trim().isNotEmpty)
                    TextButton.icon(
                      onPressed: () => Links.open(mapsSearchUri(_place.text)),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Check it on Google Maps'),
                    ),
                ],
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
            TagSuggestions(controller: _note),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.notifications_outlined,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _reminders.isEmpty
                        ? 'Reminders: none'
                        : 'Reminders (tap as many as you like)',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final m in appointmentReminderChoices)
                  FilterChip(
                    label: Text(m == 0 ? 'At the time' : reminderLabel(m)),
                    selected: _reminders.contains(m),
                    onSelected: (v) => setState(
                      () => v ? _reminders.add(m) : _reminders.remove(m),
                    ),
                  ),
              ],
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
