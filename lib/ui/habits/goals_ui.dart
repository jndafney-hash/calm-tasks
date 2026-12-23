import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/goals.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../../data/goals.dart';
import '../../data/task_store.dart';
import '../settings/test_run_link.dart';
import '../store_scope.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';
import 'habit_detail_screen.dart';
import 'habit_style.dart';
import 'habit_widgets.dart';
import 'goal_checkins.dart';

/// Goals: deep forest green, as before.
const goalGreen = Color(0xFF2F6B4A);

String _num(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

List<({int id, String name, int color})> _cats(TaskStore store) => [
  for (final c in store.categories) (id: c.id, name: c.name, color: c.color),
];

/// The Goals section at the top of Habits: a card per goal, and + Goal.
class GoalsSection extends StatelessWidget {
  const GoalsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final goals = GoalStore.of(store);
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: goals,
      builder: (context, _) {
        final list = goals.active;
        final dark = Theme.of(context).brightness == Brightness.dark;
        // Goals get their own green panel, so they read as the "why"
        // above the habits, not as more habits.
        return Container(
          key: const ValueKey('goals-panel'),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                goalGreen.withValues(alpha: dark ? 0.32 : 0.22),
                goalGreen.withValues(alpha: dark ? 0.12 : 0.06),
              ],
            ),
            border: Border.all(color: goalGreen.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: goalGreen,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.flag_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Your goals',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              height: 1.1,
                            ),
                          ),
                          Text(
                            list.isEmpty
                                ? 'What your habits are building toward'
                                : '${list.length} in progress · what your habits are for',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'New goal',
                      style: IconButton.styleFrom(
                        backgroundColor: goalGreen.withValues(alpha: 0.2),
                      ),
                      icon: const Icon(Icons.add_rounded, color: goalGreen),
                      onPressed: () =>
                          Navigator.of(context).push(GoalEditor.route()),
                    ),
                  ],
                ),
              ),
              if (list.isEmpty) ...[
                BigAddButton(
                  color: goalGreen,
                  icon: Icons.flag_rounded,
                  label: 'Set a goal (weigh 180 lb, run a 5K…)',
                  onPressed: () =>
                      Navigator.of(context).push(GoalEditor.route()),
                ),
                const SizedBox(height: 8),
              ],
              if (list.isNotEmpty) ...[
                GoalQuoteCard(name: list.first.name, compact: true),
                const SizedBox(height: 10),
              ],
              for (final g in list) ...[
                GoalCard(goal: g),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Ring (check-ins), trend line, and this week's habits.
class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal});
  final HabitGoal goal;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final g = goal;
    final today = dayOf(store.now);
    final week = weekSummary(
      g,
      store.habits,
      _cats(store),
      today,
      firstWeekday: firstWeekdayOf(context),
    );
    return BubbleCard(
      key: ValueKey('goal-${g.id}'),
      tint: goalGreen,
      child: InkWell(
        onTap: () => Navigator.of(context).push(GoalScreen.route(g.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProgressRing(
                    value: g.progress,
                    color: goalGreen,
                    size: 52,
                    stroke: 5,
                    child: Text(
                      g.measurable ? '${(g.progress * 100).round()}%' : '–',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          goalLine(g, today),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (g.checkIns.length >= 2)
                    SizedBox(
                      width: 70,
                      height: 34,
                      child: TrendLine(goal: g, color: goalGreen),
                    ),
                ],
              ),
              if (g.measurable && g.milestones.isNotEmpty) ...[
                const SizedBox(height: 12),
                MilestoneBar(goal: g),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _nextLine(g),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (g.measurable && !g.done)
                    TextButton.icon(
                      key: ValueKey('goal-update-${g.id}'),
                      style: TextButton.styleFrom(
                        foregroundColor: goalGreen,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => checkInDialog(context, g),
                      icon: const Icon(Icons.trending_up_rounded, size: 18),
                      label: const Text('Update'),
                    ),
                ],
              ),
              if (g.checkInDue(today))
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: ActionChip(
                    key: ValueKey('goal-due-${g.id}'),
                    shape: const StadiumBorder(),
                    backgroundColor: goalGreen.withValues(alpha: 0.18),
                    avatar: const Icon(
                      Icons.event_available_rounded,
                      size: 16,
                      color: goalGreen,
                    ),
                    label: const Text('Check-in due'),
                    onPressed: () => showGoalCheckIn(context, g),
                  ),
                ),
              if (week.isNotEmpty) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final w in week) _WeekPill(w)],
                ),
              ] else if (g.categoryIds.isEmpty && g.habitIds.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Tap to link the habits that get you there',
                    style: TextStyle(fontSize: 12, color: scheme.primary),
                  ),
                ),
            ],
          ),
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

