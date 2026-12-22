import 'package:material_ui/material_ui.dart';

import '../../core/focus.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import 'focus_controller.dart';
import 'focus_screen.dart';

/// On Today: the focus timer while it runs (tap to open), else a small
/// "Focus" button.
class FocusBar extends StatelessWidget {
  const FocusBar({super.key, this.chip = true});

  /// Show the "Focus timer" chip when nothing runs (off in [ToolsBar],
  /// which has its own pill).
  final bool chip;

  @override
  Widget build(BuildContext context) {
    final c = focusTimer;
    if (c == null) return const SizedBox.shrink();
    return FocusTicker(
      controller: c,
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final run = c.run;
          final scheme = Theme.of(context).colorScheme;
          final text = Theme.of(context).textTheme;
          final store = StoreScope.of(context);
          void open() => Navigator.of(context).push(FocusScreen.route());
          if (run == null && !chip) return const SizedBox.shrink();
          if (run == null) {
            final today = store.focusOnDay(store.now);
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Bouncy(
                  child: ActionChip(
                    avatar: Icon(
                      Icons.timer_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    label: Text(
                      today == 0
                          ? 'Focus timer'
                          : 'Focus timer · ${formatFocusMinutes(today)} today',
                    ),
                    onPressed: open,
                  ),
                ),
              ),
            );
          }
          final rest = run.phase == FocusPhase.rest;
          final color = rest ? scheme.tertiary : scheme.primary;
          final task = run.taskId == null
              ? null
              : store.index.task(run.taskId!);
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Bouncy(
              child: Material(
                color: Color.alphaBlend(
                  color.withValues(alpha: 0.12),
                  scheme.surfaceContainerLowest,
                ),
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: open,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 36,
                          child: CircularProgressIndicator(
                            value: run.progress(store.now),
                            strokeWidth: 4,
                            strokeCap: StrokeCap.round,
                            color: color,
                            backgroundColor: color.withValues(alpha: 0.18),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                rest ? 'Break' : task?.title ?? 'Focusing',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall,
                              ),
                              Text(
                                run.paused
                                    ? 'Paused · ${formatTimer(c.left)} left'
                                    : '${formatTimer(c.left)} left',
                                style: text.bodySmall?.copyWith(color: color),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: run.paused ? 'Resume' : 'Pause',
                          onPressed: run.paused ? c.resume : c.pause,
                          icon: Icon(
                            run.paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
