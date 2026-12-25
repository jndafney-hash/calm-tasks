import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../app_nav.dart';
import '../store_scope.dart';
import 'report_route.dart';
import 'test_run_bits.dart';
import 'test_run_screen.dart';
import '../voice.dart';

const _pass = Color(0xFF2F8F5B);
const _meh = Color(0xFFE0A21E);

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

  /// − or ✗ picked: the note, where it goes, then Done (stays in the
  /// popup instead of jumping to the full case).
  Verdict? _bad;

  /// A dialog is open (the popup floats above pages, so it steps aside).
  var _away = false;
  ReportRoute? _route;
  final _badNote = TextEditingController();

  @override
  void dispose() {
    _badNote.dispose();
    super.dispose();
  }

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

  /// ✓: marks it and moves straight on to the next case (Undo brings
  /// this one back).
  Future<void> _passed(TestRun run, TestCase c) async {
    final next = nextAfter(run, c);
    await run.mark(c.id, Verdict.works);
    await run.play(next?.id);
    _after(
      run,
      c,
      next == null ? 'Passed ✓ ${c.title} · all tested' : 'Passed ✓ ${c.title}',
      () async {
        await run.mark(c.id, null);
        await run.play(c.id);
      },
      offerNext: false,
    );
  }

  /// Done after − / ✗: saves the note, sends the report where you
  /// picked, and moves on.
  Future<void> _badDone(TestRun run, TestCase c) async {
    final v = _bad!;
    final note = _badNote.text.trim();
    final route = _route;
    final next = nextAfter(run, c);
    await run.mark(c.id, v);
    if (note.isNotEmpty) await run.note(c.id, note);
    final ctx = appNavigator.currentContext;
    if (route != null && ctx != null && ctx.mounted) {
      await routeReport(
        ctx,
        run,
        route,
        text: caseReport(
          [c],
          {c.id: run.resultOf(c.id)},
          build: run.currentBuild,
          app: run.appName,
        ),
        keys: [c.id],
        page: c.area,
      );
    }
    setState(() {
      _bad = null;
      _route = null;
      _badNote.clear();
    });
    await run.play(next?.id);
    _after(
      run,
      c,
      switch (route) {
        ReportRoute.nextBuild => 'Added to the next build',
        ReportRoute.sendNow => 'Sent',
        ReportRoute.later => 'Saved in Suggestions',
        null =>
          v == Verdict.problem ? 'Marked ✗ ${c.title}' : 'Marked − ${c.title}',
      },
      () async {
        await run.mark(c.id, null);
        await run.play(c.id);
      },
      offerNext: false,
    );
  }

  /// The case after [c] still to test, if any.
  static TestCase? nextAfter(TestRun run, TestCase c) {
    final l = run.toTest.where((x) => x.id != c.id).toList();
    if (l.isEmpty) return null;
    final all = run.toTest;
    final i = all.indexWhere((x) => x.id == c.id);
    if (i >= 0 && i + 1 < all.length) return all[i + 1];
    return l.first;
  }

  /// The note after the popup closes: Undo, and Next case (opens that
  /// project's Test Run on it).
  void _after(
    TestRun run,
    TestCase c,
    String what,
    VoidCallback undo, {
    bool offerNext = true,
  }) {
    final next = offerNext ? nextAfter(run, c) : null;
    final m = appMessenger.currentState;
    if (m == null) return;
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Row(
            children: [
              Expanded(
                child: Text(what, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              if (next != null)
                TextButton(
                  key: const ValueKey('mini-next-case'),
                  onPressed: () async {
                    m.hideCurrentSnackBar();
                    final nav = appNavigator.currentState;
                    if (nav == null) return;
                    await TestRun.setActive(
                      StoreScope.read(nav.context),
                      run.projectId,
                    );
                    nav.popUntil((r) => r.isFirst);
                    nav.push(TestRunScreen.route(tab: 2, focus: next.id));
                  },
                  child: const Text('Next case'),
                ),
            ],
          ),
          action: SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  /// Not quite (yellow −) or Fail (red ×): asks what went wrong and
  /// where it goes, right in the popup.
  void _failed(TestRun run, TestCase c, Verdict v) {
    setState(() {
      if (_bad == v) {
        _bad = null;
        return;
      }
      if (_bad == null) _badNote.text = run.resultOf(c.id).note;
      _bad = v;
      _folded = false;
    });
  }

  Future<void> _typeBadNote(TestCase c) async {
    final ctx = appNavigator.currentContext;
    if (ctx == null) return;
    final t = TextEditingController(text: _badNote.text);
    setState(() => _away = true);
    final v = await showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: Text(
          _bad == Verdict.problem ? 'What went wrong?' : 'What wasn’t right?',
        ),
        content: TextField(
          key: const ValueKey('mini-bad-text'),
          controller: t,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('mini-bad-ok'),
            onPressed: () => Navigator.pop(d, t.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), t.dispose);
    if (mounted) {
      setState(() {
        _away = false;
        if (v != null) _badNote.text = v;
      });
    }
  }

  /// Notes any time while testing (saved on the case).
  Future<void> _notes(TestRun run, TestCase c) async {
    final ctx = appNavigator.currentContext;
    if (ctx == null) return;
    final t = TextEditingController(text: run.resultOf(c.id).note);
    setState(() => _away = true);
    final v = await showDialog<String>(
      context: ctx,
      builder: (d) => AlertDialog(
        title: Text('Notes · ${c.title}', maxLines: 2),
        content: TextField(
          key: const ValueKey('mini-note-text'),
          controller: t,
          autofocus: true,
          minLines: 3,
          maxLines: 8,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            suffixIcon: micSuffix(context, t),
            hintText: 'Anything you notice while testing',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('mini-note-save'),
            onPressed: () => Navigator.pop(d, t.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), t.dispose);
    if (mounted) setState(() => _away = false);
    if (v != null) await run.note(c.id, v);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final run = TestRun.player(store);
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final c = run.playing;
        if (c?.id != _was) {
          _was = c?.id;
          _folded = false;
          _bad = null;
          _route = null;
        }
        final screen = MediaQuery.sizeOf(context);
        final bottom =
            MediaQuery.paddingOf(context).bottom +
            92 +
            MediaQuery.viewInsetsOf(context).bottom;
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
              child: c == null || _away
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
    Widget small(IconData icon, String label, VoidCallback onTap, {Key? key}) =>
        Semantics(
          button: true,
          label: label,
          child: InkResponse(
            key: key,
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
                      runIcon(StoreScope.of(context), run.projectId, size: 20),
                      const SizedBox(width: 6),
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
                        r.note.isEmpty
                            ? Icons.sticky_note_2_outlined
                            : Icons.sticky_note_2_rounded,
                        'Notes',
                        () => _notes(run, c),
                        key: const ValueKey('mini-notes'),
                      ),
                      small(
                        Icons.open_in_new_rounded,
                        'Open the full case',
                        () => _full(run, c),
                        key: const ValueKey('mini-open'),
                      ),
                      small(Icons.close_rounded, 'Stop testing', () async {
                        await run.play(null);
                        _after(run, c, 'Stopped testing', () => run.play(c.id));
                      }),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: VerdictBar(
                  key: const ValueKey('mini-bar'),
                  verdicts: [
                    for (final x in run.cases)
                      if (x.build == c.build) run.resultOf(x.id).verdict,
                  ],
                  total: run.cases.where((x) => x.build == c.build).length,
                ),
              ),
              if (!_folded) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: _bad == null ? 220 : 110,
                  ),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          all
                              ? 'How did it go?'
                              : 'Tick steps, or judge it now',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      VerdictDot(
                        key: const ValueKey('mini-pass'),
                        icon: Icons.check_rounded,
                        color: _pass,
                        label: 'Good',
                        on: r.verdict == Verdict.works,
                        onTap: () => _passed(run, c),
                      ),
                      const SizedBox(width: 8),
                      VerdictDot(
                        key: const ValueKey('mini-partly'),
                        icon: Icons.remove_rounded,
                        color: _meh,
                        label: 'Not quite',
                        on: _bad == Verdict.partly,
                        onTap: () => _failed(run, c, Verdict.partly),
                      ),
                      const SizedBox(width: 8),
                      VerdictDot(
                        key: const ValueKey('mini-fail'),
                        icon: Icons.close_rounded,
                        color: scheme.error,
                        label: 'Fail',
                        on: _bad == Verdict.problem,
                        onTap: () => _failed(run, c, Verdict.problem),
                      ),
                    ],
                  ),
                ),
                if (_bad != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // A tap-to-type box: the popup floats outside the
                        // pages, so typing happens in a small dialog.
                        InkWell(
                          key: const ValueKey('mini-bad-note'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _typeBadNote(c),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color:
                                    (_bad == Verdict.problem
                                            ? scheme.error
                                            : _meh)
                                        .withValues(alpha: 0.6),
                              ),
                            ),
                            child: Text(
                              _badNote.text.isNotEmpty
                                  ? _badNote.text
                                  : _bad == Verdict.problem
                                  ? 'What went wrong? (tap to type)'
                                  : 'What wasn’t quite right? (tap to type)',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: _badNote.text.isEmpty
                                    ? scheme.onSurfaceVariant
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('mini-screenshot'),
                            onPressed: () async {
                              await run.mark(c.id, _bad);
                              if (_badNote.text.trim().isNotEmpty) {
                                await run.note(c.id, _badNote.text.trim());
                              }
                              await _full(run, c, failed: true);
                            },
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                            ),
                            label: const Text('Add screenshot or voice'),
                          ),
                        ),
                        ReportRoutePicker(
                          app: run.appName,
                          value: _route,
                          dense: true,
                          keyPrefix: 'mini-to',
                          onChanged: (v) => setState(() => _route = v),
                        ),
                        FilledButton(
                          key: const ValueKey('mini-bad-done'),
                          onPressed: () => _badDone(run, c),
                          child: Text(switch (_route) {
                            null => 'Done',
                            ReportRoute.nextBuild => 'Done · next build',
                            ReportRoute.sendNow => 'Done · send now',
                            ReportRoute.later => 'Done · save for later',
                          }),
                        ),
                      ],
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
