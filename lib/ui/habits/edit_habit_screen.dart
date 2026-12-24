import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../widgets/reminder_permission.dart';
import 'categories_screen.dart';
import 'habit_pickers.dart';
import 'habit_style.dart';
import '../tags/tag_text.dart';
import '../tags/tags_section.dart';
import '../widgets/keep_place.dart';

/// Create or edit a habit: category, name, icon, color, done-or-amount
/// (tap size, glass look), fields to log, schedule, reminder.
class EditHabitScreen extends StatefulWidget {
  const EditHabitScreen({super.key, this.habit, this.idea, this.categoryId});

  final Habit? habit;
  final HabitIdea? idea;

  /// Start a new habit in this category.
  final int? categoryId;

  static Route<void> route({Habit? habit, HabitIdea? idea, int? categoryId}) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            EditHabitScreen(habit: habit, idea: idea, categoryId: categoryId),
      );

  @override
  State<EditHabitScreen> createState() => _EditHabitScreenState();
}

class _EditHabitScreenState extends State<EditHabitScreen> {
  late final Habit? _h = widget.habit;
  late final _name = TagTextController(
    text: _h?.name ?? widget.idea?.name ?? '',
  );
  late final _target = TextEditingController(
    text: formatAmount(_h?.target ?? widget.idea?.target ?? 8),
  );
  late final _unit = TextEditingController(
    text: _h?.unit ?? widget.idea?.unit ?? '',
  );
  late int _icon = _h?.icon ?? widget.idea?.icon ?? 0;
  late int _color = _h?.color ?? widget.idea?.color ?? habitColors.first;
  late HabitKind _kind = _h?.kind ?? widget.idea?.kind ?? HabitKind.check;
  late HabitRepeat _repeat = _h?.repeat ?? HabitRepeat.daily;
  late int _weekdays = _h?.weekdays ?? 0x7F;
  late int _times = _h?.times ?? 3;
  late int? _reminder = _h?.reminderMinutes;

  /// More reminder times in the day (pref `habit.reminders.<id>`).
  late final List<int> _more = _h == null
      ? []
      : moreHabitReminders(StoreScope.read(context), _h.id);

  /// The day it starts (its first due day); later = set it up now, start
  /// then.
  late DateTime _start = dayOf(_h?.createdAt ?? StoreScope.read(context).now);
  late final _step = TextEditingController(text: formatAmount(_h?.step ?? 1));
  late bool _glass = _h?.glass ?? widget.idea?.glass ?? false;
  late int? _category = _h?.categoryId;
  late List<Measure> _measures = _h?.measures ?? const [];

  @override
  void initState() {
    super.initState();
    if (_h != null) return;
    final store = StoreScope.read(context);
    final idea = widget.idea;
    HabitCategory? c;
    if (widget.categoryId != null) c = store.category(widget.categoryId);
    if (idea?.category != null) {
      for (final x in store.categories) {
        if (x.name == idea!.category) c = x;
      }
    }
    if (c != null) _applyCategory(c, keepLook: idea != null);
    if (idea != null) {
      _kind = idea.kind;
      if (idea.kind == HabitKind.amount) {
        _target.text = formatAmount(idea.target);
        _unit.text = idea.unit;
      }
    }
  }

  /// A new habit takes the category's color, icon and fields.
  void _applyCategory(HabitCategory c, {bool keepLook = false}) {
    _category = c.id;
    if (_h != null) return;
    if (!keepLook) {
      _color = c.color;
      _icon = c.icon.clamp(0, habitIcons.length - 1);
    }
    _kind = c.amount ? HabitKind.amount : HabitKind.check;
    if (c.amount && c.unit.isNotEmpty) _unit.text = c.unit;
    _measures = c.measures;
  }

  late final List<Draft> _drafts = [
    if (_h == null && widget.idea == null)
      Draft.of(context, 'habit.name', _name),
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
    _name.dispose();
    _target.dispose();
    _unit.dispose();
    _step.dispose();
    super.dispose();
  }

