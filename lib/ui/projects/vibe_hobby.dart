import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/page_theme.dart';
import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import 'render_review.dart' show openRenders;
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';
import 'coming_up.dart';
import 'page_theme_ui.dart';
import 'project_logo.dart';
import 'project_screen.dart';
import 'question_box.dart';
import 'vibe_panel.dart';
import 'glow_icons.dart';
import 'vibe_look.dart';
import 'vibe_tabs.dart' show setVibeTab;
import 'vibe_themes.dart';
import '../../core/build_history.dart';
import 'plan_editor.dart' show withPlan, planOverride;
import 'build_rings.dart' show ringBuilds, pickRingKey;

/// Vibe Coding as a hobby (build 263): one card on Today with the apps in a
/// row (tap = its info in the card, tap again = its page), and a page with
/// Building / Testing over an animated code background.

/// The apps (projects linked to a GitHub repo) directly in [areaId].
List<TaskList> vibeApps(TaskStore store, int areaId) {
  final sync = VibeSync.of(store);
  return [
    for (final l in store.index.childLists(areaId))
      if (l.isProject && sync.repoOf(l.id) != null) l,
  ];
}

/// A hobby with vibe code apps in it.
bool isVibeHobby(TaskStore store, int areaId) =>
    vibeApps(store, areaId).isNotEmpty;

Color vibeLight(VibeState? s) => switch (s?.kind) {
  VibeKind.question => askColor,
  VibeKind.render => renderColor,
  VibeKind.failed => const Color(0xFFE5534B),
  VibeKind.ready => const Color(0xFFF2C94C),
  VibeKind.building || VibeKind.working => const Color(0xFFF0A04B),
  _ => const Color(0xFF3CB371),
};

String vibeStatusText(VibeState? s) => switch (s?.kind) {
  VibeKind.question => 'waiting on you',
  VibeKind.render => renderCountText(s!.build),
  VibeKind.failed => 'build ${s!.build} failed',
  VibeKind.ready => 'build ${s!.build} ready to test',
  VibeKind.building => 'building ${s!.build}',
  VibeKind.working => 'Claude is working',
  _ => 'idle',
};

int _order(VibeState? s) => switch (s?.kind) {
  VibeKind.question => 0,
  VibeKind.render => 0,
  VibeKind.failed => 1,
  VibeKind.ready => 2,
  VibeKind.building => 3,
  VibeKind.working => 4,
  _ => 5,
};

/// Apps that need you first, then building, then the rest (stable).
List<TaskList> vibeSorted(TaskStore store, List<TaskList> apps) {
  final sync = VibeSync.of(store);
  final keyed = [
    for (final (i, a) in apps.indexed) (_order(sync.stateOf(a.id)), i, a),
  ]..sort((x, y) => x.$1 != y.$1 ? x.$1 - y.$1 : x.$2 - y.$2);
  return [for (final k in keyed) k.$3];
}

/// Builds shipped in the last 7 days, across [apps].
int shippedThisWeek(TaskStore store, Iterable<int> apps) {
  final ids = apps.toSet();
  final since = store.now.subtract(const Duration(days: 7));
  return VibeSync.of(store).shipped
      .where((e) => ids.contains(e.$1) && e.$3.isAfter(since))
      .length;
}

void _openApp(BuildContext context, int id) =>
    Navigator.of(context).push(ProjectScreen.route(id));

/// An app's icon: its logo (or first letter), status light, a spinning
/// ring while building and a waving ✋ while Claude asks something.
/// Build 344: ring colors (the faint key under the rings says which).
const ringBlue = Color(0xFF8EC5FF);
const ringRed = Color(0xFFFF7B7B);

/// The ring's color and how full it is; a null fraction spins (busy with
/// no bar yet), 0 = just the faint track (quiet).
(Color, double?) vibeRing(TaskStore store, int appId, VibeLook look) {
  final sync = VibeSync.of(store);
  final st = sync.stateOf(appId);
  switch (st?.kind) {
    case VibeKind.failed:
      return (ringRed, 1);
    case VibeKind.question || VibeKind.render:
      return (askColor, 1);
    case VibeKind.ready:
      return (look.ink, 1);
    case VibeKind.building || VibeKind.working:
      final snap = sync.snapshotOf(appId);
      if (snap != null) {
        final rows = buildRows(
          snap,
          current: math.max(sync.testedOf(appId), snap.release),
          now: store.now,
        );
        final live = rows.where((r) => r.live != null).lastOrNull;
        if (live != null) {
          return (ringBlue, live.live!.fraction.clamp(0.04, 1.0).toDouble());
        }
      }
      return (ringBlue, null);
    default:
      return (look.ink, 0);
  }
}

class VibeAppIcon extends StatelessWidget {
  const VibeAppIcon({
    super.key,
    required this.app,
    required this.selected,
    required this.onTap,
    this.tab = false,
    this.width = 70,
  });
  final TaskList app;
  final bool selected;
  final VoidCallback onTap;

