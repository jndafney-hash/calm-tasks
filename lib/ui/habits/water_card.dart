import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/fill_level.dart';
import '../../core/habits.dart';
import '../../core/dates.dart';
import '../../core/habit_log.dart';
import '../../core/water.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../widgets/scroll_slosh.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';

/// Today's big card for a "glass" habit (water): a glass that fills as you
/// tap + Glass, with a ripple each time and a cheer at the goal.
/// Long-press for a note or a typed total.
class WaterCard extends StatelessWidget {
  const WaterCard({super.key, required this.habit, required this.day});

  final Habit habit;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(habit.color);
    final value = store.habits.valueOn(habit.id, day);
    final goal = habit.goal;
    final done = value >= goal;
    final left = goal - value;
    final unit = habit.unit.isEmpty ? 'glasses' : habit.unit;
    final stepLabel = habit.unit.isEmpty || habit.unit.startsWith('glass')
        ? 'Glass'
        : '${formatAmount(habit.step)} ${habit.unit}';

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: () => showLogSheet(context, habit, day),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.10),
                color.withValues(alpha: 0.02),
              ],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          child: Row(
            children: [
              Semantics(
                label:
                    '${habit.name}: ${formatAmount(value)} of ${formatAmount(goal)} $unit',
                child: WaterGlass(
                  fraction: goal <= 0 ? 0 : value / goal,
                  marks: goal / habit.step <= 12
                      ? (goal / habit.step).round()
                      : 0,
                  color: color,
                  width: 74,
                  height: 104,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.name.toUpperCase(),
                      style: text.labelMedium?.copyWith(
                        color: color,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => showWaterDay(context, habit, day),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: formatAmount(value),
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                            TextSpan(
                              text: ' / ${formatAmount(goal)} $unit',
                              style: text.titleMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        key: ValueKey(done),
                        done
                            ? value > goal
                                  ? 'Goal reached · ${formatAmount(value - goal)} extra'
                                  : 'Goal reached · nicely done'
                            : '${formatAmount(left)} to go',
                        style: text.bodyMedium?.copyWith(
                          color: done ? color : scheme.onSurfaceVariant,
                          fontWeight: done ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => habitTap(context, habit, day),
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              shape: const StadiumBorder(),
                              minimumSize: const Size(0, 46),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(stepLabel),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.outlined(
                          tooltip: 'Take one off',
                          onPressed: value > 0
                              ? () => takeOneOff(context, habit, day)
                              : null,
                          icon: const Icon(Icons.remove_rounded),
                        ),
                        IconButton(
                          tooltip: "Today's glasses",
                          onPressed: () => showWaterDay(context, habit, day),
                          icon: const Icon(Icons.edit_note_rounded),
                        ),
                      ],
                    ),
                    if (usesQuickAmounts(habit.unit))
                      _QuickAmounts(habit: habit, day: day, color: color),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Takes the last glass off, with Undo.
Future<void> takeOneOff(BuildContext context, Habit habit, DateTime day) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final last = store
      .entriesFor(habit.id, day: day)
      .where((e) => e.amount > 0)
      .firstOrNull;
  await store.undoLastAmount(habit, day);
  final total = store.habits.valueOn(habit.id, day);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 3),
        content: Text(
          '${habit.name}: ${formatAmount(total)} of ${formatAmount(habit.goal)}',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => last != null
              ? store.restoreEntry(last)
              : store.setHabitValue(habit.id, day, total + habit.step),
        ),
      ),
    );
}

/// Today's water, to fix mistakes: the total with − and +, and every
/// glass logged that day with its time, each with a delete button.
Future<void> showWaterDay(BuildContext context, Habit habit, DateTime day) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WaterDaySheet(habit: habit, day: day),
    );

class _WaterDaySheet extends StatefulWidget {
  const _WaterDaySheet({required this.habit, required this.day});

  final Habit habit;
  final DateTime day;

  @override
  State<_WaterDaySheet> createState() => _WaterDaySheetState();
}

class _WaterDaySheetState extends State<_WaterDaySheet> {
  // What the last delete took away, for the Undo bar in the sheet (a
  // snackbar would sit behind the sheet).
  List<HabitEntry>? _removed;
  var _removedRest = 0.0;
  var _removedLabel = '';

