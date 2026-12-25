import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/page_theme.dart';
import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';
import 'coming_up.dart';
import 'page_theme_ui.dart';
import 'project_card_test_run.dart';
import 'project_logo.dart';
import 'project_screen.dart';
import 'question_box.dart';
import 'vibe_panel.dart';
import 'glow_icons.dart';
import 'vibe_look.dart';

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
class VibeAppIcon extends StatelessWidget {
  const VibeAppIcon({
    super.key,
    required this.app,
    required this.selected,
    required this.onTap,
  });
  final TaskList app;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final st = VibeSync.of(store).stateOf(app.id);
    final busy = st?.kind == VibeKind.building || st?.kind == VibeKind.working;
    final look = VibeLookScope.of(context);
    final ink = look.ink;
    const size = 50.0;
    final face = ProjectLogo(
      path: logoPathOf(store, app.id),
      size: size,
      fallback: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.lerp(Color(app.color), Colors.white, 0.75),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          app.name.isEmpty ? '?' : app.name.characters.first.toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 20,
            color: Color(app.color),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: '${app.name}, ${vibeStatusText(st)}',
      child: GestureDetector(
        key: ValueKey('vibe-app-${app.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 70,
          child: Column(
            children: [
              AnimatedSlide(
                offset: Offset(0, selected ? -0.08 : 0),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: SizedBox(
                  width: size + 12,
                  height: size + 12,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(
                            color: selected ? ink : Colors.transparent,
                            width: 2.5,
                          ),
                          boxShadow: [
                            if (selected)
                              BoxShadow(
                                color: ink.withValues(alpha: 0.25),
                                blurRadius: 14,
                              ),
                          ],
                        ),
                        padding: const EdgeInsets.all(3),
                        child: face,
                      ),
                      if (busy) const Positioned.fill(child: _SpinRing()),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          width: 15,
                          height: 15,
                          decoration: BoxDecoration(
                            color: vibeLight(st),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF26304A),
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                      if (st?.kind == VibeKind.question ||
                          st?.kind == VibeKind.render)
                        const Positioned(left: -4, top: -8, child: _Wave()),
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
                  fontSize: look.terminal ? 10.5 : 11,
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
      r.deflate(1.5),
      -math.pi / 2,
      math.pi * 0.9,
      false,
      Paint()
        ..color = const Color(0xFFF0A04B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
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
  });
  final List<TaskList> apps;
  final int? selected;
  final void Function(TaskList app) onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final a in apps)
          VibeAppIcon(
            app: a,
            selected: a.id == selected,
            onTap: () => onTap(a),
          ),
      ],
    ),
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
  });
  final TaskList app;
  final String? sub;
  final String? action;
  final double? progress;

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
      onTap: () => _openApp(context, app.id),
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
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final look = VibeLook(vibeStyleOf(store, widget.area.id));
    final theme = pageThemeById(vibeThemeId(look.style))!;
    final apps = vibeSorted(store, vibeApps(store, widget.area.id));
    // An app that needs you opens by itself, until you pick or close.
    final auto = apps
        .where((a) => sync.stateOf(a.id)?.needsYou ?? false)
        .firstOrNull;
    final sel = _closed
        ? null
        : apps.any((a) => a.id == _picked)
        ? _picked
        : auto?.id;
    final selApp = apps.where((a) => a.id == sel).firstOrNull;
    final toTest = [for (final a in apps) runFor(store, a.id).toTest.length]
        .fold(0, (x, y) => x + y);
    final failed = apps
        .where((a) => sync.stateOf(a.id)?.kind == VibeKind.failed)
        .length;
    final others = [
      for (final a in apps)
        if (a.id != sel && (sync.stateOf(a.id)?.needsYou ?? false)) a,
    ];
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

    Widget stat(String big, String small, {bool warn = false}) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
        decoration: BoxDecoration(
          color: look.panel,
          borderRadius: BorderRadius.circular(look.terminal ? 10 : 14),
          border: look.classic ? null : Border.all(color: look.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              big,
              style: TextStyle(
                fontFamily: look.headFont,
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: warn ? const Color(0xFFFF8A80) : look.text,
              ),
            ),
            Text(
              small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: look.statusFont,
                fontSize: 11,
                color: sub,
              ),
            ),
          ],
        ),
      ),
    );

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
                      onTap: (a) {
                        if (a.id == sel) {
                          // Second tap: the app's own page.
                          _openApp(context, a.id);
                        } else {
                          setState(() {
                            _picked = a.id;
                            _closed = false;
                          });
                        }
                      },
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: selApp == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _AppDetails(
                                key: ValueKey('vibe-details-${selApp.id}'),
                                app: selApp,
                                onClose: () => setState(() => _closed = true),
                              ),
                            ),
                    ),
                    if (others.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.fromLTRB(2, 10, 0, 4),
                        child: Text(
                          'NEEDS YOU',
                          key: ValueKey('vibe-needs-you'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: Color(0xFF8F9BB3),
                          ),
                        ),
                      ),
                      for (final a in others.take(3))
                        VibeAppLine(
                          app: a,
                          sub: switch (sync.stateOf(a.id)) {
                            final s? when s.kind == VibeKind.question =>
                              '“${s.text}”',
                            final s => look.status(s),
                          },
                        ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        stat(
                          '${shippedThisWeek(store, apps.map((a) => a.id))}',
                          'builds this week',
                        ),
                        const SizedBox(width: 8),
                        stat('$toTest', 'cases to test'),
                        const SizedBox(width: 8),
                        stat('$failed', 'failed', warn: failed > 0),
                      ],
                    ),
                    // Build 290: the apps row, like every hobby card.
                    const SizedBox(height: 12),
                    ShortcutDock(
                      store: store,
                      listId: widget.area.id,
                      onCard: true,
                    ),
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

