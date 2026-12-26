import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../projects/project_screen.dart';

/// Build 381 (render r-cards-vibe-layout, approved): every hobby card on
/// Today uses the vibe-code card's layout. The icon pops out of the top
/// edge, then the title in the project's own font, a "//" summary, a row
/// of rings (one per thing it tracks) and, under the picked ring, its
/// panel. Each project keeps its own look ([RingCardLook]).
class RingItem {
  const RingItem({
    required this.id,
    required this.label,
    required this.picture,
    this.sub = '',
    this.fraction = 0,
    this.color = const Color(0xFF8CFF5A),
    this.dashed = false,
    this.badge,
    this.onOpen,
  });

  /// Stable within the card; ring keys are `PREFIX-ID`.
  final String id;
  final String label;
  final String sub;

  /// How full the ring is, 0…1.
  final double fraction;
  final Color color;

  /// Nothing to show yet (no battery reading, a print not started).
  final bool dashed;
  final Widget picture;

  /// A dot on the ring: it needs you (low battery, next step…).
  final Color? badge;

  /// A second tap on the picked ring.
  final VoidCallback? onOpen;
}

class RingCardLook {
  const RingCardLook({
    required this.ink,
    required this.sub,
    required this.label,
    required this.track,
    required this.iconFill,
    required this.pickFill,
    required this.titleStyle,
    required this.summaryStyle,
    required this.ringLabelStyle,
    required this.ringSubStyle,
  });

  /// Title, picked ring outline.
  final Color ink;
  final Color sub;

  /// Ring names that aren't picked.
  final Color label;

  /// The empty part of a ring.
  final Color track;
  final Color iconFill;

  /// Behind the picked ring.
  final Color pickFill;
  final TextStyle titleStyle;
  final TextStyle summaryStyle;
  final TextStyle ringLabelStyle;
  final TextStyle ringSubStyle;
}

class ProjectRingCard extends StatefulWidget {
  const ProjectRingCard({
    super.key,
    required this.areaId,
    required this.prefix,
    required this.look,
    required this.background,
    required this.title,
    required this.summary,
    required this.icon,
    required this.items,
    required this.panel,
    this.live = false,
    this.initial,
    this.trailing,
    this.under,
    this.footer = const [],
    this.titleTrailing,
  });
  final int areaId;

  /// Key prefix for the rings and the panel ("gaming-ring" gives
  /// `gaming-ring-ID` and `gaming-ring-panel-ID`).
  final String prefix;
  final RingCardLook look;

  /// The card's backdrop (fills the card, behind everything).
  final Widget background;
  final String title;
  final String summary;

  /// What sits in the pop-out tile.
  final Widget icon;

  /// Something is moving (a print, a bake, a game): the icon bobs.
  final bool live;
  final List<RingItem> items;

  /// The panel under the picked ring.
  final Widget Function(BuildContext context, RingItem item) panel;

  /// The ring picked until you tap one.
  final String? initial;

  /// An extra ring at the end (+ new).
  final Widget? trailing;

  /// Under the header, before the rings (an animation strip).
  final Widget? under;

  /// After the panel: stash, projects, apps.
  final List<Widget> footer;

  /// Right of the title (a buddy).
  final Widget? titleTrailing;

  @override
  State<ProjectRingCard> createState() => _ProjectRingCardState();
}

