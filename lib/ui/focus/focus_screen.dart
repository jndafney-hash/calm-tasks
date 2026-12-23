import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../settings/test_run_link.dart';

import '../../core/focus.dart';
import '../../core/models.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import '../widgets/bubble_card.dart';
import 'focus_controller.dart';

/// The app's one focus timer (made in RootShell).
FocusController? focusTimer;

/// Full-screen focus timer: a visual clock dial, Start / Pause / Stop,
/// focus and break lengths, and how long you've focused.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, this.taskId});

  /// The task to focus on (none = just focus).
  final int? taskId;

  static Route<void> route({int? taskId}) => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => FocusScreen(taskId: taskId),
  );

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen>
    with TickerProviderStateMixin {
  /// Drives the gliding second hand; runs only while the timer runs.
  late final _tick = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  /// The wedge winding up when a round starts.
  late final _wind = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  String? _windFor;

  void _animate(FocusRun? run) {
    final on = run != null && !run.paused;
    if (on && !_tick.isAnimating) {
      _tick.repeat();
    } else if (!on && _tick.isAnimating) {
      _tick.stop();
    }
    // A new round (or phase): wind the wedge up from nothing.
    final key = run == null ? null : '${run.phase.name}-${run.round}';
    if (run != null && !run.paused && key != _windFor) {
      final first = _windFor == null && run.progress(DateTime.now()) > 0.02;
      _windFor = key;
      if (!first) _wind.forward(from: 0);
    } else if (run == null) {
      _windFor = null;
    }
  }

  @override
  void initState() {
    super.initState();
    final c = focusTimer;
    if (c != null && !c.active && widget.taskId != null) {
      c.nextTaskId = widget.taskId;
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    _wind.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = focusTimer;
    if (c == null) return const Scaffold();
    return FocusTicker(
      controller: c,
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => _build(context, c),
      ),
    );
  }

  Widget _build(BuildContext context, FocusController c) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final run = c.run;
    _animate(run);
    final rest = run?.phase == FocusPhase.rest;
    final taskId = run?.taskId ?? c.nextTaskId;
    final task = taskId == null ? null : store.index.task(taskId);
    final ring = rest ? scheme.tertiary : scheme.primary;
    final today = store.focusOnDay(store.now);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close (the timer keeps going)',
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(rest ? 'Break' : 'Focus'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final size = math.min(box.maxWidth * 0.74, box.maxHeight * 0.4);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  _TaskChip(task: task, enabled: run == null),
                  const SizedBox(height: 28),
                  SizedBox.square(
                    dimension: size,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_tick, _wind]),
                      builder: (context, _) => CustomPaint(
                        painter: _DialPainter(
                          left: 1 - c.progress,
                          wind: Curves.easeOutBack.transform(_wind.value),
                          secondsLeft: c.left.inMilliseconds / 1000,
                          running: run != null && !run.paused,
                          color: ring,
                          face: Color.alphaBlend(
                            ring.withValues(alpha: 0.05),
                            scheme.surfaceContainerLowest,
                          ),
                          ink: scheme.onSurface,
                          shadow: ring.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      formatTimer(c.left),
                      key: ValueKey(run == null),
                      style: text.displayMedium?.copyWith(
                        fontFamily: 'Manrope',
                        fontWeight: FontWeight.w800,
                        color: run?.paused ?? false
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Text(
                    run == null
                        ? '${c.plan.focus} min focus · ${c.plan.rest} min break'
                        : run.paused
                        ? 'Paused'
                        : rest
                        ? 'Breathe. Stretch. Water?'
                        : 'Round ${run.round}',
                    style: text.titleSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (c.message != null && run == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        c.message!,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(color: ring),
                      ),
                    ),
                  if (run == null) ...[
                    Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final p in FocusPlan.presets)
                          ChoiceChip(
                            label: Text('${p.focus} / ${p.rest} min'),
                            selected:
                                p.focus == c.plan.focus &&
                                p.rest == c.plan.rest,
                            onSelected: (_) => setState(() => c.plan = p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Bouncy(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(200, 58),
                          textStyle: text.titleMedium,
                        ),
                        onPressed: () => c.start(taskId: taskId),
                        icon: const Icon(Icons.play_arrow_rounded, size: 28),
                        label: Text(
                          c.message != null && c.nextTaskId == taskId
                              ? 'Start next round'
                              : 'Start focus',
                        ),
                      ),
                    ),
                  ] else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Bouncy(
                          child: IconButton.filledTonal(
                            tooltip: 'Stop',
                            iconSize: 30,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(64, 64),
                            ),
                            onPressed: c.stop,
                            icon: const Icon(Icons.stop_rounded),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Bouncy(
                          child: IconButton.filled(
                            tooltip: run.paused ? 'Resume' : 'Pause',
                            iconSize: 40,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(88, 88),
                              backgroundColor: ring,
                            ),
                            onPressed: run.paused ? c.resume : c.pause,
                            icon: Icon(
                              run.paused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        Bouncy(
                          child: IconButton.filledTonal(
                            tooltip: rest
                                ? 'Skip the break'
                                : 'Done with this task',
                            iconSize: 30,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(64, 64),
                            ),
                            onPressed: rest
                                ? c.skipBreak
                                : task == null || task.isDone
                                ? null
                                : () async {
                                    await c.stop();
                                    await store.toggleDone(task.id);
                                  },
                            icon: Icon(
                              rest
                                  ? Icons.skip_next_rounded
                                  : Icons.check_rounded,
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: _Stat(
                          icon: Icons.wb_sunny_outlined,
                          label: 'Today',
                          value: formatFocusMinutes(today),
                          color: scheme.primary,
                        ),
                      ),
                      if (task != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Stat(
                            icon: Icons.check_circle_outline_rounded,
                            label: 'This task',
                            value: formatFocusMinutes(
                              store.focusOnTask(task.id),
                            ),
                            color: scheme.tertiary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  TestRunLink(page: 'Focus'),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TaskChip extends StatelessWidget {
  const _TaskChip({required this.task, required this.enabled});

  final TaskItem? task;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(
        task == null ? Icons.self_improvement_rounded : Icons.task_alt_rounded,
        size: 18,
        color: scheme.primary,
      ),
      label: Text(
        task?.title ?? 'Just focus',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onPressed: !enabled ? null : () => _pick(context),
    );
  }

  Future<void> _pick(BuildContext context) async {
    final store = StoreScope.read(context);
    final now = store.now;
    final open = store.index.roots.where((t) => !t.isDone).toList()
      ..sort((a, b) {
        // Today's first.
        int rank(TaskItem t) =>
            t.due == null ? 2 : (t.due!.isAfter(now) ? 1 : 0);
        return rank(a).compareTo(rank(b));
      });
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.self_improvement_rounded),
              title: const Text('Just focus'),
              onTap: () => Navigator.pop(context, -1),
            ),
            for (final t in open.take(40))
              ListTile(
                leading: const Icon(Icons.radio_button_unchecked_rounded),
                title: Text(
                  t.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.pop(context, t.id),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    focusTimer!.chooseTask(picked == -1 ? null : picked);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BubbleCard(
      tint: color,
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            BubbleIcon(icon: icon, color: color, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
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

/// A visual timer: a round clock face with minute ticks, and a colored
/// wedge for the time left that shrinks as it runs. A small second hand
/// glides round the edge while running; the wedge winds up with a little
/// spring when a round starts.
class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.left,
    required this.wind,
    required this.secondsLeft,
    required this.running,
    required this.color,
    required this.face,
    required this.ink,
    required this.shadow,
  });

  /// Fraction of the round left (1 = full).
  final double left;
  final double wind;
  final double secondsLeft;
  final bool running;
  final Color color;
  final Color face;
  final Color ink;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;

    // Soft, bubbly face.
    canvas.drawCircle(
      c + const Offset(0, 6),
      r,
      Paint()
        ..color = shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawCircle(c, r, Paint()..color = face);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color.withValues(alpha: 0.18),
    );

    // Minute ticks (every 5th longer).
    final tick = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final a = -math.pi / 2 + i * math.pi / 30;
      final major = i % 5 == 0;
      final dir = Offset(math.cos(a), math.sin(a));
      tick
        ..strokeWidth = major ? 3 : 1.4
        ..color = ink.withValues(alpha: major ? 0.45 : 0.18);
      canvas.drawLine(
        c + dir * (r - 10),
        c + dir * (r - (major ? 22 : 16)),
        tick,
      );
    }

    // The wedge of time left, from 12 o'clock clockwise.
    final frac = (left * wind).clamp(0.0, 1.0);
    final wr = r - 28;
    if (frac > 0.0005) {
      final sweep = 2 * math.pi * frac;
      final rect = Rect.fromCircle(center: c, radius: wr);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        true,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: 0.95),
              color.withValues(alpha: 0.7),
            ],
          ).createShader(rect),
      );
      // The hand at the wedge's edge.
      final a = -math.pi / 2 + sweep;
      final tip = c + Offset(math.cos(a), math.sin(a)) * wr;
      canvas.drawLine(
        c,
        tip,
        Paint()
          ..color = color
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }

    // Hub.
    canvas.drawCircle(c, 11, Paint()..color = face);
    canvas.drawCircle(c, 7, Paint()..color = color);

    // Second hand: a dot gliding round the ticks while running.
    if (running) {
      final s = secondsLeft % 60;
      final a = -math.pi / 2 + 2 * math.pi * (s / 60);
      final p = c + Offset(math.cos(a), math.sin(a)) * (r - 4);
      canvas.drawCircle(p, 6, Paint()..color = face);
      canvas.drawCircle(p, 4.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_DialPainter o) =>
      o.left != left ||
      o.wind != wind ||
      o.secondsLeft != secondsLeft ||
      o.running != running ||
      o.color != color ||
      o.face != face;
}
