import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../store_scope.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';
import '../tags/tag_text.dart';
import '../widgets/bubble_card.dart';

/// Progress for a habit with fields: pick a field (or pace), see it over
/// the last logs, with best / average / total. Amount habits get daily
/// totals against the goal for the last two weeks.
class HabitProgress extends StatefulWidget {
  const HabitProgress({super.key, required this.habit});

  final Habit habit;

  @override
  State<HabitProgress> createState() => _HabitProgressState();
}

/// The id used for pace in the picker.
const _paceId = '_pace';

class _HabitProgressState extends State<HabitProgress> {
  String? _metric;

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    if (h.hasMeasures) return _fields(context, h);
    if (h.isAmount) return _amounts(context, h);
    return const SizedBox.shrink();
  }

  Widget _fields(BuildContext context, Habit h) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(h.color);
    final pace = Pace.of(h.measures);
    final numeric = h.measures.where((m) => m.isNumeric).toList();
    if (numeric.isEmpty) return const SizedBox.shrink();
    final metrics = <(String, String)>[
      for (final m in numeric) (m.id, m.name),
      if (pace != null) (_paceId, 'Pace'),
    ];
    final metric = metrics.any((x) => x.$1 == _metric)
        ? _metric!
        : metrics.first.$1;
    final measure = metric == _paceId
        ? null
        : numeric.firstWhere((m) => m.id == metric);

    // Oldest first, last 30 that have this value.
    final entries = store.entriesFor(h.id).reversed.toList();
    final points = <(DateTime, double)>[];
    for (final e in entries) {
      final v = measure == null ? pace!.secondsPer(e) : e.number(measure.id);
      if (v != null) points.add((e.day, v));
    }
    final shown = points.length > 30
        ? points.sublist(points.length - 30)
        : points;

    String fmt(double v) =>
        measure == null ? pace!.format(v) : formatMeasure(measure, v);

    final stats = <(String, String)>[];
    if (points.isNotEmpty) {
      final vals = points.map((p) => p.$2).toList();
      final avg = vals.reduce((a, b) => a + b) / vals.length;
      if (measure == null) {
        stats
          ..add(('Fastest', fmt(vals.reduce(math.min))))
          ..add(('Average', fmt(avg)))
          ..add(('Latest', fmt(vals.last)));
      } else {
        stats
          ..add(('Best', fmt(vals.reduce(math.max))))
          ..add(('Average', fmt(avg)))
          ..add(('Total', fmt(vals.reduce((a, b) => a + b))));
      }
    }

    return BubbleCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Progress', style: text.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, name) in metrics)
                  ChoiceChip(
                    label: Text(name),
                    showCheckmark: false,
                    selectedColor: color,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: id == metric ? Colors.white : scheme.onSurface,
                    ),
                    selected: id == metric,
                    onSelected: (_) => setState(() => _metric = id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (shown.length < 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    shown.isEmpty
                        ? 'Log a few times to see your progress here.'
                        : 'One more log and the chart starts.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              SizedBox(
                height: 150,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _LinePainter(
                    values: [for (final p in shown) p.$2],
                    color: color,
                    grid: scheme.outlineVariant,
                    // Lower is better for pace: draw it upside down.
                    invert: measure == null,
                  ),
                ),
              ),
            if (shown.length >= 2)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Text(
                      '${monthShort(shown.first.$1)} ${shown.first.$1.day}',
                      style: text.bodySmall,
                    ),
                    const Spacer(),
                    Text(
                      '${monthShort(shown.last.$1)} ${shown.last.$1.day}',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            if (stats.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (label, value) in stats)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            label,
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _amounts(BuildContext context, Habit h) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(h.color);
    final today = dayOf(store.now);
    final days = [
      for (var i = 13; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i),
    ];
    final values = [for (final d in days) store.habits.valueOn(h.id, d)];
    final avg = values.reduce((a, b) => a + b) / values.length;
    return BubbleCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Last 2 weeks', style: text.titleMedium),
                const Spacer(),
                Text(
                  'avg ${formatAmount(double.parse(avg.toStringAsFixed(1)))} ${h.unit}'
                      .trim(),
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 120,
              child: CustomPaint(
                size: Size.infinite,
                painter: _BarsPainter(
                  values: values,
                  goal: h.goal,
                  color: color,
                  track: color.withValues(alpha: 0.14),
                  goalColor: scheme.outline,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final d in days)
                  Expanded(
                    child: Text(
                      weekdayShort(d).substring(0, 1),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        color: daysBetween(d, today) == 0
                            ? color
                            : scheme.onSurfaceVariant,
                        fontWeight: daysBetween(d, today) == 0
                            ? FontWeight.w700
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.color,
    required this.grid,
    this.invert = false,
  });

  final List<double> values;
  final Color color;
  final Color grid;
  final bool invert;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.12;
    lo -= pad;
    hi += pad;
    const top = 8.0, bottom = 8.0;
    final h = size.height - top - bottom;
    Offset at(int i) {
      final x = values.length == 1
          ? size.width / 2
          : size.width * i / (values.length - 1);
      var f = (values[i] - lo) / (hi - lo);
      if (invert) f = 1 - f;
      return Offset(x, top + h * (1 - f));
    }

    final gp = Paint()
      ..color = grid.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + h * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gp);
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(path)
      ..lineTo(at(values.length - 1).dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    final dot = Paint()..color = color;
    final ring = Paint()..color = Colors.white;
    for (var i = 0; i < values.length; i++) {
      final last = i == values.length - 1;
      canvas.drawCircle(at(i), last ? 5.5 : 3.5, ring);
      canvas.drawCircle(at(i), last ? 4 : 2.5, dot);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) =>
      o.values != values || o.color != color || o.invert != invert;
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.values,
    required this.goal,
    required this.color,
    required this.track,
    required this.goalColor,
  });

  final List<double> values;
  final double goal;
  final Color color;
  final Color track;
  final Color goalColor;

  @override
  void paint(Canvas canvas, Size size) {
    final maxV = math.max(goal * 1.15, values.reduce(math.max));
    final slot = size.width / values.length;
    final w = slot * 0.56;
    for (var i = 0; i < values.length; i++) {
      final x = slot * i + (slot - w) / 2;
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 0, w, size.height),
        Radius.circular(w / 2),
      );
      canvas.drawRRect(r, Paint()..color = track);
      final hgt = size.height * (values[i] / maxV).clamp(0.0, 1.0);
      if (hgt > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, size.height - hgt, w, hgt),
            Radius.circular(w / 2),
          ),
          Paint()
            ..color = values[i] >= goal ? color : color.withValues(alpha: 0.55),
        );
      }
    }
    final gy = size.height * (1 - goal / maxV);
    final dash = Paint()
      ..color = goalColor
      ..strokeWidth = 1.2;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, gy), Offset(x + 4, gy), dash);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter o) =>
      o.values != values || o.goal != goal || o.color != color;
}