class _ProjectRingCardState extends State<ProjectRingCard>
    with SingleTickerProviderStateMixin {
  String? _picked;
  bool _pressed = false;
  late final _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  static final _test = Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ProjectRingCard old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final move =
        widget.live && !_test && !MediaQuery.disableAnimationsOf(context);
    if (move && !_bob.isAnimating) {
      unawaited(_bob.repeat());
    } else if (!move && _bob.isAnimating) {
      _bob.stop();
      _bob.value = 0;
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  void _openPage() =>
      Navigator.of(context).push(ProjectScreen.route(widget.areaId));

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final items = widget.items;
    final sel =
        items.where((i) => i.id == _picked).firstOrNull ??
        items.where((i) => i.id == widget.initial).firstOrNull ??
        items.firstOrNull;
    final many = items.length + (widget.trailing == null ? 0 : 1) > 4;

    Widget ring(RingItem it) => _Ring(
      key: ValueKey('${widget.prefix}-${it.id}'),
      item: it,
      picked: it.id == sel?.id,
      look: look,
      onTap: () {
        if (it.id == sel?.id) {
          (it.onOpen ?? _openPage)();
        } else {
          setState(() => _picked = it.id);
        }
      },
    );

    final body = Material(
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      color: Colors.transparent,
      // Build 381: shared pieces inside (the app dock, game art) take the
      // card's own font, never the plain app font.
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontFamily: look.ringLabelStyle.fontFamily,
          fontVariations: look.ringLabelStyle.fontVariations,
        ),
        child: Stack(
          children: [
            Positioned.fill(child: widget.background),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 38, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    key: ValueKey('hobby-card-${widget.areaId}'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: _openPage,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Text(
                                widget.title,
                                key: ValueKey(
                                  'ring-card-title-${widget.areaId}',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: look.titleStyle.copyWith(
                                  color: look.ink,
                                ),
                              ),
                            ),
                            ?widget.titleTrailing,
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 6,
                                bottom: 4,
                              ),
                              child: Text(
                                'overview ›',
                                style: look.summaryStyle.copyWith(
                                  color: look.sub,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.summary,
                          key: ValueKey('ring-card-summary-${widget.areaId}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: look.summaryStyle.copyWith(color: look.sub),
                        ),
                      ],
                    ),
                  ),
                  ?widget.under,
                  const SizedBox(height: 8),
                  if (many)
                    SizedBox(
                      height: 120,
                      child: ListView(
                        key: ValueKey('${widget.prefix}-row'),
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final it in items)
                            SizedBox(width: 78, child: ring(it)),
                          if (widget.trailing != null)
                            SizedBox(width: 78, child: widget.trailing),
                        ],
                      ),
                    )
                  else
                    Row(
                      key: ValueKey('${widget.prefix}-row'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final it in items) Expanded(child: ring(it)),
                        if (widget.trailing != null)
                          Expanded(child: widget.trailing!),
                        for (
                          var i =
                              items.length + (widget.trailing == null ? 0 : 1);
                          i < 4;
                          i++
                        )
                          const Expanded(child: SizedBox()),
                      ],
                    ),
                  if (sel != null)
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(
                          scale: Tween(begin: 0.96, end: 1.0).animate(a),
                          alignment: Alignment.topCenter,
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey('${widget.prefix}-panel-${sel.id}'),
                        child: widget.panel(context, sel),
                      ),
                    ),
                  ...widget.footer,
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(padding: const EdgeInsets.only(top: 22), child: body),
        Positioned(
          left: 14,
          top: 0,
          child: GestureDetector(
            key: ValueKey('ring-card-icon-${widget.areaId}'),
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: () {
              setState(() => _pressed = false);
              _openPage();
            },
            child: AnimatedBuilder(
              animation: _bob,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, -2.5 * math.sin(_bob.value * 2 * math.pi)),
                child: child,
              ),
              child: AnimatedScale(
                scale: _pressed ? 0.88 : 1,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutBack,
                child: Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: look.iconFill,
                    borderRadius: BorderRadius.circular(17),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.surface,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: widget.icon,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({
    super.key,
    required this.item,
    required this.picked,
    required this.look,
    required this.onTap,
  });
  final RingItem item;
  final bool picked;
  final RingCardLook look;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
      decoration: BoxDecoration(
        color: picked ? look.pickFill : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: picked ? look.ink : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        children: [
          SizedBox(
            width: 54,
            height: 54,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: item.fraction.clamp(0.0, 1.0)),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => CustomPaint(
                      painter: RingPainter(
                        v,
                        item.color,
                        look.track,
                        dashed: item.dashed,
                      ),
                    ),
                  ),
                ),
                ClipOval(
                  child: SizedBox(width: 38, height: 38, child: item.picture),
                ),
                if (item.badge != null)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: item.badge,
                        shape: BoxShape.circle,
                        border: Border.all(color: look.track, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: look.ringLabelStyle.copyWith(
              color: picked ? look.ink : look.label,
            ),
          ),
          if (item.sub.isNotEmpty)
            Text(
              item.sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: look.ringSubStyle.copyWith(color: look.sub),
            ),
        ],
      ),
    ),
  );
}

/// A ring that fills clockwise from the top; dashed when there's nothing
/// to show yet.
class RingPainter extends CustomPainter {
  RingPainter(this.v, this.color, this.track, {this.dashed = false});
  final double v;
  final Color color;
  final Color track;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 5.0;
    final r = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    if (dashed) {
      p.color = color.withValues(alpha: 0.7);
      for (var a = 0.0; a < 2 * math.pi; a += math.pi / 6) {
        canvas.drawArc(r, a, math.pi / 12, false, p);
      }
      return;
    }
    p.color = track;
    canvas.drawArc(r, 0, 2 * math.pi, false, p);
    if (v <= 0) return;
    p.color = color;
    canvas.drawArc(r, -math.pi / 2, 2 * math.pi * v, false, p);
  }

  @override
  bool shouldRepaint(RingPainter o) =>
      o.v != v || o.color != color || o.track != track || o.dashed != dashed;
}

/// A ring-shaped "+ new" at the end of the row.
class AddRing extends StatelessWidget {
  const AddRing({
    super.key,
    required this.look,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });
  final RingCardLook look;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(16),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
      child: Column(
        children: [
          SizedBox(
            width: 54,
            height: 54,
            child: CustomPaint(
              painter: RingPainter(0, look.sub, look.track, dashed: true),
              child: Center(
                child: Icon(Icons.add_rounded, color: look.sub, size: 24),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            style: look.ringLabelStyle.copyWith(color: look.label),
          ),
        ],
      ),
    ),
  );
}
