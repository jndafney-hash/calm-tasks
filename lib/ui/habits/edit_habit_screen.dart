import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import '../widgets/reminder_permission.dart';
import 'habit_style.dart';

/// Create or edit a habit: name, icon, colour, done-or-amount, schedule,
/// reminder.
class EditHabitScreen extends StatefulWidget {
  const EditHabitScreen({super.key, this.habit, this.idea});

  final Habit? habit;
  final HabitIdea? idea;

  static Route<void> route({Habit? habit, HabitIdea? idea}) =>
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EditHabitScreen(habit: habit, idea: idea),
      );

  @override
  State<EditHabitScreen> createState() => _EditHabitScreenState();
}

class _EditHabitScreenState extends State<EditHabitScreen> {
  late final Habit? _h = widget.habit;
  late final _name = TextEditingController(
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

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _unit.dispose();
    super.dispose();
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      (_kind == HabitKind.check || (double.tryParse(_target.text) ?? 0) > 0) &&
      (_repeat != HabitRepeat.weekdays || _weekdays & 0x7F != 0);

  Future<void> _save() async {
    if (!_valid) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final base =
        _h ??
        Habit(id: 0, name: '', color: _color, createdAt: dayOf(store.now));
    final h = base.copyWith(
      name: _name.text.trim(),
      icon: _icon,
      color: _color,
      kind: _kind,
      target: _kind == HabitKind.amount
          ? double.tryParse(_target.text) ?? 1
          : 1,
      unit: _kind == HabitKind.amount ? _unit.text.trim() : '',
      repeat: _repeat,
      weekdays: _weekdays,
      times: _times,
      reminderMinutes: _reminder,
    );
    if (_h == null) {
      await store.addHabit(h);
    } else {
      await store.updateHabit(h);
    }
    if (_reminder != null && _h?.reminderMinutes == null && mounted) {
      await ensureReminderPermission(context);
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(_color);
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    Widget label(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Text(s, style: text.titleSmall),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_h == null ? 'New habit' : 'Edit habit'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _valid ? _save : null,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
        children: [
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
                  autofocus: _h == null && widget.idea == null,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  style: text.titleLarge,
                  decoration: _boxed(scheme, 'Habit name, e.g. Wash face'),
                ),
              ),
            ],
          ),
          label('Icon'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < habitIcons.length; i++)
                _Pick(
                  selected: i == _icon,
                  color: color,
                  onTap: () => setState(() => _icon = i),
                  child: Icon(
                    habitIcons[i],
                    size: 22,
                    color: i == _icon ? Colors.white : color,
                  ),
                ),
            ],
          ),
          label('Colour'),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in habitColors)
                Semantics(
                  button: true,
                  selected: c == _color,
                  label: 'Colour',
                  child: InkResponse(
                    onTap: () => setState(() => _color = c),
                    radius: 24,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: c == _color
                              ? scheme.onSurface
                              : Colors.transparent,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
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
                    decoration: _boxed(scheme, '8'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: _boxed(scheme, 'glasses, pages, minutes…'),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                'Each tap adds 1. Long-press to type an amount.',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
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
                  _Pick(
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
        ],
      ),
    );
  }

  InputDecoration _boxed(ColorScheme scheme, String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: scheme.surfaceContainerLowest,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );
}

class _Pick extends StatelessWidget {
  const _Pick({
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkResponse(
      onTap: onTap,
      radius: 26,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      ),
    ),
  );
}