  /// What stops it saving, said plainly; null when it's ready.
  String? get _missing {
    if (_name.text.trim().isEmpty) return 'Give the habit a name first';
    if (_kind == HabitKind.amount) {
      if ((parseLooseNumber(_target.text) ?? 0) <= 0) {
        return 'Set a daily goal above 0';
      }
      if ((parseLooseNumber(_step.text) ?? 0) <= 0) {
        return 'Set how much one tap adds (above 0)';
      }
    }
    if (_repeat == HabitRepeat.weekdays && _weekdays & 0x7F == 0) {
      return 'Pick at least one day';
    }
    return null;
  }

  Future<void> _save() async {
    if (_missing case final why?) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(why)));
      return;
    }
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final base =
        _h ??
        Habit(id: 0, name: '', color: _color, createdAt: dayOf(store.now));
    final h = base.copyWith(
      createdAt: _start,
      name: _name.text.trim(),
      icon: _icon,
      color: _color,
      kind: _kind,
      target: _kind == HabitKind.amount
          ? parseLooseNumber(_target.text) ?? 1
          : 1,
      unit: _kind == HabitKind.amount ? _unit.text.trim() : '',
      repeat: _repeat,
      weekdays: _weekdays,
      times: _times,
      reminderMinutes: _reminder,
      categoryId: _category,
      measures: _measures,
      step: _kind == HabitKind.amount ? parseLooseNumber(_step.text) ?? 1 : 1,
      glass: _kind == HabitKind.amount && _glass,
    );
    final more = _reminder == null ? <int>[] : (_more.toSet().toList()..sort());
    if (_h == null) {
      final made = await store.addHabit(h);
      if (more.isNotEmpty) {
        await store.setPref('habit.reminders.${made.id}', more.join(','));
        // Again, so the reminders are scheduled with the extra times.
        await store.updateHabit(made);
      }
    } else {
      await store.setPref('habit.reminders.${h.id}', more.join(','));
      await store.updateHabit(h);
    }
    if (_reminder != null && _h?.reminderMinutes == null && mounted) {
      await ensureReminderPermission(context);
    }
    for (final d in _drafts) {
      d.sent();
    }
    nav.pop();
  }

  String _startLabel(DateTime now) {
    final d = daysBetween(dayOf(now), _start);
    if (d == 0) return 'Starts today';
    if (d == 1) return 'Starts tomorrow';
    if (d > 1) return 'Starts in $d days · ${_start.month}/${_start.day}';
    return 'Started ${_start.month}/${_start.day}/${_start.year}';
  }

  static String _ordinal(int n) => switch (n) {
    1 => '1st',
    2 => '2nd',
    3 => '3rd',
    _ => '${n}th',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(_color);
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    Widget label(String s) => editorLabel(context, s);
    final store = StoreScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(_h == null ? 'New habit' : 'Edit habit'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              // Always tappable: says what's missing instead of greying out.
              onPressed: _save,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
          editorLabel(context, 'Category'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in store.categories)
                _CategoryChip(
                  name: c.name,
                  color: Color(c.color),
                  selected: _category == c.id,
                  onTap: () => setState(() => _applyCategory(c)),
                ),
              _CategoryChip(
                name: 'None',
                color: scheme.outline,
                selected: _category == null,
                onTap: () => setState(() => _category = null),
              ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New category'),
                onPressed: () async {
                  final c = await Navigator.of(context)
                      .push(EditCategoryScreen.route());
                  if (c != null && mounted) {
                    setState(() => _applyCategory(c));
                  }
                },
              ),
            ],
          ),
          if (_category == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'A blank slate: set it up however you like below.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(habitIcons[_icon], color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  style: text.titleLarge,
                  decoration: boxedInput(scheme, 'Habit name, e.g. Wash face'),
                ),
              ),
            ],
          ),
          TagSuggestions(
            controller: _name,
            padding: const EdgeInsets.fromLTRB(70, 6, 0, 0),
          ),
          TagsSection(
            controller: _name,
            onChanged: () => setState(() {}),
            padding: const EdgeInsets.only(top: 16),
          ),
          label('Icon'),
          IconPicker(
            icon: _icon,
            color: color,
            onChanged: (i) => setState(() => _icon = i),
          ),
          label('Color'),
          ColorPicker(
            color: _color,
            onChanged: (c) => setState(() => _color = c),
          ),
          label('Goal'),
          SegmentedButton<HabitKind>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: HabitKind.check,
                label: Text('Done or not'),
                icon: Icon(Icons.check_circle_outline_rounded),
              ),
              ButtonSegment(
                value: HabitKind.amount,
                label: Text('An amount'),
                icon: Icon(Icons.water_drop_outlined),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          if (_kind == HabitKind.amount) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: _target,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                    decoration: boxedInput(scheme, '8'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: boxedInput(scheme, 'glasses, oz, kcal…'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text('Each tap adds')),
                SizedBox(
                  width: 96,
                  child: TextField(
                    controller: _step,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    textAlign: TextAlign.center,
                    decoration: boxedInput(scheme, '1'),
                  ),
                ),
                const SizedBox(width: 10),
                Text(_unit.text.trim().isEmpty ? '' : _unit.text.trim()),
              ],
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: SwitchListTile(
                value: _glass,
                secondary: Icon(Icons.local_drink_outlined, color: color),
                title: const Text('Show as a glass that fills up'),
                subtitle: const Text('Big card on Today, and the water widget'),
                onChanged: (v) => setState(() => _glass = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Long-press it to type a total or add a note.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
          label('Fields to fill in when logging'),
          MeasuresEditor(
            measures: _measures,
            color: color,
            onChanged: (m) => setState(() => _measures = m),
          ),
          label('How often'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (r, name) in [
                (HabitRepeat.daily, 'Every day'),
                (HabitRepeat.weekdays, 'Certain days'),
                (HabitRepeat.perWeek, 'Times a week'),
                (HabitRepeat.perMonth, 'Times a month'),
              ])
                ChoiceChip(
                  label: Text(name),
                  showCheckmark: false,
                  selectedColor: scheme.primary,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _repeat == r ? scheme.onPrimary : scheme.onSurface,
                  ),
                  selected: _repeat == r,
                  onSelected: (_) => setState(() => _repeat = r),
                ),
            ],
          ),
          if (_repeat == HabitRepeat.weekdays) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var d = 1; d <= 7; d++)
                  PickTile(
                    selected: _weekdays & (1 << (d - 1)) != 0,
                    color: color,
                    onTap: () => setState(() => _weekdays ^= 1 << (d - 1)),
                    child: Text(
                      weekdayShort(DateTime(2024, 1, d)).substring(0, 2),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _weekdays & (1 << (d - 1)) != 0
                            ? Colors.white
                            : color,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (_repeat == HabitRepeat.perWeek ||
              _repeat == HabitRepeat.perMonth) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Fewer',
                  onPressed: _times > 1 ? () => setState(() => _times--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Expanded(
                  child: Text(
                    '$_times time${_times == 1 ? '' : 's'} a '
                    '${_repeat == HabitRepeat.perWeek ? 'week' : 'month'}',
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'More',
                  onPressed: _times < (_repeat == HabitRepeat.perWeek ? 7 : 31)
                      ? () => setState(() => _times++)
                      : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'It shows on Today until you’ve done it enough times.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
          label('Reminder'),
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile(
              value: _reminder != null,
              title: Text(
                _reminder == null
                    ? 'No reminder'
                    : 'Remind me at ${formatMinutes(_reminder!, use24h: use24h)}',
              ),
              subtitle: _reminder == null
                  ? null
                  : const Text('Only on days it’s due and not done yet'),
              onChanged: (on) async {
                if (!on) return setState(() => _reminder = null);
                final t = await showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 20, minute: 0),
                );
                if (t != null) {
                  setState(() => _reminder = t.hour * 60 + t.minute);
                }
              },
            ),
          ),
          if (_reminder != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: _reminder! ~/ 60,
                      minute: _reminder! % 60,
                    ),
                  );
                  if (t != null) {
                    setState(() => _reminder = t.hour * 60 + t.minute);
                  }
                },
                child: const Text('Change time'),
              ),
            ),
          if (_reminder != null) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (i, m) in _more.indexed)
                  InputChip(
                    key: ValueKey('habit-more-$i'),
                    shape: const StadiumBorder(),
                    avatar: const Icon(Icons.alarm_rounded, size: 18),
                    label: Text(
                      '${_ordinal(i + 2)} · ${formatMinutes(m, use24h: use24h)}',
                    ),
                    onPressed: () async {
                      final t = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                      );
                      if (t != null) {
                        setState(() => _more[i] = t.hour * 60 + t.minute);
                      }
                    },
                    onDeleted: () => setState(() => _more.removeAt(i)),
                  ),
                ActionChip(
                  key: const ValueKey('habit-add-reminder'),
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.add_alarm_rounded, size: 18),
                  label: const Text('Another time'),
                  onPressed: () async {
                    final last = _more.isEmpty ? _reminder! : _more.last;
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: (last ~/ 60 + 4) % 24,
                        minute: last % 60,
                      ),
                    );
                    if (t != null) {
                      setState(() => _more.add(t.hour * 60 + t.minute));
                    }
                  },
                ),
              ],
            ),
            if (_more.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text(
                  'Each time reminds you only if it isn’t done enough yet '
                  '(e.g. washed once by 8 am, the 8 pm one still comes).',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
          label('Starts'),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              key: const ValueKey('habit-start'),
              leading: const Icon(Icons.event_rounded),
              title: Text(_startLabel(StoreScope.of(context).now)),
              subtitle: const Text(
                'Set it up now; it shows on Today from this day',
              ),
              trailing: const Icon(Icons.edit_calendar_rounded),
              onTap: () async {
                final now = StoreScope.read(context).now;
                final d = await showDatePicker(
                  context: context,
                  initialDate: _start,
                  firstDate: _h == null ? dayOf(now) : DateTime(2000),
                  lastDate: dayOf(now).add(const Duration(days: 366)),
                );
                if (d != null) setState(() => _start = dayOf(d));
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              children: [
                for (final (k, n) in [
                  ('Today', 0),
                  ('Tomorrow', 1),
                  ('In 2 days', 2),
                  ('Next week', 7),
                ])
                  ChoiceChip(
                    key: ValueKey('habit-start-$n'),
                    shape: const StadiumBorder(),
                    label: Text(k),
                    selected:
                        _start ==
                        dayOf(StoreScope.of(context).now)
                            .add(Duration(days: n)),
                    onSelected: (_) => setState(
                      () =>
                          _start = dayOf(StoreScope.read(context).now)
                              .add(Duration(days: n)),
                    ),
                  ),
              ],
            ),
          ),
          TestRunLink(
            page: _h == null ? 'Habits · New habit' : 'Habits · Edit habit',
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      avatar: CircleAvatar(
        backgroundColor: selected ? Colors.white : color,
        radius: 5,
      ),
      label: Text(name),
      showCheckmark: false,
      selectedColor: color,
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : scheme.onSurface,
      ),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

/// A habit's extra reminder times (minutes after midnight).
List<int> moreHabitReminders(TaskStore store, int habitId) => [
  for (final x in (store.pref('habit.reminders.$habitId') ?? '').split(','))
    ?int.tryParse(x.trim()),
];
