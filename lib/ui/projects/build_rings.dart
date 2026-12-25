import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/build_history.dart';
import '../../core/build_progress.dart';
import '../../core/testrun.dart';
import '../../core/vibe.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import '../../data/build_bells.dart' show hasBell;
import 'coming_up.dart' show buildRows, BuildRow, BuildBellButton;
import 'plan_editor.dart' show withPlan, planOverride;
import 'vibe_look.dart';
import 'vibe_tabs.dart' show openVibeRun;

/// Build 342 (render r-build-rings): a ring per build on CI plus the
/// newest finished one. Tap a ring: its steps and its own changelog
/// below (not always the newest build's).
class BuildRings extends StatefulWidget {
  const BuildRings({super.key, required this.listId, required this.run});
  final int listId;
  final TestRun run;

  @override
  State<BuildRings> createState() => _BuildRingsState();
}

/// Build 342: the ring a notification asked to open on (read once).
String pickRingKey(int listId) => 'vibe.ring.$listId';

/// One ring.
class RingBuild {
  const RingBuild(
    this.build, {
    this.fraction = 1,
    this.left = Duration.zero,
    this.done = false,
    this.failed = false,
    this.runId = 0,
    this.items = const [],
    this.at,
  });
  final int build;
  final double fraction;
  final Duration left;
  final bool done;
  final bool failed;
  final int runId;
  final List<String> items;
  final DateTime? at;
}

/// The rings: builds on CI (oldest first), then the newest finished one.
List<RingBuild> ringBuilds(
  VibeSnapshot snap,
  List<BuildRow> rows,
  List<BuildRecord> history,
) {
  int runIdFor(int build) {
    final main = snap.runs.where((r) => r.isMain && r.number == build);
    if (main.isNotEmpty) return main.first.id;
    final check = snap.runs.where((r) => !r.isMain && r.number + 1 == build);
    return check.isEmpty ? 0 : check.first.id;
  }

  final out = <RingBuild>[
    for (final r in rows)
      if (r.live != null)
        RingBuild(
          r.build,
          fraction: r.live!.fraction,
          left: r.live!.left,
          failed: r.stage == 'failed',
          runId: runIdFor(r.build),
          items: r.items,
        ),
  ];
  final last = history.where((h) => h.ok).firstOrNull;
  if (last != null && out.every((r) => r.build != last.build)) {
    out.add(
      RingBuild(
        last.build,
        done: true,
        runId: runIdFor(last.build),
        at: last.at,
      ),
    );
  } else if (last == null &&
      snap.release > 0 &&
      out.every((r) => r.build != snap.release)) {
    out.add(RingBuild(snap.release, done: true, runId: runIdFor(snap.release)));
  }
  return out;
}

/// What changed in [build]: its Test Run cases, else what was planned,
/// else its commit title.
({List<TestCase> cases, List<String> lines}) changesOf(
  TestRun run,
  int build, {
  List<String> planned = const [],
  String title = '',
}) {
  final cases = [
    for (final c in run.cases)
      if (c.build == build) c,
  ];
  if (cases.isNotEmpty) return (cases: cases, lines: const []);
  if (planned.isNotEmpty) return (cases: const [], lines: planned);
  return (cases: const [], lines: changesFromTitle(title));
}

