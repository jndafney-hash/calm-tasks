import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import 'test_run_screen.dart' show sendToClaude;

/// Where a test result goes: with the project's next build (the cart),
/// to its Claude chat now, or Test Run › Suggestions for later.
enum ReportRoute {
  nextBuild('Add to next build', Icons.extension_rounded),
  sendNow('Send now', Icons.rocket_launch_rounded),
  later('Save for later', Icons.lightbulb_outline_rounded);

  const ReportRoute(this.label, this.icon);
  final String label;
  final IconData icon;

  String detail(String app) => switch (this) {
    nextBuild => 'Queued for $app’s next build',
    sendNow => 'Opens $app’s Claude chat with it',
    later => 'Test Run › Suggestions, to deal with later',
  };
}

/// Does what [route] says with a report. [keys] = the case ids it's about
/// (they join the cart); with none (or for later) it becomes an idea.
Future<void> routeReport(
  BuildContext context,
  TestRun run,
  ReportRoute route, {
  required String text,
  List<String> keys = const [],
  String? page,
}) async {
  switch (route) {
    case ReportRoute.sendNow:
      await sendToClaude(context, text, run: run);
    case ReportRoute.nextBuild:
      if (keys.isNotEmpty) {
        await run.addToBatch(keys);
      } else {
        final k = await run.addIdea(text, bug: true, page: page);
        if (k != null) await run.addToBatch([k]);
      }
    case ReportRoute.later:
      await run.addIdea(text, bug: true, page: page);
  }
}

/// The three choices as tiles (one picked, or none = just save).
class ReportRoutePicker extends StatelessWidget {
  const ReportRoutePicker({
    super.key,
    required this.app,
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'route',
    this.dense = false,
  });

  final String app;
  final ReportRoute? value;
  final ValueChanged<ReportRoute?> onChanged;
  final String keyPrefix;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Text(
            'WHAT NEXT?',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final r in ReportRoute.values)
          Padding(
            padding: EdgeInsets.only(bottom: dense ? 4 : 6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                color: value == r
                    ? scheme.primaryContainer.withValues(alpha: 0.6)
                    : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: value == r ? scheme.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: InkWell(
                key: ValueKey('$keyPrefix-${r.name}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => onChanged(value == r ? null : r),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: dense ? 6 : 9,
                  ),
                  child: Row(
                    children: [
                      Icon(r.icon, color: scheme.primary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (!dense)
                              Text(
                                r.detail(app),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A small round verdict button (✓ / − / ✗ / skip), filled when picked.
class VerdictDot extends StatelessWidget {
  const VerdictDot({
    super.key,
    required this.icon,
    required this.color,
    required this.on,
    required this.onTap,
    required this.label,
    this.size = 34,
  });
  final IconData icon;
  final Color color;
  final bool on;
  final VoidCallback onTap;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: AnimatedScale(
        scale: on ? 1.08 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Material(
          color: on ? color : scheme.surfaceContainerHigh,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: size * 0.52,
                color: on ? Colors.white : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin bar in segments: green worked, amber not quite, red failed.
class VerdictBar extends StatelessWidget {
  const VerdictBar({super.key, required this.verdicts, required this.total});
  final List<Verdict?> verdicts;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Color c(Verdict? v) => switch (v) {
      Verdict.works => const Color(0xFF2F8F5B),
      Verdict.partly => const Color(0xFFE0A21E),
      Verdict.problem => scheme.error,
      null => scheme.outlineVariant,
    };
    final done = verdicts.where((v) => v != null).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 7,
        child: Row(
          children: [
            for (final v in done)
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (_, t, _) => Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: t,
                      child: ColoredBox(color: c(v)),
                    ),
                  ),
                ),
              ),
            if (total > done.length)
              Expanded(
                flex: total - done.length,
                child: ColoredBox(color: scheme.surfaceContainerHighest),
              ),
          ],
        ),
      ),
    );
  }
}