/// A goal's page: big ring, trend, check-ins, its habits.
class GoalScreen extends StatelessWidget {
  const GoalScreen({super.key, required this.id});
  final String id;

  static Route<void> route(String id) =>
      MaterialPageRoute(builder: (_) => GoalScreen(id: id));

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
        final scheme = Theme.of(context).colorScheme;
        final today = dayOf(store.now);
        final habits = g.habitsIn(store.habits);
        final week = weekSummary(
          g,
          store.habits,
          _cats(store),
          today,
          firstWeekday: firstWeekdayOf(context),
        );
        return Scaffold(
          appBar: AppBar(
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              Center(
                child: ProgressRing(
                  value: g.progress,
                  color: goalGreen,
                  size: 132,
                  stroke: 11,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        g.measurable ? '${(g.progress * 100).round()}%' : '–',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (g.measurable)
                        Text(
                          '${_num(g.start!)} → ${_num(g.target!)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                g.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                goalLine(g, today),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              GoalQuoteCard(name: g.name),
              const SizedBox(height: 18),
              CheckInSection(goal: g),
              const SizedBox(height: 18),
              InspirationStrip(goal: g),
              if (g.measurable) ...[
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Milestones',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('add-milestone'),
                      style: TextButton.styleFrom(foregroundColor: goalGreen),
                      onPressed: () async {
                        final m = await milestoneDialog(context, g);
                        if (m != null) {
                          await goals.update(
                            g.copyWith(milestones: [...g.milestones, m]),
                          );
                        }
                      },
                      icon: const Icon(Icons.flag_rounded, size: 18),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                if (g.milestones.isEmpty)
                  Text(
                    'Smaller wins on the way. Add one, like '
                            '${_num((g.start! + g.target!) / 2)} ${g.unit}'
                        .trim(),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  )
                else ...[
                  const SizedBox(height: 6),
                  MilestoneBar(goal: g, height: 10),
                  const SizedBox(height: 4),
                  for (final m in g.sortedMilestones)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Icon(
                        g.reached(m)
                            ? Icons.emoji_events_rounded
                            : Icons.flag_outlined,
                        color: g.reached(m) ? goalGreen : scheme.outline,
                      ),
                      title: Text(
                        [
                          '${_num(m.value)} ${g.unit}'.trim(),
                          if (m.name.isNotEmpty) m.name,
                        ].join(' · '),
                        style: TextStyle(
                          fontWeight: g.reached(m)
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        g.reached(m)
                            ? _reachedLabel(g.reachedOn(m))
                            : '${_num((m.value - (g.current ?? g.start!)).abs())} ${g.unit} to go'
                                  .trim(),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove milestone',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => goals.update(
                          g.copyWith(milestones: [...g.milestones]..remove(m)),
                        ),
                      ),
                    ),
                ],
              ],
              if (g.checkIns.length >= 2) ...[
                const SizedBox(height: 16),
                BubbleCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      height: 120,
                      child: TrendLine(goal: g, color: goalGreen),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Text('This week', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (week.isEmpty)
                Text(
                  'No habits linked yet. Tap Edit to pick the categories '
                  '(Nutrition, Exercise…) that get you there.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final w in week) _WeekPill(w)],
                ),
              if (habits.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Habits · ${habits.length}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                for (final h in habits)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: BubbleIcon(
                      icon: habitIcon(h),
                      color: Color(h.color),
                      size: 36,
                    ),
                    title: Text(h.name),
                    subtitle: Text(repeatLabel(h)),
                    trailing: Icon(
                      store.habits.doneOn(h, today)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: store.habits.doneOn(h, today)
                          ? Color(h.color)
                          : scheme.outline,
                    ),
                    onTap: () =>
                        Navigator.of(context)
                            .push(HabitDetailScreen.route(h.id)),
                  ),
              ],
              if (g.checkIns.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Progress updates',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final c in g.checkIns.reversed)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: Text('${_num(c.value)} ${g.unit}'.trim()),
                    subtitle: Text(
                      '${weekdayShort(c.day)}, ${monthShort(c.day)} ${c.day.day}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove check-in',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => goals.removeCheckIn(g.id, c.day),
                    ),
                  ),
              ],
              TestRunLink(page: 'Habits · Goal'),
            ],
          ),
        );
      },
    );
  }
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