class _BuildRingsState extends State<BuildRings> {
  int? _picked;
  final _steps = <int, List<JobStep>>{};
  Timer? _tick;
  DateTime? _lastRuns;
  DateTime? _lastSteps;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _live(bool moving, RingBuild? sel) {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (!moving) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (_lastRuns == null ||
          now.difference(_lastRuns!) > const Duration(seconds: 90)) {
        _lastRuns = now;
        VibeSync.of(StoreScope.read(context)).refreshRuns(widget.listId);
      }
      setState(() {});
    });
  }

  Future<void> _loadSteps(RingBuild r) async {
    if (r.runId <= 0) return;
    final now = DateTime.now();
    final have = _steps[r.build];
    final running = !r.done && !r.failed;
    if (have != null &&
        (!running ||
            (_lastSteps != null &&
                now.difference(_lastSteps!) < const Duration(seconds: 90)))) {
      return;
    }
    _lastSteps = now;
    final got = await VibeSync.of(StoreScope.read(context))
        .runSteps(widget.listId, r.runId);
    if (got != null && mounted) setState(() => _steps[r.build] = got);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final id = widget.listId;
    final look = VibeLookScope.of(context);
    final snap = sync.snapshotOf(id);
    if (snap == null) return const SizedBox.shrink();
    final rows = buildRows(
      withPlan(snap, planOverride(store, id)),
      current: math.max(sync.testedOf(id), snap.release),
      now: store.now,
    );
    final rings = ringBuilds(snap, rows, sync.historyOf(id));
    final asked = int.tryParse(store.pref(pickRingKey(id)) ?? '');
    if (asked != null) {
      _picked = asked;
      store.setQuietPref(pickRingKey(id), '');
    }
    final moving = rings.any((r) => !r.done && !r.failed);
    if (rings.isEmpty) return const SizedBox.shrink();
    final sel =
        rings.where((r) => r.build == _picked).firstOrNull ??
        rings.lastWhere((r) => !r.done && !r.failed, orElse: () => rings.last);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _live(moving, sel);
      _loadSteps(sel);
    });
    final green = look.ink;
    const blue = Color(0xFF8EC5FF);
    const red = Color(0xFFFF7B7B);
    TextStyle mono(double s, Color c, {FontWeight w = FontWeight.w700}) =>
        TextStyle(
          fontFamily: look.statusFont,
          fontSize: s,
          fontWeight: w,
          color: c,
        );
    Widget ring(RingBuild r, int i) {
      final c = r.failed
          ? red
          : r.done
          ? green
          : (i.isEven ? green : blue);
      final on = r.build == sel.build;
      final label = r.failed
          ? '${r.build} · failed'
          : r.done
          ? '${r.build} · done'
          : '${r.build} · building';
      final sub = r.failed
          ? 'tell Claude'
          : r.done
          ? (r.at == null
                ? 'out'
                : 'out ${TimeOfDay.fromDateTime(r.at!.toLocal()).format(context)}')
          : r.left == Duration.zero
          ? 'almost there'
          : '~${r.left.inMinutes.clamp(1, 999)} min left';
      return Expanded(
        child: GestureDetector(
          key: ValueKey('build-ring-$id-${r.build}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _picked = r.build),
          child: Stack(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                transform: Matrix4.translationValues(0, on ? -3 : 0, 0),
                decoration: BoxDecoration(
                  color: on
                      ? green.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: on ? green : Colors.transparent,
                    width: 1.5,
                  ),
                  boxShadow: on
                      ? [
                          BoxShadow(
                            color: green.withValues(alpha: 0.3),
                            blurRadius: 16,
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  children: [
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        end: r.done ? 1 : r.fraction.clamp(0.0, 1.0),
                      ),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => SizedBox(
                        width: 74,
                        height: 74,
                        child: CustomPaint(
                          painter: _Ring(v, c),
                          child: Center(
                            child: Text(
                              r.failed
                                  ? '✕'
                                  : r.done
                                  ? '✓'
                                  : '${(v * 100).floor().clamp(1, 99)}%',
                              key: ValueKey('build-ring-pct-$id-${r.build}'),
                              style: mono(r.done || r.failed ? 22 : 16, c),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono(11, on ? green : look.text),
                    ),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: look.sub),
                    ),
                  ],
                ),
              ),
              // Build 342: the bell, per ring (push when it finishes).
              if (!r.done && !r.failed)
                Positioned(
                  top: 0,
                  right: 0,
                  child: BuildBellButton(listId: id, number: r.build),
                ),
            ],
          ),
        ),
      );
    }

    final hist = sync.historyOf(id);
    final repo = sync.repoOf(id);
    final title =
        snap.runs
            .where((r) => r.isMain && r.number == sel.build)
            .firstOrNull
            ?.title ??
        hist.where((h) => h.build == sel.build).firstOrNull?.title ??
        '';
    final ch = changesOf(
      widget.run,
      sel.build,
      planned: sel.items,
      title: title,
    );
    final steps = _steps[sel.build];
    final now = DateTime.now();
    Widget step(JobStep s) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: s.ok
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: green,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check, size: 12, color: look.top),
                  )
                : s.failed
                ? const Icon(Icons.close_rounded, size: 16, color: red)
                : s.running
                ? CircularProgressIndicator(
                    strokeWidth: 2,
                    color: green,
                    value: Platform.environment.containsKey('FLUTTER_TEST')
                        ? 0.5
                        : null,
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: green.withValues(alpha: 0.35),
                        width: 2,
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              s.name,
              style: TextStyle(fontSize: 12.5, color: look.text),
            ),
          ),
          if (s.took(now: now) case final d?)
            Text(
              '${stepTime(d)}${s.running ? '…' : ''}',
              style: mono(10.5, look.sub, w: FontWeight.w400),
            ),
        ],
      ),
    );
    final detail = Column(
      key: ValueKey('build-ring-detail-$id-${sel.build}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (steps != null && steps.isNotEmpty) ...[
          for (final s in steps) step(s),
          const SizedBox(height: 6),
          Divider(height: 1, color: look.border),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(
              child: Text("What's in ${sel.build}", style: mono(12, green)),
            ),
            if (repo != null && hasBell(store, repo, sel.build))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  '🔔 on',
                  style: mono(10.5, const Color(0xFFFFD166)),
                ),
              ),
            Text(
              ch.cases.isNotEmpty
                  ? '${ch.cases.length} ${ch.cases.length == 1 ? 'case' : 'cases'}'
                  : sel.done
                  ? 'from the commit'
                  : 'planned',
              style: mono(10.5, look.sub, w: FontWeight.w400),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (ch.cases.isEmpty && ch.lines.isEmpty)
          Text(
            'No notes for this build.',
            style: TextStyle(fontSize: 12, color: look.sub),
          ),
        for (final c in ch.cases)
          InkWell(
            key: ValueKey('build-ring-case-${c.id}'),
            onTap: () => openVibeRun(context, widget.run, id, 2, focus: c.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Verdict(widget.run.resultOf(c.id).verdict, green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.title,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: look.text,
                          ),
                        ),
                        if (c.area.isNotEmpty)
                          Text(
                            c.area,
                            style: TextStyle(fontSize: 10.5, color: look.sub),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final l in ch.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '› $l',
              style: TextStyle(fontSize: 12.5, color: look.text),
            ),
          ),
      ],
    );
    return Container(
      key: ValueKey('build-rings-$id'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      decoration: BoxDecoration(
        color: look.panel,
        border: Border.all(color: look.border),
        borderRadius: BorderRadius.circular(look.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final (i, r) in rings.indexed) ring(r, i)],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.04),
                    end: Offset.zero,
                  ).animate(a),
                  child: c,
                ),
              ),
              child: detail,
            ),
          ),
        ],
      ),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict(this.v, this.green);
  final Verdict? v;
  final Color green;

  @override
  Widget build(BuildContext context) {
    final (IconData? i, Color c) = switch (v) {
      Verdict.works => (Icons.check, green),
      Verdict.partly => (Icons.remove, const Color(0xFFFFD166)),
      Verdict.problem => (Icons.close_rounded, const Color(0xFFFF7B7B)),
      null => (null, Colors.white38),
    };
    return Container(
      width: 16,
      height: 16,
      margin: const EdgeInsets.only(top: 1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.withValues(alpha: 0.22),
      ),
      child: i == null ? null : Icon(i, size: 11, color: c),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.c);
  final double v;
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(5);
    canvas.drawArc(
      r,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = c.withValues(alpha: 0.14),
    );
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = c
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2),
    );
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v || o.c != c;
}
