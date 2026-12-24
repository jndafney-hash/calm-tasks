import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/goals.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../../data/goals.dart';
import '../../data/task_store.dart';
import '../settings/test_run_link.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import 'habit_detail_screen.dart';
import 'habit_style.dart';
import 'habit_widgets.dart';
import 'goal_board.dart';
import 'goal_checkins.dart';

/// Goals' accent: the board's warm brown (build 213; was forest green).
const goalGreen = Color(0xFF8A5A2B);

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

List<({int id, String name, int color})> _cats(TaskStore store) => [
  for (final c in store.categories) (id: c.id, name: c.name, color: c.color),
];

/// The Goals tab: a cork board with a pinned note per goal, the goals'
/// inspiration photos taped between them, and today's quote.
class GoalsSection extends StatelessWidget {
  const GoalsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = GoalStore.of(store);
    return ListenableBuilder(
      listenable: goals,
      builder: (context, _) {
        final today = dayOf(store.now);
        final active = goals.active;
        final done = [
          for (final g in goals.goals)
            if (g.done) g,
        ];
        final due = active.where((g) => g.checkInDue(today)).length;
        final dark = Theme.of(context).brightness == Brightness.dark;
        void add() => Navigator.of(context).push(GoalEditor.route());

        // Lay the notes out two to a row; a goal with a trend line gets a
        // whole row. A goal's first inspiration photo is taped after it.
        final tiles = <(Widget, bool)>[];
        for (final g in active) {
          tiles.add((
            _BoardNote(goal: g, today: today),
            g.checkIns.length >= 2,
          ));
          final photo = g.inspiration.where(isImagePath).firstOrNull;
          if (photo != null) {
            tiles.add((
              Polaroid(
                key: ValueKey('board-photo-${g.id}'),
                tilt: tiltOf('${g.id}-photo', max: 3),
                caption: g.name,
                onTap: () => Navigator.of(context).push(GoalScreen.route(g.id)),
                child: Image.file(
                  File(photo),
                  fit: BoxFit.cover,
                  cacheWidth: 400,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              false,
            ));
          }
        }
        tiles.add((
          _AddNote(
            label: active.isEmpty
                ? 'Set a goal (weigh 180 lb, run a 5K…)'
                : 'Pin a goal',
            onTap: add,
          ),
          active.isEmpty,
        ));
        for (final g in done) {
          tiles.add((
            Opacity(
              opacity: 0.6,
              child: _BoardNote(goal: g, today: today),
            ),
            false,
          ));
        }
        final rows = <Widget>[];
        var i = 0;
        while (i < tiles.length) {
          final (w, wide) = tiles[i];
          if (wide || i + 1 >= tiles.length || tiles[i + 1].$2) {
            rows.add(
              wide
                  ? w
                  : Row(
                      children: [
                        Expanded(child: w),
                        const Spacer(),
                      ],
                    ),
            );
            i++;
          } else {
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: w),
                  const SizedBox(width: 16),
                  Expanded(child: tiles[i + 1].$1),
                ],
              ),
            );
            i += 2;
          }
        }
        return Column(
          key: const ValueKey('goals-panel'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 0, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'My board',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          active.isEmpty
                              ? 'What your habits are building toward'
                              : [
                                  '${active.length} in progress',
                                  if (due > 0)
                                    '$due check-in${due == 1 ? '' : 's'} due',
                                ].join(' · '),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: dark ? const Color(0xFFE0C29A) : goalGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('goal-new'),
                    style: TextButton.styleFrom(foregroundColor: goalGreen),
                    onPressed: add,
                    icon: const Icon(Icons.push_pin_rounded, size: 18),
                    label: const Text('Pin a goal'),
                  ),
                ],
              ),
            ),
            CorkBoard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in rows) ...[r, const SizedBox(height: 18)],
                  if (active.isNotEmpty)
                    GoalQuoteCard(name: active.first.name, compact: true),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "+ Pin a goal": a dashed spot on the cork.
