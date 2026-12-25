import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../../data/build_bells.dart';
import '../../platform/notifications.dart';
import 'plan_editor.dart';

import '../../core/build_progress.dart';
import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';
import '../../core/update_info.dart' show appBuild;
import '../store_scope.dart';
import 'self_update.dart';
import 'project_test_run.dart' show RefreshButton;
import 'vibe_panel.dart';

/// Chip label, chip background, text color for a build's stage.
(String, Color, Color) stageLook(String stage) => switch (stage) {
  'building' => ('Building', const Color(0xFFECE6F8), const Color(0xFF6A4FB3)),
  'checking' ||
  'testing' => ('Checking', const Color(0xFFFBF0D6), const Color(0xFFA87B1F)),
  'queued' => ('Queued', const Color(0xFFE6EAF2), const Color(0xFF566A8A)),
  // Build 273: a soft rose that sits with the other chips, not alarm red.
  'failed' => (
    'Didn\'t finish',
    const Color(0xFFF3E1E6),
    const Color(0xFF9A4A5E),
  ),
  _ => ('Planned', const Color(0xFFE3EFE3), const Color(0xFF4F7D50)),
};

/// One build in the Builds box: live from GitHub, planned by Claude, or
/// both.
class BuildRow {
  const BuildRow({
    required this.build,
    required this.stage,
    this.live,
    this.eta = '',
    this.items = const [],
  });
  final int build;
  final String stage;
  final BuildProgress? live;
  final String eta;
  final List<String> items;
}

/// Live runs (with bars) and Claude's plan (`coming` in the status note)
/// merged by build number.
List<BuildRow> buildRows(
  VibeSnapshot snap, {
  required int current,
  required DateTime now,
  bool newestFirst = false,
}) {
  final rows = <int, BuildRow>{};
  final coming = {for (final c in comingBuilds(snap)) c.build: c};
  for (final b in buildsInFlight(snap.runs, current: current, now: now)) {
    if (b.stage == BuildStage.ready || b.build <= 0) continue;
    final c = coming[b.build];
    rows[b.build] = BuildRow(
      build: b.build,
      stage: switch (b.stage) {
        BuildStage.checking => 'checking',
        BuildStage.failed => 'failed',
        _ => 'building',
      },
      live: b,
      eta: b.stage == BuildStage.failed || b.left == Duration.zero
          ? ''
          : '~${b.left.inMinutes.clamp(1, 999)} min',
      items: c?.items ?? const [],
    );
  }
  for (final c in coming.values) {
    rows.putIfAbsent(
      c.build,
      () =>
          BuildRow(build: c.build, stage: c.stage, eta: c.eta, items: c.items),
    );
  }
  return rows.values.toList()
    ..sort((a, b) => newestFirst ? b.build - a.build : a.build - b.build);
}

/// "Builds": the build bar and "Coming up" in one box (build 235). Each
/// build is a row with its own bar (purple building, amber checking,
/// dashed queued, dotted planned) and, opened, what's in it. Folded it
/// shows the builds that are moving; open, every build plus search. The
/// same box on the Today card, the project page and Test Run.
class BuildsBox extends StatefulWidget {
  const BuildsBox({super.key, required this.listId});
  final int listId;

  @override
  State<BuildsBox> createState() => _BuildsBoxState();
}

