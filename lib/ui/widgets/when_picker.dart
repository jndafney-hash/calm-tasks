import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'repeat_picker.dart';

/// Morning / Afternoon / Night: what each means is set in Settings
/// (prefs `time_morning`, `time_afternoon`, `time_night`, in minutes).
const timeShortcuts = <(String, String, int, IconData)>[
  ('Morning', 'time_morning', 8 * 60, Icons.wb_twilight_rounded),
  ('Afternoon', 'time_afternoon', 13 * 60, Icons.wb_sunny_outlined),
  ('Night', 'time_night', 19 * 60, Icons.nights_stay_outlined),
];

int shortcutMinutes(TaskStore store, String key, int fallback) =>
    int.tryParse(store.pref(key) ?? '') ?? fallback;

DateTime nextMonday(DateTime today) {
  var d = today.add(const Duration(days: 1));
  while (d.weekday != DateTime.monday) {
    d = d.add(const Duration(days: 1));
  }
  return d;
}

/// The same day next month (the last day if it's shorter).
DateTime nextMonth(DateTime today) {
  final last = DateTime(today.year, today.month + 2, 0).day;
  return DateTime(today.year, today.month + 1, today.day.clamp(1, last));
}

/// Picks a day and a time on the page: pills for common days, a field
/// to type a date, a calendar to tap, and Morning / Afternoon / Night
/// pills for the time.
class WhenPicker extends StatefulWidget {
  const WhenPicker({
    super.key,
    required this.day,
    required this.minutes,
    required this.onDay,
    required this.onMinutes,
    this.allowNoDate = false,
    this.noTimeLabel = 'No time',
    this.repeat,
    this.onRepeat,
  });

  /// With [onRepeat]: a Repeat row (Doesn't repeat, Every day, Weekdays,
  /// Weekly, Monthly, Yearly, Custom…).
  final Repeat? repeat;
  final ValueChanged<Repeat?>? onRepeat;

  final DateTime? day;
  final int? minutes;
  final ValueChanged<DateTime?> onDay;
  final ValueChanged<int?> onMinutes;

  /// Adds a "Backlog" pill (no date).
  final bool allowNoDate;
  final String noTimeLabel;

  @override
  State<WhenPicker> createState() => _WhenPickerState();
}

class _WhenPickerState extends State<WhenPicker> {
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    final now = store.now;
    final today = dayOf(now);
    final day = widget.day;
    bool same(DateTime? a, DateTime? b) =>
        a == null || b == null ? a == b : daysBetween(a, b) == 0;