  /// Build 344 (Today card): the picked icon becomes a tab joined to the
  /// pop-out panel under it.
  final bool tab;
  final double width;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final st = VibeSync.of(store).stateOf(app.id);
    final look = VibeLookScope.of(context);
    final ink = look.ink;
    final (ringColor, fraction) = vibeRing(store, app.id, look);
    const ring = 58.0;
    const size = 44.0;
    final face = ClipOval(
      child: ProjectLogo(
        path: logoPathOf(store, app.id),
        size: size,
        fallback: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          color: Color.lerp(Color(app.color), Colors.white, 0.75),
          child: Text(
            app.name.isEmpty ? '?' : app.name.characters.first.toUpperCase(),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 18,
              color: Color(app.color),
            ),
          ),
        ),
      ),
    );
    final picked = selected && tab;
    return Semantics(
      button: true,
      label: '${app.name}, ${vibeStatusText(st)}',
      child: GestureDetector(
        key: ValueKey('vibe-app-${app.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          width: width,
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
          decoration: BoxDecoration(
            color: picked ? look.pop : look.pop.withValues(alpha: 0),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: SizedBox(
                  key: ValueKey('vibe-ring-${app.id}'),
                  width: ring,
                  height: ring,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      // The ring and the icon share one center.
                      Positioned.fill(
                        child: fraction == null
                            ? const _SpinRing()
                            : CustomPaint(
                                painter: _IconRing(
                                  fraction,
                                  ringColor,
                                  look.sub,
                                  selected ? 0.35 : 0,
                                ),
                              ),
                      ),
                      Center(child: face),
                      Positioned(
                        right: 1,
                        top: 1,
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: fraction == 0
                                ? look.sub.withValues(alpha: 0.5)
                                : ringColor,
                            shape: BoxShape.circle,
                            border: Border.all(color: look.top, width: 2),
                          ),
                        ),
                      ),
                      if (st?.kind == VibeKind.question ||
                          st?.kind == VibeKind.render)
                        const Positioned(left: -6, top: -8, child: _Wave()),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                look.appName(app.name),
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: look.terminal ? VibeLook.mono : null,
                  fontSize: look.terminal ? 10 : 10.5,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  color: selected ? ink : look.text.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A thin progress ring (faint track + arc), centered on the icon.
class _IconRing extends CustomPainter {
  const _IconRing(this.v, this.c, this.track, this.glow);
  final double v;
  final Color c;
  final Color track;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(2);
    canvas.drawArc(
      r,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = track.withValues(alpha: 0.22),
    );
    if (v <= 0) return;
    if (glow > 0) {
      canvas.drawArc(
        r,
        -math.pi / 2,
        2 * math.pi * v,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = c.withValues(alpha: glow * 0.4)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawArc(
      r,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = c,
    );
  }

  @override
  bool shouldRepaint(_IconRing old) =>
      old.v != v || old.c != c || old.glow != glow || old.track != track;
}

/// Build 344: the faint key under the rings.
class VibeRingKey extends StatelessWidget {
  const VibeRingKey({super.key});

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    Widget dot(Color c, String t) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.7),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            t,
            style: TextStyle(
              fontFamily: look.statusFont,
              fontSize: 9.5,
              color: look.sub.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
    return Padding(
      key: const ValueKey('vibe-ring-key'),
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        children: [
          dot(ringBlue, 'building'),
          dot(look.ink, 'out'),
          dot(askColor, 'you'),
          dot(ringRed, 'failed'),
        ],
      ),
    );
  }
}

/// A looping animation that stops after [seconds] (battery) and stays
/// still with reduced motion.
mixin _Bounded<T extends StatefulWidget> on State<T>, TickerProvider {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: period,
  );
  Duration get period;
  int get seconds => 30;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
      Future.delayed(Duration(seconds: seconds), () {
        if (mounted) c.stop();
      });
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }
}

class _SpinRing extends StatefulWidget {
  const _SpinRing();
  @override
  State<_SpinRing> createState() => _SpinRingState();
}

class _SpinRingState extends State<_SpinRing>
    with SingleTickerProviderStateMixin, _Bounded {
  @override
  Duration get period => const Duration(milliseconds: 1400);
  @override
  int get seconds => 60;

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: c,
    child: const CustomPaint(painter: _ArcPainter()),
  );
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawArc(
      r.deflate(2),
      -math.pi / 2,
      math.pi * 0.9,
      false,
      Paint()
        ..color = ringBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => false;
}

class _Wave extends StatefulWidget {
  const _Wave();
  @override
  State<_Wave> createState() => _WaveState();
}

