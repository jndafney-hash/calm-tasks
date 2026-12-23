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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 0, 6),
              child: Row(
                children: [
                  const Icon(Icons.flag_rounded, size: 18, color: goalGreen),
                  const SizedBox(width: 8),
                  Text(
                    'GOALS',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${list.length}',
                    style: TextStyle(fontSize: 13, color: scheme.outline),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'New goal',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_rounded, color: goalGreen),
                    onPressed: () =>
                        Navigator.of(context).push(GoalEditor.route()),
                  ),
                ],
              ),
            ),
            if (list.isEmpty)
              BigAddButton(
                color: goalGreen,
                icon: Icons.flag_rounded,
                label: 'Set a goal (weigh 180 lb, run a 5K…)',
                onPressed: () => Navigator.of(context).push(GoalEditor.route()),
              ),
            for (final g in list) ...[
              GoalCard(goal: g),
              const SizedBox(height: 10),
            ],
          ],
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
              if (week.isNotEmpty) ...[
                const SizedBox(height: 10),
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
      title: Text('Check in: ${g.name}'),
      content: TextField(
        key: const ValueKey('checkin-value'),
        controller: c,
        autofocus: true,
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
  await GoalStore.of(StoreScope.read(context)).checkIn(g.id, v);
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
            icon: const Icon(Icons.add_chart_rounded),
            label: const Text('Check in'),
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
                  'Check-ins',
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
            autofocus: _was == null,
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
        ],
      ),
    );
  }
}