/// Every log of a habit, newest first, grouped by day. Tap one to edit.
class HabitLogList extends StatefulWidget {
  const HabitLogList({super.key, required this.habit});

  final Habit habit;

  @override
  State<HabitLogList> createState() => _HabitLogListState();
}

class _HabitLogListState extends State<HabitLogList> {
  var _limit = 20;

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(h.color);
    final all = store.entriesFor(h.id);
    final entries = all.take(_limit).toList();
    final today = dayOf(store.now);
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    final rows = <Widget>[];
    String? lastDay;
    for (final e in entries) {
      final key = dateKey(e.day);
      if (key != lastDay) {
        lastDay = key;
        final diff = daysBetween(e.day, today);
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              diff == 0
                  ? 'Today'
                  : diff == 1
                  ? 'Yesterday'
                  : '${weekdayName(e.day)}, ${monthShort(e.day)} ${e.day.day}',
              style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        );
      }
      final summary = entrySummary(h, e);
      rows.add(
        InkWell(
          onTap: () => showLogSheet(context, h, e.day, entry: e),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    formatMinutes(e.at.hour * 60 + e.at.minute, use24h: use24h),
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.isEmpty ? 'Done' : summary,
                        style: text.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (e.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: TagText(
                            e.note,
                            style: text.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return BubbleCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(child: Text('Log', style: text.titleMedium)),
                  TextButton.icon(
                    onPressed: () => showLogSheet(context, h, store.now),
                    icon: Icon(Icons.add_rounded, color: color),
                    label: Text('Add', style: TextStyle(color: color)),
                  ),
                ],
              ),
            ),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(
                  h.hasMeasures
                      ? 'Each time you log it (from Today or here) it shows '
                            'up here, with its note.'
                      : 'Notes you add when logging show up here. '
                            'Long-press the habit on Today to add one.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ...rows,
            if (all.length > _limit)
              Align(
                child: TextButton(
                  onPressed: () => setState(() => _limit += 30),
                  child: Text('Show more (${all.length - _limit})'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