    Widget pill(
      String label,
      IconData icon,
      bool on,
      VoidCallback onTap, {
      String? key,
    }) => ChoiceChip(
      key: key == null ? null : ValueKey(key),
      showCheckmark: false,
      shape: const StadiumBorder(),
      avatar: Icon(
        icon,
        size: 18,
        color: on ? scheme.onPrimary : scheme.primary,
      ),
      label: Text(label),
      selected: on,
      selectedColor: scheme.primary,
      labelStyle: TextStyle(
        color: on ? scheme.onPrimary : scheme.onSurface,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => onTap(),
    );

    final days = <(String, IconData, DateTime?)>[
      ('Today', Icons.today_rounded, today),
      (
        'Tomorrow',
        Icons.wb_twilight_rounded,
        today.add(const Duration(days: 1)),
      ),
      ('Next week', Icons.next_week_outlined, nextMonday(today)),
      ('Next month', Icons.calendar_month_outlined, nextMonth(today)),
      if (widget.allowNoDate) ('Backlog', Icons.inventory_2_outlined, null),
    ];
    final first = DateTime(today.year - 1, today.month, today.day);
    final last = DateTime(today.year + 5, today.month, today.day);
    final shown = day == null || day.isBefore(first) || day.isAfter(last)
        ? today
        : day;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          day == null
              ? 'No date'
              : [
                  if (relativeDay(day, now) != weekdayName(day))
                    relativeDay(day, now),
                  '${weekdayName(day)}, ${monthName(day)} ${day.day}'
                      '${day.year == today.year ? '' : ', ${day.year}'}',
                ].join(' · '),
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, icon, d) in days)
              pill(label, icon, same(day, d), () => widget.onDay(d)),
          ],
        ),
        const SizedBox(height: 4),
        CalendarDatePicker(
          key: ValueKey('cal-${shown.year}-${shown.month}-${shown.day}'),
          initialDate: shown,
          currentDate: today,
          firstDate: first,
          lastDate: last,
          onDateChanged: widget.onDay,
        ),
        Text(
          'Time',
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, key, fallback, icon) in timeShortcuts)
              Builder(
                builder: (context) {
                  final m = shortcutMinutes(store, key, fallback);
                  return pill(
                    '$label · ${formatMinutes(m, use24h: use24h)}',
                    icon,
                    widget.day != null && widget.minutes == m,
                    () {
                      if (widget.day == null) widget.onDay(today);
                      widget.onMinutes(m);
                    },
                  );
                },
              ),
            pill(
              widget.minutes == null ||
                      timeShortcuts.any(
                        (t) =>
                            shortcutMinutes(store, t.$2, t.$3) ==
                            widget.minutes,
                      )
                  ? 'Other time'
                  : formatMinutes(widget.minutes!, use24h: use24h),
              Icons.schedule_rounded,
              widget.minutes != null &&
                  !timeShortcuts.any(
                    (t) => shortcutMinutes(store, t.$2, t.$3) == widget.minutes,
                  ),
              () async {
                final m = widget.minutes ?? 9 * 60;
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                );
                if (t == null) return;
                if (widget.day == null) widget.onDay(today);
                widget.onMinutes(t.hour * 60 + t.minute);
              },
            ),
            pill(
              widget.noTimeLabel,
              Icons.block_rounded,
              widget.minutes == null,
              () => widget.onMinutes(null),
            ),
          ],
        ),
        if (widget.onRepeat != null) ...[
          const SizedBox(height: 18),
          Text(
            'Repeat',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final d = day ?? today;
              final presets = <(String, Repeat?)>[
                ("Doesn't repeat", null),
                ('Every day', const Repeat.daily()),
                ('Weekdays', const Repeat.weekdaysOnly()),
                (
                  'Every ${weekdayName(d)}',
                  Repeat(RepeatUnit.week, weekdays: {d.weekday}),
                ),
                (
                  'Monthly on the ${ordinal(d.day)}',
                  Repeat(RepeatUnit.month, day: d.day),
                ),
                ('Every year', const Repeat(RepeatUnit.year)),
              ];
              final r = widget.repeat;
              final custom = r != null && !presets.any((p) => p.$2 == r);
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (label, rule) in presets)
                    pill(
                      label,
                      rule == null ? Icons.block_rounded : Icons.repeat_rounded,
                      r == rule,
                      () => widget.onRepeat!(rule),
                    ),
                  pill(
                    custom ? r.label(due: d) : 'Custom…',
                    Icons.tune_rounded,
                    custom,
                    () async {
                      final c = await pickRepeat(
                        context,
                        current: r,
                        due: d,
                        today: today,
                      );
                      if (c != null) widget.onRepeat!(c.repeat);
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

/// 1st, 2nd, 3rd, 4th … 21st, 22nd.
String ordinal(int n) {
  final t = n % 100;
  if (t >= 11 && t <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Settings: what Morning, Afternoon and Night mean.
class TimeShortcutsCard extends StatelessWidget {
  const TimeShortcutsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(Icons.more_time_rounded, color: scheme.primary),
            title: const Text('Time shortcuts'),
            subtitle: const Text(
              'What the Morning, Afternoon and Night pills mean',
            ),
          ),
          for (final (label, key, fallback, icon) in timeShortcuts)
            Builder(
              builder: (context) {
                final m = shortcutMinutes(store, key, fallback);
                return ListTile(
                  contentPadding: const EdgeInsets.only(left: 72, right: 16),
                  leading: Icon(icon, color: scheme.onSurfaceVariant),
                  title: Text(label),
                  trailing: Text(
                    formatMinutes(m, use24h: use24h),
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
                      helpText: '$label means',
                    );
                    if (t != null) {
                      await store.setPref(key, '${t.hour * 60 + t.minute}');
                    }
                  },
                );
              },
            ),
        ],
      ),
    );
  }
}