/// The selected app's Today info inside the card.
class _AppDetails extends StatelessWidget {
  const _AppDetails({super.key, required this.app, required this.onClose});
  final TaskList app;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final st = VibeSync.of(store).stateOf(app.id);
    final q = st?.kind == VibeKind.question;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(18),
      ),
      child: _onDark(
        context,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Build 277: the whole header opens the app's page (no Open
            // button); the bell is a pill at the far right.
            InkWell(
              key: ValueKey('vibe-open-${app.id}'),
              onTap: () => _openApp(context, app.id),
              borderRadius: BorderRadius.circular(10),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: vibeLight(st),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      app.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Manrope',
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '· ${VibeLookScope.of(context).status(st)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFAAB3C5),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: 'Notifications for ${app.name}',
                    child: Material(
                      color: const Color(0xFFB9F6CA).withValues(alpha: 0.14),
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: const Color(0xFFB9F6CA)
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: InkWell(
                        key: ValueKey('vibe-notify-${app.id}'),
                        customBorder: const StadiumBorder(),
                        onTap: () => showAppNotify(context, app.id),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Icon(
                            Icons.notifications_outlined,
                            size: 18,
                            color: Color(0xFFB9F6CA),
                            semanticLabel: 'Notifications',
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (q)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: askColor.withValues(alpha: 0.16),
                  border: Border.all(color: askColor.withValues(alpha: 0.5)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '✋ Claude asks\n“${st!.text}”',
                  style: const TextStyle(fontSize: 13, color: Colors.white),
                ),
              ),
            CardNextBuildBox(
              listId: app.id,
              color: Color(app.color),
              look: VibeLookScope.of(context),
            ),
            VibePanel(listId: app.id, dense: true),
          ],
        ),
      ),
    );
  }
}

/// The Vibe Coding page's panel: Building / Testing.
class VibeHobbyPanel extends StatelessWidget {
  const VibeHobbyPanel({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final apps = vibeSorted(store, vibeApps(store, listId));
    final testing = store.pref('vibe.mode.$listId') == 'testing';
    final states = {for (final a in apps) a.id: sync.stateOf(a.id)};
    final needs = [
      for (final a in apps)
        if (states[a.id]?.needsYou ?? false) a,
    ];
    final building = [
      for (final a in apps)
        if (states[a.id]?.kind case VibeKind.building || VibeKind.working) a,
    ];
    final coming = <(TaskList, ComingBuild)>[
      for (final a in apps)
        for (final c
            in sync.snapshotOf(a.id)?.note?.coming ?? const <ComingBuild>[])
          (a, c),
    ];
    final days = <String>{
      for (final a in apps) ...?sync.snapshotOf(a.id)?.commitDays,
    };
    final dayCount = <String, int>{};
    for (final a in apps) {
      for (final d in sync.snapshotOf(a.id)?.commitDays ?? const <String>[]) {
        dayCount[d] = (dayCount[d] ?? 0) + 1;
      }
    }

    final look = VibeLook(vibeStyleOf(store, listId));
    return VibeLookScope(
      look: look,
      child: Padding(
        key: ValueKey('vibe-hobby-$listId'),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Build 310: the page's look (Terminal, Neon IDE or Classic).
            VibeStylePicker(listId: listId, look: look),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              key: const ValueKey('vibe-mode'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('🛠️ Building')),
                ButtonSegment(value: true, label: Text('🧪 Testing')),
              ],
              selected: {testing},
              onSelectionChanged: (s) =>
                  store.setPref('vibe.mode.$listId', s.first ? 'testing' : ''),
            ),
            VibeAppRow(
              apps: apps,
              selected: null,
              onTap: (a) => _openApp(context, a.id),
            ),
            const SizedBox(height: 8),
            if (!testing) ...[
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
              VibeBubble(
                title: 'My apps',
                trailing: '${apps.length}',
                child: Column(
                  children: [for (final a in apps) VibeAppLine(app: a)],
                ),
              ),
              if (days.isNotEmpty)
                VibeBubble(
                  title: 'Momentum',
                  trailing:
                      '${shippedThisWeek(store, apps.map((a) => a.id))} builds this week',
                  child: _Heat(now: store.now, counts: dayCount),
                ),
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
            ] else ...[
              _ReadyToTest(apps: apps),
              _IdeasInbox(apps: apps),
              VibeBubble(
                title: 'Failed builds',
                child: () {
                  final bad = [
                    for (final a in apps)
                      if (states[a.id]?.kind == VibeKind.failed) a,
                  ];
                  if (bad.isEmpty) {
                    return const Text(
                      'None right now 🎉',
                      style: TextStyle(color: Color(0xFFAAB3C5)),
                    );
                  }
                  return Column(
                    children: [
                      for (final a in bad)
                        VibeAppLine(app: a, action: 'Tell Claude'),
                    ],
                  );
                }(),
              ),
            ],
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

/// Three weeks of commits across every app.
class _Heat extends StatelessWidget {
  const _Heat({required this.now, required this.counts});
  final DateTime now;
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    String key(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    const shades = [
      Color(0x18FFFFFF),
      Color(0x55B9F6CA),
      Color(0x99B9F6CA),
      Color(0xCC5FD38C),
      Color(0xFF2FAE64),
    ];
    return Wrap(
      spacing: 3,
      runSpacing: 3,
      children: [
        for (var i = 20; i >= 0; i--)
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color:
                  shades[math.min(
                    counts[key(now.subtract(Duration(days: i)))] ?? 0,
                    4,
                  )],
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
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
