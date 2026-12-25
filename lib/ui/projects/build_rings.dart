import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/build_history.dart';
import '../../core/build_progress.dart';
import '../../core/testrun.dart';
import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/ai_key.dart' show SealedKey;
import '../store_scope.dart';
import '../../data/build_bells.dart' show hasBell;
import 'coming_up.dart' show buildRows, BuildRow, BuildBellButton;
import 'plan_editor.dart' show withPlan, planOverride;
import 'vibe_look.dart';
import '../../core/update_info.dart' show appBuild;
import '../settings/settings_screen.dart' show SettingsScreen;
import 'self_update.dart' show SelfUpdateButton;
import '../update_scope.dart' show UpdateScope;
import 'vibe_tabs.dart' show openVibeRun;

/// Build 342 (render r-build-rings): a ring per build on CI plus the
/// newest finished one. Tap a ring: its steps and its own changelog
/// below (not always the newest build's).
///
/// Build 357 (render r-vibe-whats-new-2, pick A): the build in focus has
/// the big ring (with its %), every other build a small progress ring
/// with no number; tap one to focus it. Under them: what's new in the
/// focused build (its Test Run cases). CI steps open from "steps ›".
/// [part]: the app page splits it (ring on top, what's new in the
/// Current tab); the Today card and project cards show it all, [dense].
class BuildRings extends StatefulWidget {
  const BuildRings({
    super.key,
    required this.listId,
    required this.run,
    this.part = BuildPart.all,
    this.dense = false,
    this.limit,
    this.glance = false,
  });

  /// Build 370: the Today card — just the builds on the way and what's
  /// new in them (no CI steps or update row; the app page has those).
  final bool glance;
  final int listId;
  final TestRun run;
  final BuildPart part;
  final bool dense;

  /// How many changes to list before "+N more ›" (null: all).
  final int? limit;

  @override
  State<BuildRings> createState() => _BuildRingsState();
}

enum BuildPart { all, top, news }

/// Build 357: the build in focus, shared by an app's ring and its
/// what's-new list (null: the live build, else the newest).
final _focus = Expando<Map<int, ValueNotifier<int?>>>();
ValueNotifier<int?> buildFocusOf(TaskStore store, int listId) =>
    (_focus[store] ??= {})[listId] ??= ValueNotifier<int?>(null);

/// Build 370 (render r-current-active): only builds on the way — live
/// runs and Claude's plan — soonest first. Past builds are in History; the
/// newest one shows only when nothing is on the way. A failed build drops
/// out once a later build is out or on the way.
List<RingBuild> focusRings(
  VibeSnapshot snap,
  List<BuildRow> rows,
  List<BuildRecord> history,
) {
  final all = ringBuilds(snap, rows, history);
  final active = [
    for (final r in all)
      if (!r.done) r,
  ];
  final newest = [
    snap.release,
    for (final r in active) r.build,
  ].fold(0, math.max);
  active.removeWhere((r) => r.failed && r.build < newest);
  active.sort((x, y) => x.build.compareTo(y.build));
  // Build 372: a finished build leaves right away (History has it).
  return active;
}

/// Build 374: Claude's guess ("~1 h", "~1.5 h", "~40 min", "~3 h") as
/// a wait (null if it isn't one, e.g. "after 367").
Duration? etaWait(String eta) {
  final m = RegExp(
    r'(\d+(?:\.\d+)?)\s*(h|hr|hrs|hour|hours|m|min|mins|minutes)\b',
  ).firstMatch(eta.toLowerCase());
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  final mins = m.group(2)!.startsWith('h') ? n * 60 : n;
  return Duration(minutes: mins.round());
}