  Habit get habit => widget.habit;
  DateTime get day => widget.day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(habit.color);
    final h = store.habits.habit(habit.id) ?? habit;
    final value = store.habits.valueOn(h.id, day);
    final entries = store
        .entriesFor(h.id, day: day)
        .where((e) => e.amount != 0)
        .toList();
    final logged = entries.fold<double>(0, (a, e) => a + e.amount);
    final unit = h.unit.isEmpty ? 'glasses' : h.unit;
    final use24h = MediaQuery.of(context).alwaysUse24HourFormat;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          children: [
            Text(
              dayOf(day) == dayOf(store.now) ? '${h.name} · today' : h.name,
              style: text.titleLarge,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: _removed == null
                  ? const SizedBox(width: double.infinity)
                  : Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                      decoration: BoxDecoration(
                        color: scheme.inverseSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _removedLabel,
                              style: text.bodyMedium?.copyWith(
                                color: scheme.onInverseSurface,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _undo(store),
                            child: Text(
                              'Undo',
                              style: TextStyle(color: scheme.inversePrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Take one off',
                  iconSize: 28,
                  onPressed: value > 0
                      ? () => store.undoLastAmount(h, day)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                SizedBox(
                  width: 140,
                  child: Column(
                    children: [
                      Text(
                        formatAmount(value),
                        style: const TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'of ${formatAmount(h.goal)} $unit',
                        style: text.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Add one',
                  iconSize: 28,
                  style: IconButton.styleFrom(backgroundColor: color),
                  onPressed: () => store.tapHabit(h, day),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'LOGGED',
                    style: text.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                if (value > 0)
                  TextButton(
                    onPressed: () => _clear(context, store, h, entries, value),
                    child: const Text('Clear all'),
                  ),
              ],
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  value > 0
                      ? 'The total was typed in, not logged one by one. Use − to lower it.'
                      : 'Nothing logged yet.',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final e in entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.water_drop_rounded, color: color),
                title: Text(entrySummary(h, e)),
                subtitle: e.note.isEmpty ? null : Text(e.note),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatMinutes(
                        e.at.hour * 60 + e.at.minute,
                        use24h: use24h,
                      ),
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => _delete(context, store, e),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            if (entries.isNotEmpty && (value - logged).abs() > 0.001)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${formatAmount(value - logged)} more typed in by hand.',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(
    BuildContext context,
    TaskStore store,
    HabitEntry e,
  ) async {
    await store.deleteEntry(e);
    setState(() {
      _removed = [e];
      _removedRest = 0;
      _removedLabel = 'Removed ${entrySummary(habit, e).replaceFirst('+', '')}';
    });
  }

  Future<void> _clear(
    BuildContext context,
    TaskStore store,
    Habit h,
    List<HabitEntry> entries,
    double value,
  ) async {
    for (final e in entries) {
      await store.deleteEntry(e);
    }
    final rest = store.habits.valueOn(h.id, day);
    if (rest > 0) await store.setHabitValue(h.id, day, 0);
    setState(() {
      _removed = entries;
      _removedRest = rest;
      _removedLabel = 'Cleared ${h.name.toLowerCase()} for the day';
    });
  }

  Future<void> _undo(TaskStore store) async {
    final back = _removed ?? const [];
    final rest = _removedRest;
    setState(() => _removed = null);
    for (final e in back.reversed) {
      await store.restoreEntry(e);
    }
    if (rest > 0) {
      final now = store.habits.valueOn(habit.id, day);
      await store.setHabitValue(habit.id, day, now + rest);
    }
  }
}

/// A glass with water at [fraction] (0..1, more is full). The surface
/// sways gently all the time; adding water makes it rise with a small
/// overshoot, a splash of droplets, a choppy surface and bubbles; taking
/// it away lets it fall back with a ripple.
class WaterGlass extends StatefulWidget {
  const WaterGlass({
    super.key,
    required this.fraction,
    required this.color,
    this.marks = 0,
    this.width = 74,
    this.height = 104,
  });

  final double fraction;
  final Color color;

  /// Level marks up the side (one per glass), 0 for none.
  final int marks;
  final double width;
  final double height;

  @override
  State<WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<WaterGlass> with TickerProviderStateMixin {
  // One splash per change.
  late final _splash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
    // Phones in battery saver report "reduce motion", which would cut
    // this to a blink; it is short and the user wants to see it.
    animationBehavior: AnimationBehavior.preserve,
  );

  // A slow sway when the glass appears or changes, then it rests (a
  // forever-running animation would keep the screen redrawing).
  late final _sway = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
    animationBehavior: AnimationBehavior.preserve,
  );
  static final _testing = Platform.environment.containsKey('FLUTTER_TEST');

  late double _from = widget.fraction.clamp(0.0, 1.0);
  var _rising = true;

  /// Scrolling sloshes the water.
  late final _slosh = Slosh(this, () => setState(() {}));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _slosh.listen(ScrollSlosh.of(context));
    _swayAgain();
  }

  void _swayAgain() {
    if (_testing || _sway.isAnimating) return;
    // Whole cycles, so it ends where it began.
    _sway.repeat(count: 3);
  }

  @override
  void didUpdateWidget(WaterGlass old) {
    super.didUpdateWidget(old);
    if (old.fraction != widget.fraction) {
      _from = _level(old.fraction);
      _rising = widget.fraction > old.fraction;
      _splash.forward(from: 0);
      _swayAgain();
    }
  }

  double _level(double f) {
    final t = _splash.value;
    final target = f.clamp(0.0, 1.0);
    if (!_rising) {
      return _from + (target - _from) * Curves.easeOutCubic.transform(t);
    }
    // Rises past the mark a little, then settles (a soft spring).
    final e = 1 - math.pow(1 - t, 3).toDouble();
    final over = math.sin(t * math.pi * 1.6) * math.exp(-4 * t) * 0.07;
    return (_from +
            (target - _from) * e +
            over * (target - _from).abs().clamp(0.1, 1.0) * 3)
        .clamp(0.0, 1.06);
  }

  @override
  void dispose() {
    _splash.dispose();
    _sway.dispose();
    _slosh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: Listenable.merge([_splash, _sway]),
      builder: (context, _) {
        final t = _splash.value;
        return CustomPaint(
          size: Size(widget.width, widget.height),
          painter: _GlassPainter(
            level: _level(widget.fraction),
            chop: 1 - Curves.easeOut.transform(t),
            phase: _sway.value * math.pi * 2 + t * math.pi * 5 + _slosh.phase,
            tilt: _slosh.tilt,
            shake: _slosh.energy,
            splash: _rising && t < 1 ? t : -1,
            color: widget.color,
            marks: widget.marks,
          ),
        );
      },
    ),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter({
    required this.level,
    required this.chop,
    required this.phase,
    required this.splash,
    required this.color,
    required this.marks,
    this.tilt = 0,
    this.shake = 0,
  });

  /// From scrolling: lean of the surface (-1..1) and extra chop (0..1).
  final double tilt;
  final double shake;

  /// The share of the goal (0..1, a little over while it overshoots);
  /// drawn by amount, not height, since the glass widens upward.
  final double level;

  /// 1 right after a change, 0 when calm.
  final double chop;
  final double phase;

  /// 0–1 through a splash; < 0 none.
  final double splash;
  final Color color;
  final int marks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const inset = 3.0;
    final top = inset, bottom = h - inset;
    final topL = inset, topR = w - inset;
    final botL = w * 0.17, botR = w * 0.83;

    final glass = Path()
      ..moveTo(topL, top)
      ..lineTo(botL, bottom - 8)
      ..quadraticBezierTo(botL + 1, bottom, botL + 9, bottom)
      ..lineTo(botR - 9, bottom)
      ..quadraticBezierTo(botR - 1, bottom, botR, bottom - 8)
      ..lineTo(topR, top);
    final inside = Path.from(glass)..close();

    // A faint tint, so an empty glass still reads as a glass.
    canvas.drawPath(inside, Paint()..color = color.withValues(alpha: 0.07));

    final inner = top + 6;
    // Widths of the inside at the bottom and at the full line.
    final fullW =
        (topR - topL) - (topR - topL - (botR - botL)) * 6 / (bottom - top);
    double heightOf(double f) =>
        f <= 1 ? trapezoidHeightFor(f, botR - botL, fullW) : 1 + (f - 1);
    final surface = bottom - (bottom - inner) * heightOf(level);
    if (level > 0.001) {
      canvas.save();
      canvas.clipPath(inside);
      final amp = 2.6 + 3.4 * chop + 3 * shake;
      Path wave(double shift, double scale, double speed) {
        final p = Path()..moveTo(0, surface);
        for (var x = 0.0; x <= w; x += 2) {
          final a = x / w * math.pi * 2;
          final y =
              math.sin(a + phase * speed + shift) * amp * scale +
              math.sin(a * 2.3 - phase * 0.7 + shift) * amp * 0.25 * chop;
          p.lineTo(x, surface + y + sloshOffset(x, w, tilt, 9 * scale));
        }
        return p
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
      }

      // A paler wave behind, moving the other way, then the water.
      canvas.drawPath(
        wave(math.pi * 0.8, 0.9, -1),
        Paint()..color = color.withValues(alpha: 0.3),
      );
      canvas.drawPath(
        wave(0, 1, 1),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.5),
              color.withValues(alpha: 0.92),
            ],
          ).createShader(Rect.fromLTWH(0, surface, w, h - surface)),
      );

      // Bubbles rising, wobbling a little.
      if (splash >= 0) {
        final fade = 1 - splash;
        final bubble = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.75 * fade);
        for (var i = 0; i < 7; i++) {
          final start = bottom - 4 - (i % 3) * 5;
          final rise = ((splash * 1.5 + i * 0.14) % 1) * (start - surface);
          final y = start - rise;
          final x = w * (0.28 + 0.07 * i) + math.sin(splash * 9 + i) * 2;
          if (y > surface + 3) {
            canvas.drawCircle(Offset(x, y), 1.4 + (i % 3) * 0.8, bubble);
          }
        }
      }
      canvas.restore();

      // Droplets thrown up from the surface, falling back.
      if (splash >= 0 && splash < 0.45) {
        final t = splash / 0.45;
        final drop = Paint()..color = color.withValues(alpha: 0.8 * (1 - t));
        for (var i = 0; i < 5; i++) {
          final dx = (i - 2) * 5.5 * t * 1.4;
          final up = math.sin(t * math.pi) * (10 + (i % 3) * 5);
          canvas.drawCircle(
            Offset(w / 2 + dx, surface - up),
            1.8 - (i % 2) * 0.5,
            drop,
          );
        }
      }
    }

    // Level marks.
    if (marks > 1) {
      final mp = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < marks; i++) {
        final y = bottom - (bottom - inner) * heightOf(i / marks);
        final t = (y - top) / (bottom - top);
        final left = topL + (botL - topL) * t;
        canvas.drawLine(Offset(left + 4, y), Offset(left + 10, y), mp);
      }
    }