class _WaveState extends State<_Wave>
    with SingleTickerProviderStateMixin, _Bounded {
  @override
  Duration get period => const Duration(milliseconds: 1200);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, child) => Transform.rotate(
      angle: -0.32 * math.sin(c.value * math.pi * 2).abs(),
      alignment: const Alignment(0.4, 0.8),
      child: child,
    ),
    child: const Text('✋', style: TextStyle(fontSize: 17)),
  );
}

/// The row of app icons.
class VibeAppRow extends StatelessWidget {
  const VibeAppRow({
    super.key,
    required this.apps,
    required this.selected,
    required this.onTap,
    this.tab = false,
  });
  final List<TaskList> apps;
  final int? selected;
  final void Function(TaskList app) onTap;

  /// Build 344: the picked icon is a tab (Today card).
  final bool tab;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final fit = apps.isEmpty ? 70.0 : box.maxWidth / apps.length;
      final w = fit >= 60 ? math.min(fit, 76.0) : 66.0;
      final row = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final a in apps)
            VibeAppIcon(
              app: a,
              selected: a.id == selected,
              tab: tab,
              width: w,
              onTap: () => onTap(a),
            ),
        ],
      );
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: fit >= 60
            ? row
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: row,
              ),
      );
    },
  );
}

/// Dark glass bubble used on the card and the page.
class VibeBubble extends StatelessWidget {
  const VibeBubble({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.color,
  });
  final Widget child;
  final String? title;
  final String? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: color ?? look.panel,
        borderRadius: BorderRadius.circular(look.radius),
        border: Border.all(color: look.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: TextStyle(
                        fontFamily: look.headFont,
                        fontWeight: FontWeight.w800,
                        fontSize: look.terminal ? 14 : 15,
                        color: look.classic ? Colors.white : look.ink,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Text(
                      trailing!,
                      style: TextStyle(
                        fontFamily: look.statusFont,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: look.ink2,
                      ),
                    ),
                ],
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// One app line: logo, name, status; tap opens its page.
class VibeAppLine extends StatelessWidget {
  const VibeAppLine({
    super.key,
    required this.app,
    this.sub,
    this.action,
    this.progress,
    this.onTap,
  });
  final TaskList app;
  final String? sub;
  final String? action;
  final double? progress;

  /// Build 344: else opens the app's page.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final st = VibeSync.of(store).stateOf(app.id);
    final q = st?.kind == VibeKind.question;
    final look = VibeLookScope.of(context);
    final busy = st?.kind == VibeKind.building || st?.kind == VibeKind.working;
    return InkWell(
      key: ValueKey('vibe-line-${app.id}'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap ?? () => _openApp(context, app.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            ProjectLogo(
              path: logoPathOf(store, app.id),
              size: 36,
              fallback: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Color.lerp(Color(app.color), Colors.white, 0.75),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  app.name.isEmpty ? '?' : app.name.characters.first,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Color(app.color),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          look.appName(app.name),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: look.terminal ? VibeLook.mono : null,
                            fontWeight: FontWeight.w700,
                            fontSize: look.terminal ? 13 : 13.5,
                            color: look.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (look.classic)
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: vibeLight(st),
                            shape: BoxShape.circle,
                          ),
                        )
                      else
                        VibeStatusIcon(state: st, look: look, size: 17),
                    ],
                  ),
                  Text(
                    sub ?? look.status(st),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: sub == null ? look.statusFont : null,
                      fontSize: sub == null && !look.classic ? 11 : 11.5,
                      color: sub == null && !look.classic
                          ? look.statusColor(st)
                          : look.sub,
                    ),
                  ),
                  if (progress != null && busy && !look.classic)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: StripeBar(
                        value: progress!,
                        look: look,
                        color: look.statusColor(st),
                      ),
                    )
                  else if (progress != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          color: vibeLight(st),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: q ? askColor : null,
                borderRadius: BorderRadius.circular(99),
                border: q
                    ? null
                    : Border.all(color: look.ink.withValues(alpha: 0.5)),
              ),
              child: Text(
                action ?? (q ? 'Answer' : 'Open'),
                style: TextStyle(
                  fontFamily: look.terminal ? VibeLook.mono : null,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: q ? Colors.white : look.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dark colors for the stock vibe widgets placed on the dark card.
Widget _onDark(BuildContext context, Widget child) {
  final t = pageThemeById('code');
  if (t == null) return child;
  final scheme = ThemedPage.schemeFor(t);
  final base = Theme.of(context);
  return Theme(
    data: base.copyWith(
      colorScheme: scheme,
      textTheme: base.textTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
      iconTheme: base.iconTheme.copyWith(color: scheme.onSurface),
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: scheme.onSurface),
      child: child,
    ),
  );
}

/// Today's Vibe Coding card.
class VibeTodayCard extends StatefulWidget {
  const VibeTodayCard({super.key, required this.area});
  final TaskList area;

  @override
  State<VibeTodayCard> createState() => _VibeTodayCardState();
}

class _VibeTodayCardState extends State<VibeTodayCard> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final look = vibeLookOf(store, widget.area.id);
    final theme =
        pageThemeOf(store, widget.area.id) ??
        pageThemeById(vibeThemeId(look.style))!;
    final apps = vibeSorted(store, vibeApps(store, widget.area.id));
    // An app that needs you opens by itself, until you pick or close.
    final auto = apps
        .where((a) => sync.stateOf(a.id)?.needsYou ?? false)
        .firstOrNull;
    // Build 344: one app is always picked, so the panel and key keep
    // their spot.
    final sel = apps.any((a) => a.id == _picked)
        ? _picked
        : (auto ?? apps.firstOrNull)?.id;
    final selApp = apps.where((a) => a.id == sel).firstOrNull;
    final toTest = [for (final a in apps) runFor(store, a.id).toTest.length]
        .fold(0, (x, y) => x + y);
    final ink = look.ink;
    final sub = look.sub;
    final nBuilding = apps
        .where(
          (a) =>
              sync.stateOf(a.id)?.kind == VibeKind.building ||
              sync.stateOf(a.id)?.kind == VibeKind.working,
        )
        .length;
    final nNeeds = apps
        .where((a) => sync.stateOf(a.id)?.kind == VibeKind.question)
        .length;

    final body = Material(
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [look.top, look.bottom],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(child: VibeMotion(look: look, loop: true)),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: look.text,
                  fontFamily: look.terminal ? VibeLook.mono : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GestureDetector(
                      key: ValueKey('vibe-card-${widget.area.id}'),
                      onTap: () => _openApp(context, widget.area.id),
                      child: ThemedHeader(
                        theme: theme,
                        onPage: true,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 90),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (!look.classic) ...[
                                    GlowIcon(
                                      look.terminal
                                          ? GlowGlyph.terminal
                                          : GlowGlyph.code,
                                      size: 20,
                                      color: look.terminal ? ink : look.ink2,
                                      accent: ink,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      look.title(widget.area.name),
                                      key: const ValueKey('vibe-card-title'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: look.headFont,
                                        fontWeight: FontWeight.w800,
                                        fontSize: look.terminal ? 16 : 17,
                                        color: ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      look.summary(
                                        apps: apps.length,
                                        building: nBuilding,
                                        testing: toTest,
                                        needs: nNeeds,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: look.statusFont,
                                        fontSize: look.classic ? 12.5 : 11.5,
                                        color: sub,
                                      ),
                                    ),
                                  ),
                                  if (look.terminal)
                                    BlinkCursor(
                                      color: ink,
                                      height: 13,
                                      live: nBuilding > 0,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    VibeAppRow(
                      apps: apps,
                      selected: sel,
                      tab: true,
                      onTap: (a) {
                        if (a.id == sel) {
                          // Second tap: the app's own page.
                          _openApp(context, a.id);
                        } else {
                          setState(() => _picked = a.id);
                        }
                      },
                    ),
                    if (selApp != null)
                      VibeAppPop(
                        key: ValueKey('vibe-details-${selApp.id}'),
                        app: selApp,
                      ),
                    const VibeRingKey(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return VibeLookScope(
      look: look,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(padding: const EdgeInsets.only(top: 22), child: body),
          Positioned(
            left: 14,
            top: 0,
            child: Container(
              width: 54,
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: look.classic ? const Color(0xFF2E3A55) : look.top,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                look.terminal ? '>_' : '</>',
                style: TextStyle(
                  fontFamily: VibeLook.mono,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  color: ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A build tile in the pop-out: done, moving, failed or planned.
class _PopBuild {
  const _PopBuild(this.build, this.kind, {this.fraction = 1, this.label = ''});
  final int build;

  /// 'out', 'live', 'failed', 'you', 'planned'.
  final String kind;
  final double fraction;
  final String label;
}

List<_PopBuild> _popBuilds(TaskStore store, int id) {
  final sync = VibeSync.of(store);
  final snap = sync.snapshotOf(id);
  if (snap == null) return const [];
  final rows = buildRows(
    withPlan(snap, planOverride(store, id)),
    current: math.max(sync.testedOf(id), snap.release),
    now: store.now,
  );
  final rings = ringBuilds(snap, rows, sync.historyOf(id));
  final out = <_PopBuild>[
    for (final r in rings)
      if (r.done) _PopBuild(r.build, 'out', label: 'out'),
  ];
  final asks = sync.stateOf(id)?.kind == VibeKind.question;
  for (final r in rows) {
    if (out.any((o) => o.build == r.build)) continue;
    if (r.stage == 'failed') {
      out.add(_PopBuild(r.build, 'failed', label: 'failed'));
    } else if (r.live != null) {
      final left = r.live!.left;
      out.add(
        _PopBuild(
          r.build,
          'live',
          fraction: r.live!.fraction.clamp(0.04, 1.0).toDouble(),
          label:
              '${(r.live!.fraction * 100).round()}%'
              '${left == Duration.zero ? '' : ' · ~${math.max(1, left.inMinutes)}m'}',
        ),
      );
    } else if (asks && out.every((o) => o.kind != 'you')) {
      out.add(_PopBuild(r.build, 'you', label: 'question'));
    } else {
      out.add(_PopBuild(r.build, 'planned', label: 'planned'));
    }
  }
  out.sort((a, b) => a.build.compareTo(b.build));
  return out.length <= 3 ? out : out.sublist(out.length - 3);
}

/// Build 344: the picked app's pop-out on the Today card. Its builds
/// from Current (small rings), what's in the moving one, its shortcuts
/// and "Open (app) ›". Same size and spot for every app.
class VibeAppPop extends StatelessWidget {
  const VibeAppPop({super.key, required this.app});
  final TaskList app;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final look = VibeLookScope.of(context);
    final st = sync.stateOf(app.id);
    final q = st?.kind == VibeKind.question;
    final builds = _popBuilds(store, app.id);
    final moving =
        builds.where((b) => b.kind == 'live' || b.kind == 'you').firstOrNull ??
        builds.where((b) => b.kind == 'planned').firstOrNull;
    final rows = sync.snapshotOf(app.id) == null
        ? const <BuildRow>[]
        : buildRows(
            withPlan(sync.snapshotOf(app.id)!, planOverride(store, app.id)),
            current: sync.testedOf(app.id),
            now: store.now,
          );
    final what = moving == null
        ? ''
        : rows
                  .where((r) => r.build == moving.build)
                  .firstOrNull
                  ?.items
                  .firstOrNull ??
              '';
    TextStyle mono(double size, Color c, {FontWeight w = FontWeight.w700}) =>
        TextStyle(
          fontFamily: look.statusFont,
          fontSize: size,
          fontWeight: w,
          color: c,
        );
    Color colorOf(_PopBuild b) => switch (b.kind) {
      'out' => look.ink,
      'live' => ringBlue,
      'failed' => ringRed,
      'you' => askColor,
      _ => look.sub,
    };
    Widget tile(_PopBuild b) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('vibe-pop-build-${app.id}-${b.build}'),
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              store.setQuietPref(pickRingKey(app.id), '${b.build}');
              setVibeTab(store, app.id, 0);
              _openApp(context, app.id);
            },
            child: Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.black.withValues(alpha: 0.14),
                border: Border.all(
                  color: b == moving
                      ? ringBlue.withValues(alpha: 0.45)
                      : look.border.withValues(alpha: 0.18),
                ),
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: CustomPaint(
                      painter: _IconRing(
                        b.kind == 'planned' ? 0 : b.fraction,
                        colorOf(b),
                        look.sub,
                        0,
                      ),
                      child: Center(
                        child: Text(switch (b.kind) {
                          'out' => '✓',
                          'failed' => '×',
                          'you' => '?',
                          _ => '',
                        }, style: mono(12, colorOf(b), w: FontWeight.w900)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${b.build}', style: mono(11.5, look.text)),
                  Text(
                    b.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(9, look.sub, w: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final panel = Container(
      constraints: const BoxConstraints(minHeight: 200),
      decoration: BoxDecoration(
        color: look.pop,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
          BoxShadow(color: look.ink.withValues(alpha: 0.08), blurRadius: 12),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(opacity: 0.55, child: CodeBackdrop(ink: look.ink)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        app.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: look.headFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: look.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '· ${q
                            ? 'asks you'
                            : builds.isEmpty
                            ? look.status(st)
                            : '${builds.length} build${builds.length == 1 ? '' : 's'} in Current'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono(10.5, look.sub, w: FontWeight.w500),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('vibe-notify-${app.id}'),
                      tooltip: 'Notifications for ${app.name}',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => showAppNotify(context, app.id),
                      icon: Icon(
                        Icons.notifications_outlined,
                        size: 18,
                        color: look.ink.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
                if (q)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: askColor.withValues(alpha: 0.12),
                      border: Border.all(
                        color: askColor.withValues(alpha: 0.35),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '✋ Claude asks\n“${st!.text}”',
                      style: TextStyle(
                        fontFamily: look.readFont,
                        fontSize: 13,
                        color: look.text,
                      ),
                    ),
                  ),
                if (builds.isNotEmpty)
                  Row(
                    key: ValueKey('vibe-pop-builds-${app.id}'),
                    children: [for (final b in builds) tile(b)],
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      look.status(st),
                      style: mono(11.5, look.sub, w: FontWeight.w500),
                    ),
                  ),
                if (moving != null && what.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${moving.build} ',
                            style: mono(11.5, ringBlue),
                          ),
                          TextSpan(
                            text: what,
                            style: TextStyle(
                              fontFamily: look.readFont,
                              fontSize: 12.5,
                              color: look.text,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(height: 8),
                ShortcutDock(store: store, listId: app.id, onCard: true),
                const SizedBox(height: 8),
                FilledButton(
                  key: ValueKey('vibe-open-${app.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: look.ink,
                    foregroundColor: look.top,
                    minimumSize: const Size.fromHeight(40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _openApp(context, app.id),
                  child: Text(
                    'Open ${app.name} ›',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(13, look.top, w: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    // Pops in with a little bounce each time another app is picked.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Transform.scale(
        scale: 0.94 + 0.06 * t,
        alignment: Alignment.topCenter,
        child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
      ),
      child: panel,
    );
  }
}

/// Build 344: the newest good builds across apps, newest first.
List<(TaskList, BuildRecord)> justShipped(
  TaskStore store,
  List<TaskList> apps, {
  int take = 5,
}) {
  final sync = VibeSync.of(store);
  final all = <(TaskList, BuildRecord)>[
    for (final a in apps)
      for (final r in sync.historyOf(a.id).where((r) => r.ok).take(take))
        (a, r),
  ];
  all.sort(
    (x, y) => (y.$2.at ?? DateTime(2000)).compareTo(x.$2.at ?? DateTime(2000)),
  );
  return all.take(take).toList();
}

/// The Vibe Coding page (build 344): the overview of every app. Rings,
/// the faint key, then Needs you, Building now, Ready to test, Coming up
/// and Just shipped. 🎨 Themes repaints every coding page.
class VibeHobbyPanel extends StatelessWidget {
  const VibeHobbyPanel({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final apps = vibeSorted(store, vibeApps(store, listId));
    final states = {for (final a in apps) a.id: sync.stateOf(a.id)};
    final needs = [
      for (final a in apps)
        if (states[a.id]?.needsYou ?? false) a,
    ];
    final building = [
      for (final a in apps)
        if (states[a.id]?.kind case VibeKind.building || VibeKind.working) a,
    ];
    final failed = [
      for (final a in apps)
        if (states[a.id]?.kind == VibeKind.failed) a,
    ];
    final coming = <(TaskList, ComingBuild)>[
      for (final a in apps)
        for (final c
            in sync.snapshotOf(a.id)?.note?.coming ?? const <ComingBuild>[])
          (a, c),
    ];
    final shipped = justShipped(store, apps);
    final toTest = [for (final a in apps) runFor(store, a.id).toTest.length]
        .fold(0, (x, y) => x + y);

    final look = vibeLookOf(store, listId);
    return VibeLookScope(
      look: look,
      child: Padding(
        key: ValueKey('vibe-hobby-$listId'),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          look.summary(
                            apps: apps.length,
                            building: building.length,
                            testing: toTest,
                            needs: needs.length,
                          ),
                          key: const ValueKey('vibe-page-status'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: look.statusFont,
                            fontSize: 11.5,
                            color: look.sub,
                          ),
                        ),
                      ),
                      if (look.terminal)
                        BlinkCursor(
                          color: look.ink,
                          height: 13,
                          live: building.isNotEmpty,
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('vibe-themes'),
                  onPressed: () => showVibeThemes(context, listId),
                  style: TextButton.styleFrom(
                    foregroundColor: look.ink,
                    shape: const StadiumBorder(),
                    side: BorderSide(color: look.border),
                  ),
                  icon: const Text('🎨'),
                  label: Text(
                    'Themes',
                    style: TextStyle(
                      fontFamily: look.statusFont,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [look.top, look.bottom],
                ),
                borderRadius: BorderRadius.circular(look.radius + 2),
                border: Border.all(color: look.border.withValues(alpha: 0.5)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.5,
                      child: CodeBackdrop(ink: look.ink),
                    ),
                  ),
                  Column(
                    children: [
                      VibeAppRow(
                        apps: apps,
                        selected: null,
                        onTap: (a) => _openApp(context, a.id),
                      ),
                      const VibeRingKey(),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (needs.isNotEmpty)
              VibeBubble(
                title: 'Needs you',
                trailing: '${needs.length}',
                child: Column(
                  children: [
                    for (final a in needs)
                      VibeAppLine(
                        app: a,
                        sub: states[a.id]?.kind == VibeKind.question
                            ? '“${states[a.id]!.text}”'
                            : vibeStatusText(states[a.id]),
                        action: switch (states[a.id]?.kind) {
                          VibeKind.question => 'Answer',
                          VibeKind.render => 'Review',
                          VibeKind.ready => 'Test',
                          _ => 'Open',
                        },
                      ),
                  ],
                ),
              ),
            if (building.isNotEmpty)
              VibeBubble(
                title: 'Building now',
                trailing: 'live',
                child: _onDark(
                  context,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final a in building) ...[
                        VibeAppLine(app: a, sub: states[a.id]?.text),
                        BuildsBox(listId: a.id),
                      ],
                    ],
                  ),
                ),
              ),
            _ReadyToTest(apps: apps),
            if (coming.isNotEmpty)
              VibeBubble(
                title: 'Coming up',
                trailing: 'all apps',
                child: Column(
                  children: [
                    for (final (a, c) in coming.take(6))
                      VibeAppLine(
                        app: a,
                        sub:
                            'Build ${c.build}${c.eta.isEmpty ? '' : ' · ${c.eta}'}'
                            '${c.items.isEmpty ? '' : ' · ${c.items.join(', ')}'}',
                        action: c.stage.isEmpty ? 'planned' : c.stage,
                      ),
                  ],
                ),
              ),
            if (shipped.isNotEmpty)
              VibeBubble(
                key: const ValueKey('vibe-just-shipped'),
                title: 'Just shipped',
                trailing: 'all apps',
                child: Column(
                  children: [
                    for (final (a, r) in shipped)
                      VibeAppLine(
                        key: ValueKey('vibe-shipped-${a.id}-${r.build}'),
                        app: a,
                        sub:
                            'Build ${r.build}'
                            '${r.title.isEmpty ? '' : ' · ${r.title}'}',
                        action: 'History ›',
                        onTap: () {
                          setVibeTab(store, a.id, 4);
                          _openApp(context, a.id);
                        },
                      ),
                  ],
                ),
              ),
            if (failed.isNotEmpty)
              VibeBubble(
                title: 'Failed builds',
                child: Column(
                  children: [
                    for (final a in failed)
                      VibeAppLine(app: a, action: 'Tell Claude'),
                  ],
                ),
              ),
            _IdeasInbox(apps: apps),
            _RendersAndDecisions(apps: apps),
          ],
        ),
      ),
    );
  }
}

/// Build 310: Terminal / Neon IDE / Classic, as three little previews.
class VibeStylePicker extends StatelessWidget {
  const VibeStylePicker({super.key, required this.listId, required this.look});
  final int listId;
  final VibeLook look;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Row(
      children: [
        for (final st in VibeStyle.values) ...[
          if (st != VibeStyle.terminal) const SizedBox(width: 8),
          Expanded(
            child: Builder(
              builder: (context) {
                final l = VibeLook(st);
                final on = st == look.style;
                return AnimatedScale(
                  scale: on ? 1 : 0.96,
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeOutBack,
                  child: InkWell(
                    key: ValueKey('vibe-style-${st.name}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => store.setPref(
                      'vibe.style.$listId',
                      st == VibeStyle.terminal ? '' : st.name,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(colors: [l.top, l.bottom]),
                        border: Border.all(
                          color: on
                              ? l.ink
                              : Colors.white.withValues(alpha: 0.1),
                          width: on ? 2 : 1,
                        ),
                        boxShadow: [
                          if (on)
                            BoxShadow(
                              color: l.ink.withValues(alpha: 0.3),
                              blurRadius: 12,
                            ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        vibeStyleLabel(st),
                        style: TextStyle(
                          fontFamily: st == VibeStyle.classic
                              ? 'Manrope'
                              : VibeLook.mono,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: l.ink,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _ReadyToTest extends StatelessWidget {
  const _ReadyToTest({required this.apps});
  final List<TaskList> apps;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final rows = <Widget>[];
    for (final a in apps) {
      final run = runFor(store, a.id);
      final left = run.toTest.length;
      final all = run.cases.where((c) => c.build > 0).length;
      if (left == 0) continue;
      rows.add(
        VibeAppLine(
          app: a,
          sub: '$left to test',
          action: 'Test ›',
          progress: all == 0 ? 0 : 1 - left / all,
        ),
      );
    }
    return VibeBubble(
      title: 'Ready to test',
      trailing: 'newest first',
      child: rows.isEmpty
          ? const Text(
              'Nothing to test right now ✓',
              style: TextStyle(color: Color(0xFFAAB3C5)),
            )
          : Column(children: rows),
    );
  }
}

/// Build 349: every app's renders and decisions in one place (each
/// app page keeps its own).
class _RendersAndDecisions extends StatelessWidget {
  const _RendersAndDecisions({required this.apps});
  final List<TaskList> apps;

  @override
  Widget build(BuildContext context) {
    final sync = VibeSync.of(StoreScope.of(context));
    final all = [for (final a in apps) ...sync.rendersOf(a.id)];
    final waiting = all.where((r) => r.waiting).length;
    final ids = {for (final a in apps) a.id};
    final decided =
        all.where((r) => r.answered != null).length +
        sync.questionDecisions.where((d) => ids.contains(d.listId)).length;
    Widget line(String icon, String title, String sub, bool decisions) =>
        InkWell(
          key: ValueKey('vibe-all-${decisions ? 'decisions' : 'renders'}'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => openRenders(context, decisions: decisions),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFAAB3C5),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text('›', style: TextStyle(color: Color(0xFFAAB3C5))),
              ],
            ),
          ),
        );
    return VibeBubble(
      title: 'Renders & decisions',
      trailing: 'all apps',
      child: Column(
        children: [
          line(
            '🖼',
            'Renders',
            waiting == 0
                ? '${all.length} in all · nothing waiting'
                : '$waiting waiting for you · ${all.length} in all',
            false,
          ),
          line(
            '✅',
            'Decisions',
            decided == 0
                ? 'Your picks and answers collect here'
                : '$decided made · picks, notes and answers',
            true,
          ),
        ],
      ),
    );
  }
}

class _IdeasInbox extends StatelessWidget {
  const _IdeasInbox({required this.apps});
  final List<TaskList> apps;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final rows = [
      for (final a in apps)
        if (sync.unsentIdeas(a.id) case final ideas when ideas.isNotEmpty)
          VibeAppLine(
            app: a,
            sub: '${ideas.length} not sent yet · “${ideas.first.text}”',
            action: 'Send',
          ),
    ];
    return VibeBubble(
      title: 'Ideas inbox',
      child: rows.isEmpty
          ? const Text(
              'Every idea is sent ✓',
              style: TextStyle(color: Color(0xFFAAB3C5)),
            )
          : Column(children: rows),
    );
  }
}

/// The code page's background (build 263): code typing in, drifting
/// glyphs and twinkling pixels behind the whole page. Plays 30 s, then
/// rests; still with reduced motion.
class CodeBackdrop extends StatefulWidget {
  const CodeBackdrop({super.key, required this.ink, this.glyphs});
  final Color ink;

  /// Other hobbies (build 263): their own things drift and twinkle instead
  /// of code (🎮 for gaming, 🏺 for clay, ...). Null = code.
  final List<String>? glyphs;

  @override
  State<CodeBackdrop> createState() => _CodeBackdropState();
}

class _CodeBackdropState extends State<CodeBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _BackdropPainter(_c, widget.ink, widget.glyphs),
      ),
    ),
  );
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.a, this.ink, this.own) : super(repaint: a);
  final Animation<double> a;
  final Color ink;
  final List<String>? own;

  static const _code = [
    'git push origin main',
    'flutter test  ✓',
    'build(context) =>',
    'await store.save();',
    'gh run watch',
    'dart format lib',
    'if (ready) ship();',
    'flutter analyze ✓',
  ];
  static const _glyphs = ['</>', '{ }', '=>', '( )', '#', '✓'];
  final _tp = <String, TextPainter>{};

  TextPainter _text(String s, double size, double alpha) =>
      _tp.putIfAbsent('$s|$size|$alpha', () {
        return TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: size,
              fontWeight: size > 14 ? FontWeight.w700 : FontWeight.w400,
              color: ink.withValues(alpha: alpha),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
      });

  @override
  void paint(Canvas canvas, Size z) {
    final s = a.value * 30;
    final rest = a.value >= 1;
    final r = math.Random(7);
    // Code lines typing in, each on its own beat.
    for (var i = 0; own == null && i * 76.0 < z.height; i++) {
      final line = _code[i % _code.length];
      final x = 10 + r.nextDouble() * (z.width * 0.5);
      final y = 30 + i * 76.0;
      final beat = (s / 6 + r.nextDouble()) % 1;
      final shown = rest ? 1.0 : (beat / 0.55).clamp(0.0, 1.0);
      final tp = _text(line, 11.5, 0.13);
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(x, y, tp.width * shown, tp.height));
      tp.paint(canvas, Offset(x, y));
      canvas.restore();
    }
    // Glyphs drift up and down.
    final gs = own ?? _glyphs;
    final n = own == null ? 8 : 14;
    for (var i = 0; i < n; i++) {
      final g = gs[i % gs.length];
      final x = 20 + r.nextDouble() * (z.width - 60);
      final y = 80 + r.nextDouble() * (z.height - 120);
      final dy = rest ? 0.0 : math.sin(s * 0.9 + i) * 12;
      final dx = rest || own == null ? 0.0 : math.cos(s * 0.6 + i) * 6;
      _text(
        g,
        own == null ? 18 : 20,
        own == null ? 0.1 : 0.16,
      ).paint(canvas, Offset(x + dx, y + dy));
    }
    // Pixels twinkle.
    for (var i = 0; i < 24; i++) {
      final o = Offset(r.nextDouble() * z.width, r.nextDouble() * z.height);
      final on = rest
          ? 0.2
          : 0.05 + 0.5 * (0.5 + 0.5 * math.sin(s * 2.6 + i * 1.3));
      canvas.drawRect(
        Rect.fromCenter(center: o, width: 4, height: 4),
        Paint()..color = ink.withValues(alpha: on),
      );
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.ink != ink;
}