class _BuildsBoxState extends State<BuildsBox> {
  bool _open = false;
  String _q = '';
  final _shown = <int>{};
  final _hidden = <int>{};
  Timer? _tick;
  DateTime? _lastFetch;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// While a build moves: the bars creep every 5 s, GitHub every 90 s.
  void _keepLive(bool moving) {
    if (!moving) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (_lastFetch == null ||
          now.difference(_lastFetch!) > const Duration(seconds: 90)) {
        _lastFetch = now;
        VibeSync.of(StoreScope.read(context)).refreshRuns(widget.listId);
      }
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final box = _box(context);
    final store = StoreScope.of(context);
    final id = widget.listId;
    final sync = VibeSync.of(store);
    final out = sync.snapshotOf(id)?.release ?? 0;
    // Calm Tasks itself: a newer build is out and the ready box isn't
    // showing it: download it right here (build 241).
    if (sync.repoOf(id) != ownRepo ||
        out <= appBuild ||
        readyBoxShown(store, id)) {
      return box;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box,
        Padding(
          key: ValueKey('self-update-row-$id'),
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Build $out is out · you have $appBuild',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              SelfUpdateButton(number: out),
            ],
          ),
        ),
      ],
    );
  }

  Widget _box(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final snap = sync.snapshotOf(widget.listId);
    final id = widget.listId;
    final newestFirst = buildsNewestFirst(store);
    final rows = snap == null
        ? const <BuildRow>[]
        : buildRows(
            // Your edited plan (build 263) shows until Claude's changes.
            withPlan(snap, planOverride(store, id)),
            current: [
              sync.testedOf(id),
              snap.release,
            ].reduce((a, b) => a > b ? a : b),
            now: store.now,
            newestFirst: newestFirst,
          );
    final moving = rows.any(
      (r) => r.stage == 'building' || r.stage == 'checking',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keepLive(moving);
    });
    // Nothing on the way: the green "All builds done" bar (for a day).
    if (rows.isEmpty) return ProjectBuildBar(listId: id);

    final live = [
      for (final r in rows)
        if (r.live != null) r,
    ];
    // Build 296: nothing building, only plans: the build bar ("All builds
    // done") still shows, with the plan under it.
    if (live.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProjectBuildBar(listId: id),
          _planned(context, rows, live, snap),
        ],
      );
    }
    return _planned(context, rows, live, snap);
  }

  Widget _planned(
    BuildContext context,
    List<BuildRow> rows,
    List<BuildRow> live,
    VibeSnapshot? snap,
  ) {
    final id = widget.listId;
    final store = StoreScope.of(context);
    final newestFirst = buildsNewestFirst(store);
    final scheme = Theme.of(context).colorScheme;
    final q = _q.trim().toLowerCase();
    // Folded: the moving builds, or the next planned one.
    final folded = live.isNotEmpty ? live : [rows.first];
    final rest = rows.length - folded.length;
    final shown = !_open
        ? folded
        : [
            for (final r in rows)
              if (q.isEmpty || _matches(r, q).isNotEmpty) r,
          ];
    final planned = rows.every((r) => r.live == null);
    final count = _open && q.isNotEmpty
        ? '${shown.length} ${shown.length == 1 ? 'match' : 'matches'}'
        : '${rows.length} ${planned ? 'planned' : 'on the way'}';
    return Container(
      key: ValueKey('coming-$id'),
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('coming-toggle-$id'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 2, 0),
              child: LayoutBuilder(
                builder: (context, box) {
                  // Build 336: compact a bit sooner (the % made rows busier).
                  final narrow = box.maxWidth < 430;
                  return Row(
                    children: [
                      const Icon(Icons.construction_rounded, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Builds',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      // Build 320: the plan editor, easy to find.
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: EditPlanButton(listId: id, compact: narrow),
                      ),
                      Text(
                        count,
                        key: ValueKey('coming-count-$id'),
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: const Duration(milliseconds: 220),
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: scheme.primary,
                        ),
                      ),
                      RefreshButton(listId: id, small: true),
                    ],
                  );
                },
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_open) ...[
                    TextField(
                      key: ValueKey('coming-search-$id'),
                      onChanged: (v) => setState(() => _q = v),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search coming features',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: BuildOrderToggle(
                          key: ValueKey('builds-order-$id'),
                          newestFirst: newestFirst,
                          onTap: () {
                            setBuildsNewestFirst(store, !newestFirst);
                            setState(() {});
                          },
                        ),
                      ),
                    ),
                  ],
                  if (_open && shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        'Nothing coming matches "$_q".',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  if (planSent(store, id))
                    Container(
                      key: ValueKey('plan-sent-$id'),
                      margin: const EdgeInsets.only(top: 6, bottom: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        '✓ Your plan was sent · waiting for Claude to pick it up',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  for (final (i, r) in shown.indexed)
                    _row(context, r, q, snap, first: i == 0),
                  if (!_open && rest > 0)
                    InkWell(
                      key: ValueKey('coming-more-$id'),
                      onTap: () => setState(() => _open = true),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '+$rest ${rows.skip(folded.length).every((r) => r.live == null) ? 'planned' : 'more'} ▾',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<String> _matches(BuildRow b, String q) => [
    for (final i in b.items)
      if (i.toLowerCase().contains(q) || '${b.build}'.contains(q)) i,
  ];

  Widget _row(
    BuildContext context,
    BuildRow b,
    String q,
    VibeSnapshot? snap, {
    required bool first,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.of(context);
    final (label, bg, fg) = stageLook(b.stage);
    final canOpen = b.items.isNotEmpty;
    // Searching opens what matches; otherwise rows open on a tap (and
    // everything opens when the box does, as in the render).
    final open =
        canOpen &&
        (q.isNotEmpty
            ? !_hidden.contains(b.build)
            : _shown.contains(b.build) ||
                  (_open && b.live != null && !_hidden.contains(b.build)));
    final items = q.isEmpty ? b.items : _matches(b, q);
    final soFar = b.live != null && b.stage != 'failed'
        ? soFarText(snap, b.build, store.now).replaceFirst(' · ', '')
        : '';
    // Build 336: every moving build shows its own live numbers.
    final moving = b.live != null && b.stage != 'failed';
    final nums = moving ? liveNumbers(b.live!, store.now) : null;
    final doneAt = nums == null
        ? ''
        : MaterialLocalizations.of(context)
              .formatTimeOfDay(TimeOfDay.fromDateTime(nums.doneAt));
    final sub = [
      if (nums != null) ...[
        nums.slow
            ? 'Taking longer than usual'
            : '~${nums.minutesLeft} min left · done ~$doneAt',
        if (soFar.isNotEmpty) soFar,
      ] else if (soFar.isNotEmpty)
        soFar,
      if (!open && b.items.isNotEmpty) b.items.first,
    ].join(' · ');
    return Container(
      key: ValueKey('coming-build-${b.build}'),
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(
                top: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
      ),
      child: InkWell(
        // Build 320: hold a planned build to edit just that one.
        onLongPress: b.live == null
            ? () => openPlanEditor(context, widget.listId, build: b.build)
            : null,
        onTap: !canOpen
            ? null
            : () => setState(() {
                if (open) {
                  _shown.remove(b.build);
                  _hidden.add(b.build);
                } else {
                  _hidden.remove(b.build);
                  _shown.add(b.build);
                }
              }),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    open
                        ? Icons.arrow_drop_down_rounded
                        : Icons.arrow_right_rounded,
                    size: 20,
                    color: canOpen
                        ? scheme.onSurfaceVariant
                        : Colors.transparent,
                  ),
                  Text(
                    '${b.build}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (nums != null)
                    TweenAnimationBuilder<double>(
                      key: ValueKey('coming-pct-${b.build}'),
                      tween: Tween(end: nums.percent.toDouble()),
                      duration: const Duration(milliseconds: 900),
                      builder: (_, v, _) => Text(
                        '${v.round()}%',
                        style: TextStyle(
                          color: nums.slow ? const Color(0xFFB7791F) : fg,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    )
                  else if (b.eta.isNotEmpty)
                    Text(
                      b.eta,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  if (b.stage != 'failed')
                    BuildBellButton(
                      listId: widget.listId,
                      number: b.build,
                      fg: fg,
                      bg: bg,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              KeyedSubtree(
                key: ValueKey('coming-bar-${b.build}'),
                child: moving
                    ? _LiveShine(child: _bar(b, fg, bg))
                    : _bar(b, fg, bg),
              ),
              if (sub.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    sub,
                    key: ValueKey('coming-live-${b.build}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (open)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 4, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final i in items)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('•  '),
                              Expanded(child: _marked(context, i, q)),
                            ],
                          ),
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

  /// A live build fills its bar; a queued one is dashed, a planned one
  /// dotted (no time to show yet).
  Widget _bar(BuildRow b, Color fg, Color bg) {
    final live = b.live;
    if (live == null) {
      final queued = b.stage == 'queued';
      return CustomPaint(
        size: const Size(double.infinity, 6),
        painter: _DashBar(
          fg.withValues(alpha: queued ? 0.35 : 0.3),
          dash: queued ? 8 : 3,
          gap: queued ? 5 : 6,
        ),
      );
    }
    final bad = b.stage == 'failed';
    final color = bad
        ? const Color(0xFFC98A9A)
        : b.stage == 'checking'
        ? const Color(0xFFD6A43C)
        : vibeColor;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: bad ? 1 : live.fraction),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 6,
          color: color,
          backgroundColor: color.withValues(alpha: 0.18),
        ),
      ),
    );
  }

  /// The item with the search words highlighted.
  Widget _marked(BuildContext context, String s, String q) {
    final base = TextStyle(
      fontSize: 13,
      height: 1.35,
      color: Theme.of(context).colorScheme.onSurface,
    );
    if (q.isEmpty) return Text(s, style: base);
    final spans = <TextSpan>[];
    final low = s.toLowerCase();
    var at = 0;
    while (true) {
      final i = low.indexOf(q, at);
      if (i < 0) break;
      if (i > at) spans.add(TextSpan(text: s.substring(at, i)));
      spans.add(
        TextSpan(
          text: s.substring(i, i + q.length),
          style: const TextStyle(backgroundColor: Color(0xFFFFF1B8)),
        ),
      );
      at = i + q.length;
    }
    spans.add(TextSpan(text: s.substring(at)));
    return Text.rich(TextSpan(style: base, children: spans));
  }
}

/// Build 336: a soft light sweeping along a moving build's bar (still
/// with Reduce motion; once in tests).
class _LiveShine extends StatefulWidget {
  const _LiveShine({required this.child});
  final Widget child;

  @override
  State<_LiveShine> createState() => _LiveShineState();
}

class _LiveShineState extends State<_LiveShine>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (Platform.environment.containsKey('FLUTTER_TEST')) {
      if (!_c.isAnimating && _c.value == 0) _c.forward();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (r) {
            final x = -0.4 + _c.value * 1.8;
            return LinearGradient(
              colors: const [
                Color(0x00FFFFFF),
                Color(0x66FFFFFF),
                Color(0x00FFFFFF),
              ],
              stops: [
                (x - 0.15).clamp(0.0, 1.0),
                x.clamp(0.0, 1.0),
                (x + 0.15).clamp(0.0, 1.0),
              ],
            ).createShader(r);
          },
          child: child,
        ),
      ),
    ),
  );
}

class _DashBar extends CustomPainter {
  _DashBar(this.color, {required this.dash, required this.gap});
  final Color color;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final r = Radius.circular(size.height / 2);
    for (var x = 0.0; x < size.width; x += dash + gap) {
      final w = (x + dash > size.width) ? size.width - x : dash;
      canvas.drawRRect(RRect.fromLTRBR(x, 0, x + w, size.height, r), p);
    }
  }

  @override
  bool shouldRepaint(_DashBar old) =>
      old.color != color || old.dash != dash || old.gap != gap;
}

/// The 🔔 on a build (build 263): on = your phone gets a notification when
/// that build finishes, even with the app closed.
class BuildBellButton extends StatelessWidget {
  const BuildBellButton({
    super.key,
    required this.listId,
    required this.number,
    this.fg,
    this.bg,
  });
  final int listId;
  final int number;

  /// The build's stage colors, so the bell matches its pill.
  final Color? fg;
  final Color? bg;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final repo = VibeSync.of(store).repoOf(listId);
    if (repo == null) return const SizedBox.shrink();
    final on = hasBell(store, repo, number);
    final scheme = Theme.of(context).colorScheme;
    final ink = fg ?? scheme.primary;
    final tint = bg ?? scheme.primaryContainer;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: on
            ? 'Notifying you when $number finishes · tap to stop'
            : 'Notify me when $number finishes',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('bell-$listId-$number'),
            customBorder: const StadiumBorder(),
            onTap: () async {
              final name = store.index.list(listId)?.name ?? repo;
              final now = await toggleBell(store, repo, number, name);
              if (!context.mounted) return;
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      now
                          ? "🔔 We'll notify you when $number finishes"
                          : 'Bell off for $number',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              width: 30,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                // Same pill as the stage chip: tinted off, filled on.
                color: on ? ink : tint.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  if (on)
                    BoxShadow(
                      color: ink.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                ],
              ),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(on),
                tween: Tween(begin: on ? -0.35 : 0, end: 0),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (context, t, child) =>
                    Transform.rotate(angle: t, child: child),
                child: Icon(
                  on
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded,
                  size: 15,
                  color: on
                      ? (ThemeData.estimateBrightnessForColor(ink) ==
                                Brightness.dark
                            ? Colors.white
                            : Colors.black87)
                      : ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Each app's notification settings (build 263).
Future<void> showAppNotify(BuildContext context, int listId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final store = StoreScope.of(context);
        final n = AppNotify.of(store, listId);
        final name = store.index.list(listId)?.name ?? 'This app';
        Widget row(
          String key,
          String title,
          String sub,
          bool v,
          AppNotify Function(bool) set,
        ) => SwitchListTile(
          key: ValueKey('notify-$key'),
          title: Text(title),
          subtitle: Text(sub),
          value: v,
          onChanged: (x) async {
            if (x) {
              unawaited(
                Notifications.request().then<void>((_) {}, onError: (_) {}),
              );
            }
            await set(x).save(store, listId);
            // Bells follow the new settings right away.
            unawaited(VibeSync.of(store).noticeQuestions());
          },
        );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  '🔔 Notify me about $name',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              row(
                'last',
                'Last planned build is done',
                'One notification when the newest planned build finishes: '
                    'everything you asked for is in',
                n.last,
                (x) => n.copyWith(last: x),
              ),
              row(
                'each',
                'Every build is done',
                'Each build as it finishes',
                n.each,
                (x) => n.copyWith(each: x),
              ),
              row(
                'ready',
                'Ready to test',
                'A build you haven\'t tested is out',
                n.ready,
                (x) => n.copyWith(ready: x),
              ),
              row(
                'question',
                'Claude has a question',
                'The app is waiting on you',
                n.question,
                (x) => n.copyWith(question: x),
              ),
              row(
                'failed',
                'A build failed',
                'So you can tell Claude',
                n.failed,
                (x) => n.copyWith(failed: x),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Text(
                  'Tap the 🔔 next to any build number to be told about just '
                  'that build. Android checks about every 15 minutes, even '
                  'with the app closed.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        );
      },
    );

/// Build 320: "✎ Edit plan" on the Builds card (the plan editor used to
/// be only an icon by the repo name).
class EditPlanButton extends StatelessWidget {
  const EditPlanButton({super.key, required this.listId, this.compact = false});
  final int listId;

  /// Narrow cards: just the ✎.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sent = planSent(StoreScope.of(context), listId);
    final style = TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: 12.5,
      color: sent ? scheme.primary : scheme.onPrimary,
    );
    return Material(
      color: sent ? Colors.transparent : scheme.primary,
      shape: StadiumBorder(side: BorderSide(color: scheme.primary, width: 1.4)),
      child: InkWell(
        key: ValueKey('edit-plan-$listId'),
        customBorder: const StadiumBorder(),
        onTap: () => openPlanEditor(context, listId),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 11,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_rounded, size: 14, color: style.color),
              if (!compact) ...[
                const SizedBox(width: 5),
                Text('Edit plan', style: style),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