    // The glass itself and a highlight.
    canvas.drawPath(
      glass,
      Paint()
        ..color = color.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.74, top + 10),
      Offset(w * 0.69, bottom - 18),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlassPainter o) =>
      o.level != level ||
      o.chop != chop ||
      o.phase != phase ||
      o.splash != splash ||
      o.color != color ||
      o.tilt != tilt ||
      o.shake != shake ||
      o.marks != marks;
}

/// The quick amount buttons (16.9, 32, 64 by default) and ✎ to edit them.
class _QuickAmounts extends StatelessWidget {
  const _QuickAmounts({
    required this.habit,
    required this.day,
    required this.color,
  });

  final Habit habit;
  final DateTime day;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final amounts = parseQuickAmounts(store.pref('water_quick'));
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final a in amounts)
            ActionChip(
              visualDensity: VisualDensity.compact,
              shape: const StadiumBorder(),
              side: BorderSide(color: color.withValues(alpha: 0.4)),
              backgroundColor: color.withValues(alpha: 0.08),
              label: Text('+${formatAmount(a)}'),
              tooltip: 'Add ${formatAmount(a)} ${habit.unit}',
              onPressed: () => store.addEntry(habit, day, amount: a),
            ),
          IconButton(
            tooltip: 'Edit quick amounts',
            visualDensity: VisualDensity.compact,
            onPressed: () => editQuickAmounts(context),
            icon: const Icon(Icons.edit_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

/// The quick amounts (up to 4), shared by the Today card and the widget.
Future<void> editQuickAmounts(BuildContext context) async {
  final store = StoreScope.read(context);
  final habit = store.habits.active
      .where((h) => h.glass && usesQuickAmounts(h.unit))
      .firstOrNull;
  final unit = habit?.unit ?? 'oz';
  final now = parseQuickAmounts(store.pref('water_quick'));
  final fields = [
    for (var i = 0; i < maxQuickAmounts; i++)
      TextEditingController(text: i < now.length ? formatAmount(now[i]) : ''),
  ];
  final saved = await showDialog<List<double>>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Quick amounts'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              habit == null
                  ? 'These show when your water habit counts oz or ml '
                        '(not glasses). Change it in Habits.'
                  : 'Extra buttons on the water card and widget. '
                        'Leave a box empty to drop it.',
            ),
            const SizedBox(height: 12),
            for (final (i, f) in fields.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: f,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Button ${i + 1}',
                    suffixText: unit,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, defaultQuickAmounts),
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            parseQuickAmounts(
              fields
                  .map((f) => f.text)
                  .where((t) => t.trim().isNotEmpty)
                  .join(',')
                  .ifEmpty('none'),
            ),
          ),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  for (final f in fields) {
    f.dispose();
  }
  if (saved != null) {
    await store.setPref('water_quick', encodeQuickAmounts(saved));
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
