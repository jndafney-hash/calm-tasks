import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../store_scope.dart';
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

/// Bottom sheet listing every list, nested, plus Inbox.
Future<ListChoice?> pickList(BuildContext context, {int? current}) {
  final index = StoreScope.read(context).index;
  return showModalBottomSheet<ListChoice>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      Widget row(String name, Color color, int depth, int? id) => ListTile(
        contentPadding: EdgeInsets.only(left: 24.0 + depth * 22, right: 24),
        leading: ListDot(color, size: 12),
        title: Text(name),
        trailing: current == id
            ? Icon(Icons.check_rounded, color: scheme.primary)
            : null,
        onTap: () => Navigator.pop(context, ListChoice(id)),
      );
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _SheetTitle('Move to list'),
            row('Inbox', scheme.outline, 0, null),
            for (final (l, depth) in index.listTree(sections: true))
              row(l.name, Color(l.color), depth, l.id),
          ],
        ),
      );
    },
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

  DateTime _next(int weekday) {
    var d = widget.today.add(const Duration(days: 1));
    while (d.weekday != weekday) {
      d = d.add(const Duration(days: 1));
    }
    return d;
  }

  void _done() =>
      Navigator.pop(context, DueChoice(_due, _due == null ? null : _minutes));

  Future<void> _calendar() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? widget.today,
      firstDate: widget.today.subtract(const Duration(days: 365)),
      lastDate: widget.today.add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _time() async {
    final m = _minutes ?? 9 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (picked != null) {
      setState(() {
        _minutes = picked.hour * 60 + picked.minute;
        _due ??= widget.today;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final t = widget.today;
    final options = <(String, IconData, DateTime?)>[
      ('Today', Icons.wb_sunny_outlined, t),
      ('Tomorrow', Icons.wb_twilight_rounded, t.add(const Duration(days: 1))),
      (
        'This weekend',
        Icons.weekend_outlined,
        t.weekday == DateTime.saturday || t.weekday == DateTime.sunday
            ? t
            : _next(DateTime.saturday),
      ),
      ('Next week', Icons.next_week_outlined, _next(DateTime.monday)),
      ('Anytime', Icons.all_inclusive_rounded, null),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SheetTitle('When?'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, icon, date) in options)
                  ChoiceChip(
                    avatar: Icon(
                      icon,
                      size: 18,
                      color: _same(_due, date)
                          ? scheme.onPrimary
                          : scheme.primary,
                    ),
                    label: Text(label),
                    selected: _same(_due, date),
                    labelStyle: TextStyle(
                      color: _same(_due, date)
                          ? scheme.onPrimary
                          : scheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) => setState(() => _due = date),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.calendar_month_outlined,
                      color: scheme.primary,
                    ),
                    title: const Text('Pick a date'),
                    subtitle: _due == null
                        ? null
                        : Text(
                            '${weekdayName(_due!)}, ${monthName(_due!)} ${_due!.day}',
                          ),
                    onTap: _calendar,
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: Icon(
                      Icons.schedule_rounded,
                      color: scheme.primary,
                    ),
                    title: Text(
                      _minutes == null || _due == null
                          ? 'Add a time'
                          : formatMinutes(_minutes!, use24h: use24h),
                    ),
                    trailing: _minutes == null || _due == null
                        ? null
                        : IconButton(
                            tooltip: 'Remove time',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(() => _minutes = null),
                          ),
                    onTap: _time,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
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
    );
  }

  static bool _same(DateTime? a, DateTime? b) =>
      a == null || b == null ? a == b : daysBetween(a, b) == 0;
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
