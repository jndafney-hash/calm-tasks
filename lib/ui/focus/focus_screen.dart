import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/focus.dart';
import '../../core/models.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import 'focus_controller.dart';

/// The app's one focus timer (made in RootShell).
FocusController? focusTimer;

/// Full-screen focus timer: a big breathing ring, Start / Pause / Stop,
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
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
    animationBehavior: AnimationBehavior.preserve,
  );

  /// Breathes only while the timer runs.
  void _breathe(bool on) {
    if (on && !_breath.isAnimating) {
      _breath.repeat(reverse: true);
    } else if (!on && _breath.isAnimating) {
      _breath.stop();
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
    _breath.dispose();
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
    _breathe(run != null && !run.paused);
    final rest = run?.phase == FocusPhase.rest;
    final taskId = run?.taskId ?? c.nextTaskId;
    final task = taskId == null ? null : store.index.task(taskId);
    final ring = rest ? scheme.tertiary : scheme.primary;
    final today = store.focusOnDay(store.now);

    return Scaffold(
      backgroundColor: Color.alphaBlend(
        ring.withValues(alpha: 0.07),
        scheme.surface,
      ),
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
            final size = math.min(box.maxWidth * 0.78, box.maxHeight * 0.46);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  _TaskChip(task: task, enabled: run == null),
                  const SizedBox(height: 28),
                  AnimatedBuilder(
                    animation: _breath,
                    builder: (context, child) {
                      // Breathes gently while running.
                      final b = run == null || run.paused
                          ? 0.0
                          : Curves.easeInOut.transform(_breath.value);
                      return Transform.scale(
                        scale: 1 + 0.025 * b,
                        child: child,
                      );
                    },
                    child: SizedBox.square(
                      dimension: size,
                      child: CustomPaint(
                        painter: _RingPainter(
                          progress: c.progress,
                          color: ring,
                          track: ring.withValues(alpha: 0.14),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatTimer(c.left),
                                style: text.displayLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
                            ],
                          ),
                        ),
                      ),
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
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 18,
                    runSpacing: 8,
                    children: [
                      _Stat(
                        icon: Icons.wb_sunny_outlined,
                        label: 'Today',
                        value: formatFocusMinutes(today),
                      ),
                      if (task != null)
                        _Stat(
                          icon: Icons.check_circle_outline_rounded,
                          label: 'This task',
                          value: formatFocusMinutes(store.focusOnTask(task.id)),
                        ),
                    ],
                  ),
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
  const _Stat({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Text('$label: ', style: TextStyle(color: scheme.onSurfaceVariant)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 12;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, stroke..color = track);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        stroke..color = color,
      );
      // A soft dot at the tip.
      final a = -math.pi / 2 + 2 * math.pi * progress;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * r,
        11,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.progress != progress || o.color != color || o.track != track;
}
