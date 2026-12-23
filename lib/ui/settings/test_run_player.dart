import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../app_nav.dart';
import '../store_scope.dart';
import 'test_run_bits.dart';
import 'test_run_screen.dart';

const _pass = Color(0xFF2F8F5B);

/// Starts testing [c]: back to Today with its checklist floating on top,
/// so you can follow the steps while you use the app.
Future<void> playCase(TestRun run, TestCase c) async {
  await run.play(c.id);
  goToToday();
}

/// The small checklist over every page while a case is being tested:
/// tick the steps as you go; when all are ticked, Pass or Fail. × stops,
/// ↗ opens the full case in Test Run. Tap the title to fold it away.
class TestRunPlayer extends StatefulWidget {
  const TestRunPlayer({super.key});

  @override
  State<TestRunPlayer> createState() => _TestRunPlayerState();
}

class _TestRunPlayerState extends State<TestRunPlayer> {
  var _folded = false;
  String? _was;

  /// Where you dragged it (from its usual spot), kept in pref
  /// `testrun_mini_pos` as "dx,dy".
  Offset? _shift;

  Offset _saved(TestRun run) {
    final p = (StoreScope.read(context).pref('testrun_mini_pos') ?? '').split(
      ',',
    );
    if (p.length != 2) return Offset.zero;
    return Offset(double.tryParse(p[0]) ?? 0, double.tryParse(p[1]) ?? 0);
  }

  /// Keeps the card on screen.
  Offset _clamp(Offset o, Size screen, double bottom) => Offset(
    o.dx.clamp(-screen.width * 0.35, screen.width * 0.35),
    o.dy.clamp(-(screen.height - bottom - 160), bottom - 40),
  );

  Future<void> _full(TestRun run, TestCase c, {bool failed = false}) async {
    await run.play(null);
    final nav = appNavigator.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    nav.push(TestRunScreen.route(tab: 2, focus: c.id, failed: failed));
  }

  Future<void> _passed(TestRun run, TestCase c) async {
    await run.play(null);
    await run.mark(c.id, Verdict.works);
    appMessenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('Passed ✓ ${c.title}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => run.mark(c.id, null),
          ),
        ),
      );
  }

  Future<void> _failed(TestRun run, TestCase c) async {
    await run.mark(c.id, Verdict.problem);
    await _full(run, c, failed: true);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final run = TestRun.of(store);
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final c = run.playing;
        if (c?.id != _was) {
          _was = c?.id;
          _folded = false;
        }
        final screen = MediaQuery.sizeOf(context);
        final bottom = MediaQuery.paddingOf(context).bottom + 92;
        final shift = _clamp(_shift ??= _saved(run), screen, bottom);
        return Positioned(
          left: 12 + shift.dx,
          right: 12 - shift.dx,
          bottom: bottom - shift.dy,
          // Drag it anywhere (the grip, or any empty part of the card).
          child: GestureDetector(
            key: const ValueKey('mini-drag'),
            onPanUpdate: (d) => setState(
              () => _shift = _clamp(
                shift + Offset(d.delta.dx, d.delta.dy),
                screen,
                bottom,
              ),
            ),
            onPanEnd: (_) {
              final o = _shift ?? Offset.zero;
              StoreScope.read(context).setPref(
                'testrun_mini_pos',
                '${o.dx.toStringAsFixed(0)},${o.dy.toStringAsFixed(0)}',
              );
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (child, a) => SlideTransition(
                position: Tween(begin: const Offset(0, 0.4), end: Offset.zero)
                    .animate(
                      CurvedAnimation(parent: a, curve: Curves.easeOutBack),
                    ),
                child: FadeTransition(opacity: a, child: child),
              ),
              child: c == null
                  ? const SizedBox.shrink(key: ValueKey('none'))
                  : _card(context, run, c),
            ),
          ),
        );
      },
    );
  }

  Widget _card(BuildContext context, TestRun run, TestCase c) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = run.resultOf(c.id);
    final steps = c.checklist.isEmpty
        ? [if (c.what.isNotEmpty) c.what else c.title]
        : c.checklist;
    final done = r.ticked.where((i) => i < steps.length).length;
    final all = done == steps.length;
    final color = priorityColor(run.priorityOf(c));
    Widget small(IconData icon, String label, VoidCallback onTap) => Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 20,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        ),
      ),
    );
    return KeyedSubtree(
      key: ValueKey('play-${c.id}'),
      child: Material(
        elevation: 10,
        shadowColor: Colors.black38,
        color: Color.alphaBlend(
          color.withValues(alpha: 0.10),
          scheme.surfaceContainerLowest,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: color.withValues(alpha: 0.55), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => setState(() => _folded = !_folded),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 6, 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.drag_indicator_rounded,
                        size: 18,
                        color: scheme.outline,
                      ),
                      const SizedBox(width: 2),
                      PriorityDot(run.priorityOf(c), size: 11),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          c.title,
                          maxLines: _folded ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '$done/${steps.length}',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      small(
                        _folded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        _folded ? 'Show steps' : 'Fold away',
                        () => setState(() => _folded = !_folded),
                      ),
                      small(
                        Icons.open_in_new_rounded,
                        'Open the full case',
                        () => _full(run, c),
                      ),
                      small(
                        Icons.close_rounded,
                        'Stop testing',
                        () => run.play(null),
                      ),
                    ],
                  ),
                ),
              ),
              if (!_folded) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(6, 0, 12, 4),
                    children: [
                      for (final (i, st) in steps.indexed)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () =>
                              run.tickStep(c.id, i, !r.ticked.contains(i)),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 36,
                                height: 30,
                                child: Checkbox(
                                  value: r.ticked.contains(i),
                                  activeColor: _pass,
                                  onChanged: (v) =>
                                      run.tickStep(c.id, i, v ?? false),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${i + 1}. $st',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      decoration: r.ticked.contains(i)
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: r.ticked.contains(i)
                                          ? scheme.onSurfaceVariant
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (c.expect.isNotEmpty && all)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Text(
                      'Expect: ${c.expect}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: !all
                      ? const SizedBox(height: 8)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _pass,
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: () => _passed(run, c),
                                  icon: const Icon(Icons.check_rounded),
                                  label: const Text('Pass'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: scheme.error,
                                    foregroundColor: scheme.onError,
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: () => _failed(run, c),
                                  icon: const Icon(Icons.close_rounded),
                                  label: const Text('Fail'),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
