import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';

/// Picked repeat rule; [repeat] null = doesn't repeat.
class RepeatChoice {
  const RepeatChoice(this.repeat);
  final Repeat? repeat;
}

/// Presets built around [due] (else today), plus Custom.
Future<RepeatChoice?> pickRepeat(
  BuildContext context, {
  required Repeat? current,
  required DateTime? due,
  required DateTime today,
}) async {
  final d = due ?? today;
  final presets = <Repeat?>[
    null,
    const Repeat.daily(),
    const Repeat.weekdaysOnly(),
    Repeat(RepeatUnit.week, weekdays: {d.weekday}),
    Repeat(RepeatUnit.month, day: d.day),
    const Repeat(RepeatUnit.year),
  ];
  final custom = current != null && !presets.contains(current);
  final pick = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      Widget tile(Repeat? r, {String? title, IconData? icon, Object? value}) {
        final on = value == null && r == current;
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          leading: Icon(
            icon ?? (r == null ? Icons.block_rounded : Icons.repeat_rounded),
            color: r == null && icon == null ? scheme.outline : scheme.primary,
          ),
          title: Text(
            title ?? (r == null ? "Doesn't repeat" : r.label(due: d)),
          ),
          trailing: on
              ? Icon(Icons.check_rounded, color: scheme.primary)
              : null,
          onTap: () => Navigator.pop(context, value ?? RepeatChoice(r)),
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Repeat',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              for (final r in presets) tile(r),
              if (custom) tile(current),
              tile(
                null,
                title: 'Custom…',
                icon: Icons.tune_rounded,
                value: 'custom',
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    },
  );
  if (pick is RepeatChoice) return pick;
  if (pick == 'custom' && context.mounted) {
    final r = await showModalBottomSheet<Repeat>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CustomRepeat(start: current, due: d),
    );
    return r == null ? null : RepeatChoice(r);
  }
  return null;
}

class _CustomRepeat extends StatefulWidget {
  const _CustomRepeat({required this.start, required this.due});

  final Repeat? start;
  final DateTime due;

  @override
  State<_CustomRepeat> createState() => _CustomRepeatState();
}

class _CustomRepeatState extends State<_CustomRepeat> {
  late var _unit = widget.start?.unit ?? RepeatUnit.week;
  late var _every = widget.start?.every ?? 1;
  late final _days = {...?widget.start?.weekdays};
  late var _lastDay = widget.start?.day == -1;

  Repeat get _rule => switch (_unit) {
    RepeatUnit.week => Repeat(
      RepeatUnit.week,
      every: _every,
      weekdays: _days.isEmpty ? {widget.due.weekday} : _days,
    ),
    RepeatUnit.month => Repeat(
      RepeatUnit.month,
      every: _every,
      day: _lastDay ? -1 : widget.due.day,
    ),
    _ => Repeat(_unit, every: _every),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    const units = ['day', 'week', 'month', 'year'];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Custom repeat', style: text.titleLarge),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Every', style: text.titleMedium),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Fewer',
                  onPressed: _every > 1 ? () => setState(() => _every--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 40,
                  child: Text(
                    '$_every',
                    textAlign: TextAlign.center,
                    style: text.titleLarge,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'More',
                  onPressed: _every < 99
                      ? () => setState(() => _every++)
                      : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<RepeatUnit>(
              showSelectedIcon: false,
              segments: [
                for (final u in RepeatUnit.values)
                  ButtonSegment(
                    value: u,
                    label: Text(
                      _every == 1 ? units[u.index] : '${units[u.index]}s',
                    ),
                  ),
              ],
              selected: {_unit},
              onSelectionChanged: (v) => setState(() => _unit = v.first),
            ),
            if (_unit == RepeatUnit.week) ...[
              const SizedBox(height: 16),
              Text('On', style: text.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(
                        const [
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                          'Sun',
                        ][d - 1],
                      ),
                      selected:
                          _days.contains(d) ||
                          (_days.isEmpty && d == widget.due.weekday),
                      onSelected: (on) => setState(() {
                        if (_days.isEmpty) _days.add(widget.due.weekday);
                        on ? _days.add(d) : _days.remove(d);
                      }),
                    ),
                ],
              ),
            ],
            if (_unit == RepeatUnit.month) ...[
              const SizedBox(height: 12),
              RadioGroup<bool>(
                groupValue: _lastDay,
                onChanged: (v) => setState(() => _lastDay = v ?? false),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: false,
                      title: Text('On the ${ordinal(widget.due.day)}'),
                    ),
                    const RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      value: true,
                      title: Text('On the last day'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.repeat_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _rule.label(due: widget.due),
                    style: text.bodyLarge?.copyWith(color: scheme.primary),
                  ),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _rule),
                  child: const Text('Done'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