class _AddNote extends StatelessWidget {
  const _AddNote({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark ? const Color(0xFFF0E2C8) : const Color(0xFF5A4220);
    return Material(
      color: Colors.white.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(color: c.withValues(alpha: 0.6), width: 1.6),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 84),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 18, color: c),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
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

/// One goal's pinned note. Tap opens its board (the note zooms up); hold
/// and drop it on another note to move it there.
class _BoardNote extends StatelessWidget {
  const _BoardNote({required this.goal, required this.today});
  final HabitGoal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final goals = GoalStore.of(StoreScope.read(context));
    final note = GoalCard(goal: g, today: today);
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != g.id,
      onAcceptWithDetails: (d) {
        HapticFeedback.mediumImpact();
        goals.move(d.data, g.id);
      },
      builder: (context, hover, _) => AnimatedScale(
        scale: hover.isNotEmpty ? 1.05 : 1,
        duration: const Duration(milliseconds: 160),
        child: LongPressDraggable<String>(
          data: g.id,
          hapticFeedbackOnStart: true,
          feedback: LayoutBuilder(
            builder: (_, _) => Material(
              type: MaterialType.transparency,
              child: SizedBox(
                width: 170,
                child: Transform.scale(scale: 1.06, child: note),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: note),
          child: note,
        ),
      ),
    );
  }
}

/// The note itself: name, where you are, milestone dots, progress bar,
/// a trend line once there are check-ins, and the Check-in due tag.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, required this.today});
  final HabitGoal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final c = g.done ? const Color(0xFF9E9E9E) : goalColor(g);
    return Hero(
      tag: 'goal-note-${g.id}',
      flightShuttleBuilder: (_, _, _, _, _) => Material(
        color: paperOf(context, c),
        borderRadius: BorderRadius.circular(4),
        elevation: 4,
      ),
      child: PaperNote(
        key: ValueKey('goal-${g.id}'),
        paper: paperOf(context, c),
        pin: c,
        tilt: tiltOf(g.id),
        onTap: () => Navigator.of(context).push(GoalScreen.route(g.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    g.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                ),
                if (g.measurable && !g.done)
                  SizedBox(
                    width: 28,
                    height: 24,
                    child: IconButton(
                      key: ValueKey('goal-update-${g.id}'),
                      tooltip: 'Update progress',
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      color: c,
                      onPressed: () => checkInDialog(context, g),
                      icon: const Icon(Icons.trending_up_rounded),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              g.done ? '✓ Done' : goalLine(g, today),
              style: TextStyle(color: faintInkOf(context)),
            ),
            if (g.milestones.isNotEmpty && g.measurable) ...[
              const SizedBox(height: 6),
              MilestoneDots(goal: g),
            ],
            if (g.checkIns.length >= 2 && !g.done) ...[
              const SizedBox(height: 6),
              SizedBox(
                height: 26,
                child: TrendLine(goal: g, color: c),
              ),
            ],
            if (g.measurable) ...[
              const SizedBox(height: 8),
              NoteBar(value: g.progress, color: c),
            ],
            if (!g.done && g.checkInDue(today))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: const Color(0xFFC96F4A),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    key: ValueKey('goal-due-${g.id}'),
                    customBorder: const StadiumBorder(),
                    onTap: () => showGoalCheckIn(context, g),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      child: Text(
                        'Check-in due',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _reachedLabel(DateTime? d) =>
    d == null ? 'Reached 🎉' : 'Reached ${monthShort(d)} ${d.day} 🎉';

/// "Next milestone: 195 lb · 3 to go" / "2 of 3 milestones".
String _nextLine(HabitGoal g) {
  if (!g.measurable || g.milestones.isEmpty) return '';
  final u = g.unit.isEmpty ? '' : ' ${g.unit}';
  final n = g.nextMilestone;
  final done = g.milestones.where(g.reached).length;
  if (n == null) return 'All ${g.milestones.length} milestones reached 🎉';
  final left = (n.value - (g.current ?? g.start!)).abs();
  return 'Next: ${_num(n.value)}$u${n.name.isEmpty ? '' : ' (${n.name})'}'
      ' · ${_num(left)}$u to go · $done/${g.milestones.length} done';
}

/// "192 lb now · 12 to go · by Jun 1" / "Set a target".
String goalLine(HabitGoal g, DateTime today) {
  if (!g.measurable) return 'Set where you start and your target';
  final u = g.unit.isEmpty ? '' : ' ${g.unit}';
  final left = g.left!;
  return [
    '${_num(g.current!)}$u now',
    if (left == 0) 'reached!' else '${_num(left)}$u to go',
    if (g.due != null) 'by ${monthShort(g.due!)} ${g.due!.day}',
  ].join(' · ');
}

class _WeekPill extends StatelessWidget {
  const _WeekPill(this.w);
  final WeekLine w;

  @override
  Widget build(BuildContext context) {
    final c = Color(w.color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Text(
        '${w.label} ${w.daysDone}/${w.daysSoFar} days',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Check-ins over time, with the target as a dashed line.
class TrendLine extends StatelessWidget {
  const TrendLine({
    super.key,
    required this.goal,
    required this.color,
    this.labels = false,
  });
  final HabitGoal goal;
  final Color color;
  final bool labels;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _TrendPainter(goal, color, Theme.of(context).colorScheme.outline),
  );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.g, this.color, this.muted);
  final HabitGoal g;
  final Color color;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = g.checkIns;
    if (pts.length < 2) return;
    final vals = [for (final p in pts) p.value, ?g.target, ?g.start];
    var lo = vals.reduce(math.min), hi = vals.reduce(math.max);
    if (hi == lo) hi = lo + 1;
    final t0 = pts.first.day, t1 = pts.last.day;
    final span = math.max(1, daysBetween(t0, t1));
    Offset at(DateTime d, double v) => Offset(
      size.width * daysBetween(t0, d) / span,
      size.height - 3 - (size.height - 6) * (v - lo) / (hi - lo),
    );
    if (g.target != null) {
      final y = at(t0, g.target!).dy;
      final dash = Paint()
        ..color = muted.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(x + 3, y), dash);
      }
    }
    final path = Path()
      ..moveTo(at(t0, pts.first.value).dx, at(t0, pts.first.value).dy);
    for (final p in pts.skip(1)) {
      final o = at(p.day, p.value);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final last = at(pts.last.day, pts.last.value);
    canvas.drawCircle(last, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.g != g || old.color != color;
}

/// Ask for today's reading.
Future<void> checkInDialog(BuildContext context, HabitGoal g) async {
  final c = TextEditingController(
    text: g.current == null ? '' : _num(g.current!),
  );
  final v = await showDialog<double>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Update progress: ${g.name}'),
      content: TextField(
        key: const ValueKey('checkin-value'),
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: 'Today', suffixText: g.unit),
        onSubmitted: (t) => Navigator.pop(d, parseLooseNumber(t)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, parseLooseNumber(c.text)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  Future<void>.delayed(const Duration(milliseconds: 400), c.dispose);
  if (v == null || !context.mounted) return;
  final before = g.current;
  await GoalStore.of(StoreScope.read(context)).checkIn(g.id, v);
  if (!context.mounted) return;
  final won = g.passed(before, v);
  final u = g.unit.isEmpty ? '' : ' ${g.unit}';
  if (won.target) {
    await celebrate(context, 'Goal reached!', '${g.name} · ${_num(v)}$u');
  } else if (won.milestones.isNotEmpty) {
    final m = won.milestones.last;
    final next = g
        .copyWith(checkIns: [...g.checkIns, CheckIn(DateTime.now(), v)])
        .nextMilestone;
    await celebrate(
      context,
      won.milestones.length == 1
          ? 'Milestone reached!'
          : '${won.milestones.length} milestones reached!',
      [
        '${_num(m.value)}$u${m.name.isEmpty ? '' : ' · ${m.name}'}',
        if (next != null) 'Next up: ${_num(next.value)}$u',
      ].join('\n'),
    );
  }
}

/// A small, happy pop-up for a win: a bouncy 🎉 and a few sparkles
/// that float up once.
Future<void> celebrate(BuildContext context, String title, String sub) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (context, _, _) => _Celebration(title: title, sub: sub),
      transitionBuilder: (context, a, _, child) => ScaleTransition(
        scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
        child: FadeTransition(opacity: a, child: child),
      ),
    );

class _Celebration extends StatefulWidget {
  const _Celebration({required this.title, required this.sub});
  final String title;
  final String sub;

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const sparks = ['✨', '🎉', '⭐', '✨', '🌟', '🎊'];
    return Center(
      child: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: 300,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Sparkles drift up and fade, once.
              for (final (i, e) in sparks.indexed)
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) {
                    final t = Curves.easeOut.transform(_c.value);
                    final x =
                        math.cos(i / sparks.length * 2 * math.pi) * 110 * t;
                    final y = -40 - 90 * t + math.sin(i * 1.7) * 30 * t;
                    return Transform.translate(
                      offset: Offset(x, y),
                      child: Opacity(
                        opacity: (1 - t).clamp(0.0, 1.0),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  },
                ),
              Container(
                width: 260,
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: goalGreen.withValues(alpha: 0.25),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🎉', style: TextStyle(fontSize: 44)),
                    const SizedBox(height: 6),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.sub,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: goalGreen,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Yay!'),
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
}

/// Asks for a milestone: the number, and an optional name.
Future<Milestone?> milestoneDialog(BuildContext context, HabitGoal g) async {
  final v = TextEditingController();
  final n = TextEditingController();
  final m = await showDialog<Milestone>(
    context: context,
    builder: (d) {
      void done() {
        final x = parseLooseNumber(v.text);
        Navigator.pop(d, x == null ? null : Milestone(x, n.text.trim()));
      }

      return AlertDialog(
        title: const Text('Add a milestone'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('milestone-value'),
              controller: v,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'At',
                hintText: g.measurable ? _num((g.start! + g.target!) / 2) : '',
                suffixText: g.unit,
              ),
            ),
            TextField(
              key: const ValueKey('milestone-name'),
              controller: n,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Name (optional)',
                hintText: 'Halfway there',
              ),
              onSubmitted: (_) => done(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: done, child: const Text('Add')),
        ],
      );
    },
  );
  Future<void>.delayed(const Duration(milliseconds: 400), () {
    v.dispose();
    n.dispose();
  });
  return m;
}

/// A bar from start to target with a dot at each milestone (filled once
/// reached).
class MilestoneBar extends StatelessWidget {
  const MilestoneBar({super.key, required this.goal, this.height = 8});
  final HabitGoal goal;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final dot = height + 8;
        return SizedBox(
          height: dot,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(height),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: g.progress),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: height,
                    color: goalGreen,
                    backgroundColor: goalGreen.withValues(alpha: 0.15),
                  ),
                ),
              ),
              for (final m in g.sortedMilestones)
                Positioned(
                  left: (w * g.placeOf(m) - dot / 2).clamp(0, w - dot),
                  child: Tooltip(
                    message: _num(m.value),
                    child: Container(
                      width: dot,
                      height: dot,
                      decoration: BoxDecoration(
                        color: g.reached(m) ? goalGreen : scheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: goalGreen, width: 2),
                      ),
                      child: g.reached(m)
                          ? const Icon(
                              Icons.check_rounded,
                              size: 10,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A goal's own board: its note grown into the header with the ring,
/// milestones as tags on a string, inspiration taped up, check-ins, the
/// habits that feed it, and every progress update, all on cork.
class GoalScreen extends StatelessWidget {
  const GoalScreen({super.key, required this.id});
  final String id;

  static Route<void> route(String id) => PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (_, _, _) => GoalScreen(id: id),
    transitionsBuilder: (_, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = GoalStore.of(store);
    return ListenableBuilder(
      listenable: goals,
      builder: (context, _) {
        final g = goals.goal(id);
        if (g == null) {
          return const Scaffold(body: Center(child: Text('Goal not found')));
        }
        final dark = Theme.of(context).brightness == Brightness.dark;
        final today = dayOf(store.now);
        final c = goalColor(g);
        final habits = g.habitsIn(store.habits);
        final week = weekSummary(
          g,
          store.habits,
          _cats(store),
          today,
          firstWeekday: firstWeekdayOf(context),
        );
        final ink = inkOf(context);
        final faint = faintInkOf(context);
        return Scaffold(
          backgroundColor: dark
              ? const Color(0xFF1F1B16)
              : const Color(0xFFF6F1E7),
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: dark ? const Color(0xFFE0C29A) : goalGreen,
            title: const Text('Goal'),
            actions: [
              IconButton(
                tooltip: 'Edit goal',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () =>
                    Navigator.of(context).push(GoalEditor.route(g.id)),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (v) async {
                  final nav = Navigator.of(context);
                  if (v == 'done') {
                    await goals.update(g.copyWith(done: !g.done));
                  } else if (v == 'delete') {
                    await goals.remove(g.id);
                    nav.pop();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'done',
                    child: Text(g.done ? 'Not done yet' : 'Mark reached'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete goal'),
                  ),
                ],
              ),
            ],
          ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: goalGreen,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            onPressed: () => checkInDialog(context, g),
            icon: const Icon(Icons.trending_up_rounded),
            label: const Text('Update progress'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 120),
            children: [
              CorkBoard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The note from the board, grown up.
                    Hero(
                      tag: 'goal-note-${g.id}',
                      flightShuttleBuilder: (_, _, _, _, _) => Material(
                        color: paperOf(context, c),
                        borderRadius: BorderRadius.circular(4),
                        elevation: 4,
                      ),
                      child: PaperNote(
                        key: const ValueKey('goal-hero'),
                        paper: paperOf(context, c),
                        pin: c,
                        tilt: -0.014,
                        padding: const EdgeInsets.fromLTRB(16, 20, 14, 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.name,
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: ink,
                                      height: 1.15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    goalLine(g, today),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: ink,
                                    ),
                                  ),
                                  if (g.measurable) ...[
                                    Text(
                                      '${_num(g.start!)} → ${_num(g.target!)} ${g.unit}'
                                          .trim(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: faint,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    NoteBar(value: g.progress, color: c),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            ProgressRing(
                              value: g.progress,
                              color: c,
                              size: 70,
                              stroke: 7,
                              child: Text(
                                g.measurable
                                    ? '${(g.progress * 100).round()}%'
                                    : '–',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (g.measurable) ...[
                      CorkLabel(
                        'Milestones',
                        trailing: _CorkButton(
                          key: const ValueKey('add-milestone'),
                          icon: Icons.flag_rounded,
                          label: 'Add',
                          onTap: () async {
                            final m = await milestoneDialog(context, g);
                            if (m != null) {
                              await goals.update(
                                g.copyWith(milestones: [...g.milestones, m]),
                              );
                            }
                          },
                        ),
                      ),
                      if (g.milestones.isEmpty)
                        PaperNote(
                          child: Text(
                            'Smaller wins on the way. Add one, like '
                                    '${_num((g.start! + g.target!) / 2)} ${g.unit}'
                                .trim(),
                          ),
                        )
                      else ...[
                        _MilestoneString(goal: g, color: c),
                        if (_nextLine(g).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 2),
                            child: Text(
                              _nextLine(g),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: dark
                                    ? const Color(0xFFF0E2C8)
                                    : const Color(0xFF4A3520),
                              ),
                            ),
                          ),
                      ],
                    ],
                    const SizedBox(height: 8),
                    _Slip(child: InspirationStrip(goal: g)),
                    const SizedBox(height: 14),
                    GoalQuoteCard(name: g.name),
                    const CorkLabel('Feeds this goal'),
                    _Slip(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'This week',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (week.isEmpty)
                            Text(
                              'No habits linked yet. Tap Edit to pick the '
                              'categories (Nutrition, Exercise…) that get you '
                              'there.',
                              style: TextStyle(color: faint),
                            )
                          else
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [for (final w in week) _WeekPill(w)],
                            ),
                          if (habits.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Habits · ${habits.length}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                            for (final h in habits)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: BubbleIcon(
                                  icon: habitIcon(h),
                                  color: Color(h.color),
                                  size: 32,
                                ),
                                title: Text(
                                  h.name,
                                  style: TextStyle(color: ink),
                                ),
                                subtitle: Text(
                                  repeatLabel(h),
                                  style: TextStyle(color: faint),
                                ),
                                trailing: Icon(
                                  store.habits.doneOn(h, today)
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: store.habits.doneOn(h, today)
                                      ? Color(h.color)
                                      : faint,
                                ),
                                onTap: () =>
                                    Navigator.of(context)
                                        .push(HabitDetailScreen.route(h.id)),
                              ),
                          ],
                        ],
                      ),
                    ),
                    const CorkLabel('Check-ins'),
                    _Slip(child: CheckInSection(goal: g)),
                    if (g.checkIns.length >= 2) ...[
                      const CorkLabel('Trend'),
                      _Slip(
                        child: SizedBox(
                          height: 110,
                          child: TrendLine(goal: g, color: c),
                        ),
                      ),
                    ],
                    if (g.checkIns.isNotEmpty) ...[
                      const CorkLabel('Progress updates'),
                      for (final u in g.checkIns.reversed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: PaperNote(
                            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                            child: Row(
                              children: [
                                Text(
                                  '${_num(u.value)} ${g.unit}'.trim(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${weekdayShort(u.day)}, ${monthShort(u.day)} ${u.day.day}',
                                  style: TextStyle(color: faint),
                                ),
                                IconButton(
                                  tooltip: 'Remove check-in',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  color: faint,
                                  onPressed: () =>
                                      goals.removeCheckIn(g.id, u.day),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              TestRunLink(page: 'Habits · Goal'),
            ],
          ),
        );
      },
    );
  }
}

/// A flat cream slip that holds a whole section.
class _Slip extends StatelessWidget {
  const _Slip({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => PaperNote(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
    child: Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme
            .apply(bodyColor: inkOf(context), displayColor: inkOf(context)),
      ),
      child: child,
    ),
  );
}

/// A small text button on the cork ("+ Add").
class _CorkButton extends StatelessWidget {
  const _CorkButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PaperNote(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    onTap: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: goalGreen),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

/// Milestones hung as paper tags on a dashed string; reached ones are
/// filled in the goal's color. Tap a tag to see it or take it down.
class _MilestoneString extends StatelessWidget {
  const _MilestoneString({required this.goal, required this.color});
  final HabitGoal goal;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final goals = GoalStore.of(StoreScope.read(context));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final string = dark ? const Color(0xFFBFA27A) : const Color(0xFF7A5A30);
    final ms = g.sortedMilestones;
    final last = ms.isEmpty ? null : ms.last;
    Widget tag(Milestone m) {
      final hit = g.reached(m);
      final label = [
        if (hit) '✓',
        if (!hit && identical(m, last) && g.target == m.value) '🏁',
        '${_num(m.value)} ${g.unit}'.trim(),
      ].join(' ');
      return PaperNote(
        key: ValueKey('milestone-${_num(m.value)}'),
        paper: hit ? color : null,
        pin: string,
        tilt: tiltOf('${g.id}-${m.value}', max: 3),
        padding: const EdgeInsets.fromLTRB(9, 12, 9, 6),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (sheet) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: Icon(
                    hit ? Icons.emoji_events_rounded : Icons.flag_outlined,
                    color: color,
                  ),
                  title: Text(
                    [
                      '${_num(m.value)} ${g.unit}'.trim(),
                      if (m.name.isNotEmpty) m.name,
                    ].join(' · '),
                  ),
                  subtitle: Text(
                    hit
                        ? _reachedLabel(g.reachedOn(m))
                        : '${_num((m.value - (g.current ?? g.start!)).abs())} ${g.unit} to go'
                              .trim(),
                  ),
                ),
                ListTile(
                  key: const ValueKey('milestone-remove'),
                  leading: const Icon(Icons.close_rounded),
                  title: const Text('Remove milestone'),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    goals.update(
                      g.copyWith(milestones: [...g.milestones]..remove(m)),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        child: Text(
          m.name.isEmpty ? label : '$label\n${m.name}',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: hit ? Colors.white : null,
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 6,
          child: CustomPaint(
            size: const Size(double.infinity, 2),
            painter: _Dashes(string),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Wrap(
            spacing: 10,
            runSpacing: 14,
            children: [for (final m in ms) tag(m)],
          ),
        ),
      ],
    );
  }
}

class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// New or edit: name, unit, start → target, by when, and its habits
/// (whole categories, plus single habits).
class GoalEditor extends StatefulWidget {
  const GoalEditor({super.key, this.id});
  final String? id;

  static Route<void> route([String? id]) =>
      MaterialPageRoute(builder: (_) => GoalEditor(id: id));

  @override
  State<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<GoalEditor> {
  late final GoalStore _goals = GoalStore.of(StoreScope.read(context));
  late final HabitGoal? _was = widget.id == null
      ? null
      : _goals.goal(widget.id!);
  late final _name = TextEditingController(text: _was?.name ?? '');
  late final _unit = TextEditingController(text: _was?.unit ?? '');
  late final _start = TextEditingController(
    text: _was?.start == null ? '' : _num(_was!.start!),
  );
  late final _target = TextEditingController(
    text: _was?.target == null ? '' : _num(_was!.target!),
  );
  late DateTime? _due = _was?.due;
  late final Set<int> _cats = {...?_was?.categoryIds};
  late final Set<int> _habits = {...?_was?.habitIds};
  late List<Milestone> _milestones = [...?_was?.milestones];

  @override
  void dispose() {
    for (final c in [_name, _unit, _start, _target]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (name.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Give the goal a name first')),
      );
      return;
    }
    final nav = Navigator.of(context);
    final g = HabitGoal(
      id: _was?.id ?? '',
      name: name,
      unit: _unit.text.trim(),
      start: parseLooseNumber(_start.text),
      target: parseLooseNumber(_target.text),
      due: _due,
      categoryIds: _cats.toList(),
      habitIds: _habits.toList(),
      checkIns: _was?.checkIns ?? const [],
      milestones: _milestones,
      done: _was?.done ?? false,
      created: _was?.created,
    );
    if (_was == null) {
      await _goals.add(g);
    } else {
      await _goals.update(g);
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final cats = store.categories;
    final others = [
      for (final h in store.habits.active)
        if (!_cats.contains(h.categoryId)) h,
    ];
    InputDecoration box(String label, String hint) => InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(_was == null ? 'New goal' : 'Edit goal'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          TextField(
            key: const ValueKey('goal-name'),
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            decoration: box('Goal', 'Weigh 180 lb'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('goal-start'),
                  controller: _start,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: box('Start', '200'),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward_rounded),
              ),
              Expanded(
                child: TextField(
                  key: const ValueKey('goal-target'),
                  controller: _target,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: box('Target', '180'),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 84,
                child: TextField(
                  key: const ValueKey('goal-unit'),
                  controller: _unit,
                  decoration: box('Unit', 'lb'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ActionChip(
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.event_rounded, size: 16),
                  label: Text(
                    _due == null
                        ? 'By when? (optional)'
                        : 'By ${monthShort(_due!)} ${_due!.day}, ${_due!.year}',
                  ),
                  onPressed: () async {
                    final now = store.now;
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _due ?? now.add(const Duration(days: 90)),
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 10),
                    );
                    if (d != null) setState(() => _due = d);
                  },
                ),
                if (_due != null)
                  IconButton(
                    tooltip: 'No date',
                    onPressed: () => setState(() => _due = null),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('Milestones', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            'Smaller wins on the way: you get a little celebration at each.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in _milestones)
                InputChip(
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.flag_rounded, size: 16),
                  label: Text(
                    [
                      '${_num(m.value)} ${_unit.text.trim()}'.trim(),
                      if (m.name.isNotEmpty) m.name,
                    ].join(' · '),
                  ),
                  onDeleted: () =>
                      setState(() => _milestones = [..._milestones]..remove(m)),
                ),
              ActionChip(
                key: const ValueKey('editor-add-milestone'),
                shape: const StadiumBorder(),
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add a milestone'),
                onPressed: () async {
                  final m = await milestoneDialog(
                    context,
                    HabitGoal(
                      id: '',
                      name: '',
                      unit: _unit.text.trim(),
                      start: parseLooseNumber(_start.text),
                      target: parseLooseNumber(_target.text),
                    ),
                  );
                  if (m != null) {
                    setState(() => _milestones = [..._milestones, m]);
                  }
                },
              ),
              if (_milestones.isEmpty &&
                  parseLooseNumber(_start.text) != null &&
                  parseLooseNumber(_target.text) != null)
                ActionChip(
                  key: const ValueKey('editor-split-milestones'),
                  shape: const StadiumBorder(),
                  avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('Split into 4'),
                  onPressed: () {
                    final a = parseLooseNumber(_start.text)!;
                    final b = parseLooseNumber(_target.text)!;
                    setState(
                      () => _milestones = [
                        for (var i = 1; i <= 3; i++)
                          Milestone(
                            double.parse(
                              (a + (b - a) * i / 4).toStringAsFixed(1),
                            ),
                            ['A quarter there', 'Halfway', 'Almost there'][i -
                                1],
                          ),
                      ],
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Categories that get you there',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            'Every habit in them counts, new ones too.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 8),
          if (cats.isEmpty)
            Text(
              'No categories yet. Make some in Habits › ⋮ › Categories.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in cats)
                FilterChip(
                  shape: const StadiumBorder(),
                  label: Text(c.name),
                  avatar: CircleAvatar(
                    radius: 6,
                    backgroundColor: Color(c.color),
                  ),
                  selected: _cats.contains(c.id),
                  onSelected: (v) =>
                      setState(() => v ? _cats.add(c.id) : _cats.remove(c.id)),
                ),
            ],
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Single habits',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              'From other categories.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final h in others)
                  FilterChip(
                    shape: const StadiumBorder(),
                    avatar: Icon(habitIcon(h), size: 16, color: Color(h.color)),
                    label: Text(h.name),
                    selected: _habits.contains(h.id),
                    onSelected: (v) => setState(
                      () => v ? _habits.add(h.id) : _habits.remove(h.id),
                    ),
                  ),
              ],
            ),
          ],
          TestRunLink(page: 'Habits · Goal editor'),
        ],
      ),
    );
  }
}