/// Build 374: the builds on the way for an app (the Today card header).
List<RingBuild> ringsOnTheWay(TaskStore store, int id) {
  final sync = VibeSync.of(store);
  final snap = sync.snapshotOf(id);
  if (snap == null) return const [];
  final rows = buildRows(
    withPlan(snap, planOverride(store, id)),
    current: math.max(sync.testedOf(id), snap.release),
    now: store.now,
  );
  return focusRings(snap, rows, sync.historyOf(id));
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
    this.stage = '',
    this.eta = '',
  });
  final int build;

  /// Build 370: building / checking / queued / testing / planned.
  final String stage;

  /// Claude's guess for a build not on CI yet ("~1 h").
  final String eta;

  /// On CI now (has a live bar).
  bool get live => stage == 'building' || stage == 'checking';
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
          stage: r.stage == 'failed' ? '' : r.stage,
        )
      else if (r.stage != 'failed')
        // Build 370: planned / queued / testing, from Claude's note.
        RingBuild(
          r.build,
          fraction: 0,
          items: r.items,
          stage: r.stage,
          eta: r.eta,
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
  final _steps = <int, List<JobStep>>{};
  bool _showSteps = false;
  Timer? _tick;
  DateTime? _lastRuns;
  DateTime? _lastSteps;

  ValueNotifier<int?> get _picked =>
      buildFocusOf(StoreScope.read(context), widget.listId);

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  bool _moving = false;

  // Build 372: while it's on screen the runs are read again (every 60 s
  // with a build moving, else every 3 min, and right away when it opens
  // if they're over 30 s old), so it never sits on an old answer.
  void _live(bool moving) {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _moving = moving;
    if (_tick == null) {
      final sync = VibeSync.of(StoreScope.read(context));
      final at = sync.runsAt(widget.listId);
      if (at == null ||
          DateTime.now().difference(at) > const Duration(seconds: 30)) {
        _lastRuns = DateTime.now();
        sync.refreshRuns(widget.listId).then((_) {
          if (mounted) setState(() {});
        });
      }
    }
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      final every = _moving
          ? const Duration(seconds: 60)
          : const Duration(minutes: 3);
      if (_lastRuns == null || now.difference(_lastRuns!) > every) {
        _lastRuns = now;
        VibeSync.of(StoreScope.read(context)).refreshRuns(widget.listId);
      }
      if (_moving || now.second < 5) setState(() {});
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
  Widget build(BuildContext context) => ListenableBuilder(
    // The run's cases can arrive after the first frame.
    listenable: Listenable.merge([_picked, widget.run]),
    builder: (context, _) => _build(context, _picked.value),
  );

  Widget _build(BuildContext context, int? picked) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final id = widget.listId;
    final look = VibeLookScope.of(context);
    final dense = widget.dense;
    final snap = sync.snapshotOf(id);
    if (snap == null) return const SizedBox.shrink();
    final rows = buildRows(
      withPlan(snap, planOverride(store, id)),
      current: math.max(sync.testedOf(id), snap.release),
      now: store.now,
    );
    var rings = focusRings(snap, rows, sync.historyOf(id));
    if (widget.part != BuildPart.news) {
      final asked = int.tryParse(store.pref(pickRingKey(id)) ?? '');
      if (asked != null) {
        store.setQuietPref(pickRingKey(id), '');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _picked.value = asked;
        });
        picked = asked;
      }
    }
    if (rings.isEmpty) {
      // Build 372: nothing on the way: say so (no old build here).
      if (widget.part == BuildPart.news) return const SizedBox.shrink();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _live(false);
      });
      return Container(
        key: ValueKey('build-none-$id'),
        width: double.infinity,
        padding: EdgeInsets.all(widget.dense ? 12 : 16),
        decoration: BoxDecoration(
          color: look.ink.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(widget.dense ? 14 : 18),
          border: Border.all(color: look.ink.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nothing on the way right now',
              style: TextStyle(
                fontFamily: look.statusFont,
                fontSize: widget.dense ? 13 : 15,
                fontWeight: FontWeight.w800,
                color: look.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'New builds show here as soon as Claude starts one. '
              'Finished ones are in History.',
              style: TextStyle(
                fontFamily: look.statusFont,
                fontSize: widget.dense ? 10 : 11,
                color: look.sub,
              ),
            ),
          ],
        ),
      );
    }
    final moving = rings.any((r) => !r.done && !r.failed);
    final sel =
        rings.where((r) => r.build == picked).firstOrNull ??
        rings.firstWhere(
          (r) => !r.done && !r.failed,
          orElse: () => rings.first,
        );
    if (widget.part != BuildPart.news) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _live(moving);
        if (_showSteps) _loadSteps(sel);
      });
    }
    final green = look.ink;
    const red = Color(0xFFFF7B7B);
    TextStyle mono(double s, Color c, {FontWeight w = FontWeight.w700}) =>
        TextStyle(
          fontFamily: look.statusFont,
          fontSize: s,
          fontWeight: w,
          color: c,
        );
    Color colorOf(RingBuild r) => r.failed ? red : green;
    double fillOf(RingBuild r) =>
        r.done ? 1 : r.fraction.clamp(0.04, 1.0).toDouble();
    // Build 374 (render r-builds-glance-2): plain words for each stage.
    String stateOf(RingBuild r) => r.failed
        ? 'failed'
        : r.done
        ? 'done'
        : r.live || r.stage.isEmpty
        ? 'building now'
        : switch (r.stage) {
            'testing' => 'being tested',
            'queued' => 'starts next',
            _ => r.stage,
          };
    // How long until it's out: the live bar, else Claude's guess.
    Duration? waitOf(RingBuild r) => r.done || r.failed
        ? null
        : r.live || r.stage.isEmpty
        ? r.left
        : etaWait(r.eta);
    String inOf(Duration d) => d.inMinutes < 60
        ? 'in ${math.max(1, d.inMinutes)} min'
        : 'in ~${(d.inMinutes / 60).toStringAsFixed(d.inMinutes % 60 == 0 || d.inMinutes >= 180 ? 0 : 1)} h';
    String clock(Duration d) =>
        TimeOfDay.fromDateTime(store.now.add(d)).format(context);
    // Build 370: how long until each build is out, on its ring.
    // Build 374: when each one goes live, as a clock time.
    String shortOf(RingBuild r) {
      if (r.failed) return 'failed';
      if (r.done) return 'out';
      final w = waitOf(r);
      if (w == null) return r.eta.isEmpty ? r.stage : r.eta;
      if (w == Duration.zero) return 'soon';
      return '~${clock(w)}';
    }

    String subOf(RingBuild r) => r.failed
        ? 'tell Claude'
        : r.done
        ? (r.at == null
              ? 'out'
              : 'out ${TimeOfDay.fromDateTime(r.at!.toLocal()).format(context)}')
        : waitOf(r) == null
        ? (r.eta.isEmpty ? 'time not known yet' : r.eta)
        : waitOf(r) == Duration.zero
        ? 'almost there'
        : 'live ~${clock(waitOf(r)!)} · ${inOf(waitOf(r)!)}';

    // Build 372: how fresh the builds are. Stale (GitHub's hourly limit,
    // no Wi-Fi): say so, and what still updates.
    final runsAt = sync.runsAt(id);
    final (String, bool)? fresh = runsAt == null
        ? null
        : () {
            final ago = store.now.difference(runsAt);
            if (ago > const Duration(minutes: 5)) {
              final keyed = SealedKey.github.has(store);
              return (
                keyed
                    ? 'builds checked ${ago.inMinutes} min ago · GitHub isn’t answering'
                    : 'builds checked ${ago.inMinutes} min ago · GitHub’s hourly limit · add a key ›',
                !keyed,
              );
            }
            return (
              ago.inSeconds < 60
                  ? 'checked ${math.max(1, ago.inSeconds)} s ago'
                  : 'checked ${ago.inMinutes} min ago',
              false,
            );
          }();

    // The big ring: the build in focus, with its %.
    Widget focus() {
      final c = colorOf(sel);
      final size = dense ? 58.0 : 86.0;
      final toTest = widget.run.toTest;
      final testBuild = toTest.isEmpty
          ? 0
          : toTest.map((t) => t.build).reduce(math.max);
      Widget chip(String key, String text, VoidCallback onTap, {Color? ink}) =>
          InkWell(
            key: ValueKey(key),
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (ink ?? look.sub).withValues(alpha: 0.4),
                ),
              ),
              child: Text(text, style: mono(10, ink ?? look.sub)),
            ),
          );
      return _Breathe(
        color: c,
        on: !sel.done && !sel.failed && !look.classic,
        radius: dense ? 16 : 18,
        child: Container(
          key: ValueKey('build-focus-$id'),
          padding: EdgeInsets.all(dense ? 10 : 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.withValues(alpha: 0.16), c.withValues(alpha: 0.05)],
            ),
            borderRadius: BorderRadius.circular(dense ? 16 : 18),
            border: Border.all(color: c.withValues(alpha: 0.45), width: 1.5),
            boxShadow: look.classic
                ? null
                : [BoxShadow(color: c.withValues(alpha: 0.14), blurRadius: 22)],
          ),
          child: Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: fillOf(sel)),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => SizedBox(
                  width: size,
                  height: size,
                  child: CustomPaint(
                    painter: _Ring(
                      v,
                      c,
                      width: dense ? 6 : 8,
                      dashed:
                          !(sel.live || sel.stage.isEmpty) &&
                          !sel.done &&
                          !sel.failed,
                    ),
                    child: Center(
                      child: Text(
                        sel.failed
                            ? '✕'
                            : sel.done
                            ? '✓'
                            : !(sel.live || sel.stage.isEmpty)
                            ? (sel.stage == 'queued' ? 'next' : '…')
                            : '${(v * 100).floor().clamp(1, 99)}%',
                        key: ValueKey('build-ring-pct-$id-${sel.build}'),
                        style: mono(
                          sel.done || sel.failed
                              ? (dense ? 18 : 24)
                              : (dense ? 14 : 19),
                          c,
                          w: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: dense ? 10 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${sel.build} · ${stateOf(sel)}',
                      key: ValueKey('build-focus-title-$id'),
                      style: mono(dense ? 14 : 18, c, w: FontWeight.w800),
                    ),
                    Text(
                      subOf(sel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: mono(
                        dense ? 10 : 11,
                        look.sub,
                        w: FontWeight.w400,
                      ),
                    ),
                    if (fresh != null)
                      GestureDetector(
                        key: ValueKey('build-fresh-$id'),
                        onTap: fresh.$2
                            ? () =>
                                  Navigator.of(context)
                                      .push(SettingsScreen.route())
                            : null,
                        child: Text(
                          fresh.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(
                            dense ? 8.5 : 9.5,
                            fresh.$2
                                ? const Color(0xFFFFD166)
                                : look.sub.withValues(alpha: 0.75),
                            w: FontWeight.w400,
                          ),
                        ),
                      ),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        // Build 357: the only "to test" sign left, small.
                        if (testBuild > 0)
                          chip(
                            'build-test-$id',
                            '🧪 test $testBuild',
                            () => openVibeRun(context, widget.run, id, 2),
                            ink: green,
                          ),
                        if (!widget.glance)
                          chip(
                            'build-steps-$id',
                            _showSteps ? 'steps ˅' : 'steps ›',
                            () => setState(() => _showSteps = !_showSteps),
                          ),
                        if (!sel.done && !sel.failed)
                          BuildBellButton(listId: id, number: sel.build),
                        // Build 372: a newer Calm Tasks is out: a small
                        // chip, not a row (Current is for builds on the way).
                        if (!widget.glance &&
                            sync.repoOf(id) == ownRepo &&
                            snap.release > appBuild)
                          chip(
                            'self-update-chip-$id',
                            '⬇ get ${snap.release}',
                            () async {
                              final u = UpdateScope.maybeOf(context);
                              if (u == null || !u.supported) {
                                await Navigator.of(context)
                                    .push(SettingsScreen.route());
                                return;
                              }
                              if (!u.hasUpdate) await u.check(force: true);
                              if (u.hasUpdate) await u.downloadAndInstall();
                            },
                            ink: SelfUpdateButton.teal,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // A small progress ring: no number.
    Widget small(RingBuild r) {
      final c = colorOf(r);
      final on = r.build == sel.build;
      final d = dense ? 20.0 : 24.0;
      return GestureDetector(
        key: ValueKey('build-ring-$id-${r.build}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _picked.value = r.build,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          width: dense ? 52 : 60,
          margin: const EdgeInsets.only(right: 6),
          padding: const EdgeInsets.symmetric(vertical: 5),
          transform: Matrix4.translationValues(0, on ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: on ? c.withValues(alpha: 0.14) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: on ? c : look.border,
              width: on ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: fillOf(r)),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => SizedBox(
                  width: d,
                  height: d,
                  child: CustomPaint(
                    painter: _Ring(
                      v,
                      c,
                      width: 3.5,
                      dashed:
                          !(r.live || r.stage.isEmpty) && !r.done && !r.failed,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text('${r.build}', style: mono(9.5, on ? c : look.sub)),
              Text(
                shortOf(r),
                key: ValueKey('build-ring-left-$id-${r.build}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(8.5, look.sub, w: FontWeight.w400),
              ),
            ],
          ),
        ),
      );
    }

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

    final head = <Widget>[
      focus(),
      if (_showSteps && !widget.glance)
        Padding(
          key: ValueKey('build-steps-list-$id'),
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
          child: steps == null
              ? Text(
                  sel.runId <= 0 ? 'No CI steps for this build.' : 'Loading…',
                  style: TextStyle(fontSize: 12, color: look.sub),
                )
              : Column(children: [for (final s in steps) step(s)]),
        ),
    ];
    // Build 374: every build on the way, small; tap one.
    final rowParts = <Widget>[
      if (rings.length > 1) ...[
        const SizedBox(height: 8),
        Text(
          '// all builds on the way · tap one',
          key: ValueKey('build-ring-label-$id'),
          style: mono(10, look.sub, w: FontWeight.w400),
        ),
        const SizedBox(height: 4),
      ] else
        const SizedBox(height: 8),
      if (rings.length > 1)
        SingleChildScrollView(
          key: ValueKey('build-ring-row-$id'),
          scrollDirection: Axis.horizontal,
          child: Row(children: [for (final r in rings) small(r)]),
        ),
    ];
    final top = Column(
      key: ValueKey('build-rings-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [...head, ...rowParts],
    );
    if (widget.part == BuildPart.top) return top;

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
    final limit = widget.limit;
    final cases = limit == null ? ch.cases : ch.cases.take(limit).toList();
    final lines = limit == null
        ? ch.lines
        : ch.lines.take(math.max(0, limit - cases.length)).toList();
    final more =
        ch.cases.length + ch.lines.length - cases.length - lines.length;
    final news = Column(
      key: ValueKey('build-ring-detail-$id-${sel.build}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              sel.done || sel.failed ? "// what's new in " : "// what's in ",
              style: mono(11, look.sub),
            ),
            Text('${sel.build}', style: mono(13, green, w: FontWeight.w800)),
            const SizedBox(width: 8),
            if (repo != null && hasBell(store, repo, sel.build))
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  '🔔 on',
                  style: mono(10.5, const Color(0xFFFFD166)),
                ),
              ),
            Expanded(
              child: Text(
                ch.cases.isNotEmpty
                    ? '${ch.cases.length} ${ch.cases.length == 1 ? 'change' : 'changes'}'
                    : sel.done || sel.failed
                    ? 'from the commit'
                    : 'planned',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mono(10, look.sub, w: FontWeight.w400),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (ch.cases.isEmpty && ch.lines.isEmpty)
          Text(
            'No notes for this build.',
            style: TextStyle(fontSize: 12, color: look.sub),
          ),
        for (final c in cases)
          InkWell(
            key: ValueKey('build-ring-case-${c.id}'),
            onTap: () => openVibeRun(context, widget.run, id, 2, focus: c.id),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: dense ? 3 : 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Verdict(widget.run.resultOf(c.id).verdict, green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.title,
                      style: TextStyle(
                        fontSize: dense ? 12 : 12.5,
                        fontWeight: FontWeight.w600,
                        color: look.text,
                      ),
                    ),
                  ),
                  if (!dense) Text('›', style: TextStyle(color: look.sub)),
                ],
              ),
            ),
          ),
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              '+ $l',
              style: TextStyle(fontSize: 12.5, color: look.text),
            ),
          ),
        if (more > 0)
          InkWell(
            key: ValueKey('build-ring-more-$id'),
            onTap: () => openVibeRun(context, widget.run, id, 2),
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('+$more more ›', style: mono(10.5, green)),
            ),
          ),
      ],
    );
    final animatedNews = AnimatedSwitcher(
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
      child: news,
    );
    if (widget.part == BuildPart.news) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: look.panel,
          border: Border.all(color: green.withValues(alpha: 0.25)),
          borderRadius: BorderRadius.circular(look.radius),
        ),
        child: animatedNews,
      );
    }
    // Build 374 (Today card): the front build, what's in it, then the
    // others small.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          key: ValueKey('build-rings-$id'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: head,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: animatedNews,
        ),
        ...rowParts,
      ],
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
  _Ring(this.v, this.c, {this.width = 7, this.dashed = false});
  final double v;

  /// Build 370: a build not on CI yet (planned / queued).
  final bool dashed;
  final Color c;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(width / 2 + 1);
    if (dashed) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = c.withValues(alpha: 0.6);
      const n = 14;
      for (var i = 0; i < n; i++) {
        canvas.drawArc(r, 2 * math.pi * i / n, math.pi / n, false, p);
      }
      return;
    }
    canvas.drawArc(
      r,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = c.withValues(alpha: 0.14),
    );
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = c
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2),
    );
  }

  @override
  bool shouldRepaint(_Ring o) =>
      o.v != v || o.c != c || o.width != width || o.dashed != dashed;
}

/// Build 357: a soft glow that breathes around the ring while its build
/// runs (still with reduced motion and in tests).
class _Breathe extends StatefulWidget {
  const _Breathe({
    required this.color,
    required this.on,
    required this.radius,
    required this.child,
  });
  final Color color;
  final bool on;
  final double radius;
  final Widget child;

  @override
  State<_Breathe> createState() => _BreatheState();
}

class _BreatheState extends State<_Breathe>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  void _sync() {
    final go =
        widget.on &&
        !MediaQuery.disableAnimationsOf(context) &&
        !Platform.environment.containsKey('FLUTTER_TEST');
    if (go && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!go) {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Breathe old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.radius),
        boxShadow: widget.on
            ? [
                BoxShadow(
                  color: widget.color.withValues(
                    alpha: 0.10 + 0.22 * Curves.easeInOut.transform(_c.value),
                  ),
                  blurRadius: 14 + 14 * _c.value,
                ),
              ]
            : null,
      ),
      child: child,
    ),
    child: widget.child,
  );
}
