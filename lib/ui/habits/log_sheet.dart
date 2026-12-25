import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'amount_dialog.dart';
import 'habit_pickers.dart';
import 'habit_style.dart';
import '../tags/tag_text.dart';
import '../voice.dart';

/// Log [habit] on [day] (or edit [entry]): its fields, an amount for amount
/// habits, and a note. Pace shows as you type for distance + time.
Future<void> showLogSheet(
  BuildContext context,
  Habit habit,
  DateTime day, {
  HabitEntry? entry,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _LogSheet(habit: habit, day: day, entry: entry),
);

class _LogSheet extends StatefulWidget {
  const _LogSheet({required this.habit, required this.day, this.entry});

  final Habit habit;
  final DateTime day;
  final HabitEntry? entry;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  Habit get h => widget.habit;
  HabitEntry? get e => widget.entry;

  late final _amount = TextEditingController(
    text: formatAmount(e?.amount ?? (h.isAmount ? h.step : 0)),
  );
  late final _note = TagTextController(text: e?.note ?? '');
  late final Map<String, TextEditingController> _fields = {
    for (final m in h.measures) m.id: TextEditingController(text: _initial(m)),
  };

  String _initial(Measure m) {
    final v = e?.values[m.id];
    if (v == null) return '';
    if (m.type == MeasureType.text) return v.toString();
    final n = (v as num).toDouble();
    return m.type == MeasureType.duration ? formatDuration(n) : formatNumber(n);
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Field values as stored; null if one can't be read.
  Map<String, Object>? get _values {
    final out = <String, Object>{};
    for (final m in h.measures) {
      final t = _fields[m.id]!.text.trim();
      if (t.isEmpty) continue;
      switch (m.type) {
        case MeasureType.text:
          out[m.id] = t;
        case MeasureType.duration:
          final s = parseDuration(t);
          if (s == null) return null;
          out[m.id] = s;
        case MeasureType.number:
        case MeasureType.distance:
          final n = parseLooseNumber(t);
          if (n == null) return null;
          out[m.id] = n;
      }
    }
    return out;
  }

  /// [m]'s box has text that can't be read.
  bool _bad(Measure m) {
    final t = _fields[m.id]!.text.trim();
    if (t.isEmpty) return false;
    return switch (m.type) {
      MeasureType.text => false,
      MeasureType.duration => parseDuration(t) == null,
      _ => parseLooseNumber(t) == null,
    };
  }

  double get _amountValue =>
      h.isAmount ? parseLooseNumber(_amount.text) ?? -1 : 0;

  bool get _valid => _values != null && _amountValue >= 0;

  Future<void> _save() async {
    final values = _values;
    if (values == null) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    if (e == null) {
      await store.addEntry(
        h,
        widget.day,
        amount: _amountValue,
        values: values,
        note: _note.text,
      );
    } else {
      await store.updateEntry(
        e!,
        e!.copyWith(
          amount: _amountValue,
          values: values,
          note: _note.text.trim(),
        ),
      );
    }
    nav.pop();
  }

  void _bump(double by) {
    final v = (double.tryParse(_amount.text) ?? 0) + by;
    setState(() => _amount.text = formatAmount(v < 0 ? 0 : v));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(h.color);
    final store = StoreScope.of(context);
    final pace = Pace.of(h.measures);
    final values = _values;
    final preview = pace == null || values == null
        ? null
        : pace.secondsPer(
            HabitEntry(
              id: 0,
              habitId: h.id,
              day: widget.day,
              at: widget.day,
              values: values,
            ),
          );
    final today = daysBetween(widget.day, store.now) == 0;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(habitIcon(h), color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.name, style: text.titleLarge),
                      Text(
                        e != null
                            ? 'Edit log'
                            : today
                            ? 'Log for today'
                            : 'Log for ${weekdayName(widget.day)}, '
                                  '${monthShort(widget.day)} ${widget.day.day}',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (e != null)
                  IconButton(
                    tooltip: 'Delete this log',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await store.deleteEntry(e!);
                      nav.pop();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (h.isAmount) ...[
              Row(
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Less',
                    onPressed: () => _bump(-h.step),
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textAlign: TextAlign.center,
                      onChanged: (_) => setState(() {}),
                      style: text.headlineSmall,
                      decoration: boxedInput(
                        scheme,
                        '0',
                      ).copyWith(suffixText: h.unit.isEmpty ? null : h.unit),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    tooltip: 'More',
                    onPressed: () => _bump(h.step),
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (e == null)
                Align(
                  child: TextButton(
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      nav.pop();
                      await showAmountDialog(nav.context, h, widget.day);
                    },
                    child: const Text('Set the day’s total instead'),
                  ),
                ),
              const SizedBox(height: 4),
            ],
            for (final m in h.measures) ...[
              TextField(
                controller: _fields[m.id],
                keyboardType: switch (m.type) {
                  MeasureType.text => TextInputType.text,
                  MeasureType.duration => TextInputType.text,
                  _ => const TextInputType.numberWithOptions(decimal: true),
                },
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: m.name,
                  hintText: switch (m.type) {
                    MeasureType.duration => '30 min, 1h 20m or 25:30',
                    MeasureType.distance => '0.0',
                    _ => null,
                  },
                  // Say what's wrong instead of quietly greying out Log it.
                  errorText: _bad(m)
                      ? switch (m.type) {
                          MeasureType.duration =>
                            'Try 30 min, 1h 20m, or 25:30',
                          _ => 'Type a number, like 3.1',
                        }
                      : null,
                  suffixText: m.type == MeasureType.duration || m.unit.isEmpty
                      ? null
                      : m.unit,
                  prefixIcon: Icon(measureIcon(m.type), color: color),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (preview != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(Icons.speed_rounded, color: color, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '${pace!.format(preview)}  ·  '
                      '${pace.formatSpeed(3600 / preview)}',
                      style: text.titleSmall,
                    ),
                  ],
                ),
              ),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _note),
                labelText: 'Note',
                hintText: 'How did it go? #tags work here',
                alignLabelWithHint: true,
              ),
            ),
            TagSuggestions(
              controller: _note,
              padding: const EdgeInsets.only(top: 4),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _valid ? _save : null,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              child: Text(e == null ? 'Log it' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
