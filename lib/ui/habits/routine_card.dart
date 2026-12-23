import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/fill_level.dart';
import '../../core/habit_log.dart';
import '../../core/habits.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import '../widgets/scroll_slosh.dart';
import 'edit_habit_screen.dart';
import 'habit_style.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';

/// Habit categories shown on Today as their own card (pref `today_cards`).
List<int> todayCardIds(TaskStore store) => [
  for (final p in (store.pref('today_cards') ?? '').split(','))
    ?int.tryParse(p),
];

Future<void> _setCardIds(TaskStore store, List<int> ids) =>
    store.setPref('today_cards', ids.join(','));

/// One routine step to start with.
class RoutineItem {
  const RoutineItem(
    this.name,
    this.icon, {
    this.times = 1,
    this.weekly = 0,
    this.on = true,
  });

  final String name;
  final IconData icon;

  /// Times a day (brushing: 2).
  final int times;

  /// Times a week instead of daily (0 = daily).
  final int weekly;

  /// Picked at first.
  final bool on;

  int get iconIndex => math.max(0, habitIcons.indexOf(icon));
}

const hygieneItems = [
  RoutineItem('Brush teeth', Icons.sentiment_satisfied_alt_rounded, times: 2),
  RoutineItem('Floss', Icons.gesture_rounded),
  RoutineItem('Shower', Icons.shower_outlined),
  RoutineItem('Wash face', Icons.face_outlined),
  RoutineItem('Skincare', Icons.face_retouching_natural_outlined),
  RoutineItem('Deodorant', Icons.air_rounded),
  RoutineItem('Mouthwash', Icons.local_drink_outlined, on: false),
  RoutineItem('Wash hands', Icons.clean_hands_outlined, on: false),
  RoutineItem('Bath', Icons.bathtub_outlined, weekly: 1, on: false),
  RoutineItem('Trim nails', Icons.content_cut_outlined, weekly: 1, on: false),
  RoutineItem('Fresh sheets', Icons.bed_outlined, weekly: 1, on: false),
];

const _hygieneColor = 0xFF5FB3B3;

/// A routine category by name (made if missing).
Future<HabitCategory> routineCategory(
  TaskStore store,
  String name,
  int color,
  IconData icon,
) async {
  for (final c in store.categories) {
    if (c.name.toLowerCase() == name.toLowerCase()) return c;
  }
  return store.addCategory(
    HabitCategory(
      id: 0,
      name: name,
      color: color,
      icon: math.max(0, habitIcons.indexOf(icon)),
    ),
  );
}

Habit _habitFor(RoutineItem i, HabitCategory c, DateTime now) => Habit(
  id: 0,
  name: i.name,
  color: c.color,
  icon: i.iconIndex,
  createdAt: now,
  categoryId: c.id,
  kind: i.times > 1 ? HabitKind.amount : HabitKind.check,
  target: i.times.toDouble(),
  unit: i.times > 1 ? 'times' : '',
  repeat: i.weekly > 0 ? HabitRepeat.perWeek : HabitRepeat.daily,
  times: i.weekly > 0 ? i.weekly : 3,
);

/// Sets up (or changes) the hygiene card: pick the steps, they become
/// habits in the Hygiene category, and the card goes on Today.
Future<void> showHygieneSetup(BuildContext context) => showRoutineSetup(
  context,
  name: 'Hygiene',
  color: _hygieneColor,
  icon: Icons.spa_outlined,
  items: hygieneItems,
  title: 'Hygiene routine',
  blurb:
      'Pick your steps. They show as bubbles on Today; weekly ones '
      'appear until done that week.',
);

/// Sets up a routine card (hygiene, fitness): pick from [items]; they
/// become habits in the [name] category and the card goes on Today.
Future<void> showRoutineSetup(
  BuildContext context, {
  required String name,
  required int color,
  required IconData icon,
  required List<RoutineItem> items,
  required String title,
  required String blurb,
}) async {
  final store = StoreScope.read(context);
  final cat = await routineCategory(store, name, color, icon);
  if (!context.mounted) return;
  final existing = {
    for (final h in store.habits.habits)
      if (h.categoryId == cat.id) h.name.toLowerCase(): h,
  };
  final picked = <String>{
    for (final i in items)
      if (existing[i.name.toLowerCase()]?.archived == false ||
          (existing.isEmpty && i.on))
        i.name,
  };
  final extra = [
    for (final h in existing.values)
      if (!h.archived &&
          !items.any((i) => i.name.toLowerCase() == h.name.toLowerCase()))
        h,
  ];
  final shown = todayCardIds(store).contains(cat.id);
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final color = Color(cat.color);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: text.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  blurb,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final i in items)
                      FilterChip(
                        avatar: Icon(i.icon, size: 18, color: color),
                        label: Text(
                          i.times > 1
                              ? '${i.name} · ${i.times}×'
                              : i.weekly > 0
                              ? '${i.name} · weekly'
                              : i.name,
                        ),
                        selected: picked.contains(i.name),
                        selectedColor: color.withValues(alpha: 0.18),
                        showCheckmark: false,
                        onSelected: (v) => setState(
                          () => v ? picked.add(i.name) : picked.remove(i.name),
                        ),
                      ),
                    for (final h in extra)
                      Chip(
                        avatar: Icon(habitIcon(h), size: 18, color: color),
                        label: Text(h.name),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add your own step'),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    minimumSize: const Size(0, 52),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: picked.isEmpty && extra.isEmpty
                      ? null
                      : () => Navigator.pop(context, true),
                  child: Text(shown ? 'Save' : 'Add to Today'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (ok == null) return;
  // Apply the picks: new steps become habits; unpicked ones are archived
  // (their history stays).
  var order = store.habits.habits.length;
  for (final i in items) {
    final h = existing[i.name.toLowerCase()];
    final want = picked.contains(i.name);
    if (h == null && want) {
      await store.addHabit(
        _habitFor(i, cat, store.now).copyWith(sortOrder: order++),
      );
    } else if (h != null && h.archived == want) {
      await store.updateHabit(h.copyWith(archived: !want));
    }
  }
  final ids = todayCardIds(store);
  if (!ids.contains(cat.id)) await _setCardIds(store, [...ids, cat.id]);
  if (ok == false && context.mounted) {
    await Navigator.of(context).push(EditHabitScreen.route(categoryId: cat.id));
  }
}

/// Today's card for a routine category: one bubble per step that pops
/// when done, and an orb that fills with foam ("Squeaky clean" at the end).
class RoutineCard extends StatelessWidget {
  const RoutineCard({super.key, required this.category, required this.day});

  final HabitCategory category;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(category.color);
    final steps = store.habits
        .dueList(day, firstWeekday: firstWeekdayOf(context))
        .where((h) => h.categoryId == category.id)
        .toList();
    if (steps.isEmpty) return const SizedBox.shrink();
    // Partial credit for 1 of 2 brushes.
    var progress = 0.0;
    var done = 0;
    for (final h in steps) {
      final v = store.habits.valueOn(h.id, day);
      progress += (v / h.goal).clamp(0.0, 1.0);
      if (v >= h.goal) done++;
    }
    final fraction = progress / steps.length;
    final all = done == steps.length;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: 0.13),
              const Color(0xFFB9A7E8).withValues(alpha: 0.06),
              color.withValues(alpha: 0.03),
            ],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                FreshOrb(fraction: fraction, color: color, size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name.toUpperCase(),
                        style: text.labelMedium?.copyWith(
                          color: color,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '$done',
                              style: const TextStyle(
                                fontFamily: 'Manrope',
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            TextSpan(
                              text: ' / ${steps.length} steps',
                              style: text.titleMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Text(
                          key: ValueKey(all ? 2 : (done > 0 ? 1 : 0)),
                          all
                              ? 'Squeaky clean ✨'
                              : done > 0
                              ? 'Getting fresh · ${steps.length - done} to go'
                              : 'A fresh start',
                          style: text.bodyMedium?.copyWith(
                            color: all ? color : scheme.onSurfaceVariant,
                            fontWeight: all ? FontWeight.w600 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit routine',
                  onPressed: () => _menu(context),
                  icon: const Icon(Icons.more_horiz_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) {
                // As many to a row as fit, spread evenly.
                final per = (box.maxWidth / 72).floor().clamp(1, 6);
                return Wrap(
                  runSpacing: 8,
                  children: [
                    for (final h in steps)
                      RoutineBubble(
                        width: box.maxWidth / per,
                        key: ValueKey(h.id),
                        habit: h,
                        value: store.habits.valueOn(h.id, day),
                        color: color,
                        onTap: () => _tap(context, h),
                        onLongPress: () => showLogSheet(context, h, day),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Tap: one more (or done); tapped again when complete, undone.
  Future<void> _tap(BuildContext context, Habit h) async {
    final store = StoreScope.read(context);
    final v = store.habits.valueOn(h.id, day);
    if (v >= h.goal) {
      HapticFeedback.selectionClick();
      await store.setHabitValue(h.id, day, 0);
    } else {
      HapticFeedback.lightImpact();
      await store.tapHabit(h, day);
    }
  }

  Future<void> _menu(BuildContext context) async {
    final store = StoreScope.read(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Choose steps'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: const Text('Add your own step'),
              onTap: () => Navigator.pop(context, 'add'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility_off_outlined),
              title: const Text('Remove card from Today'),
              subtitle: const Text('The steps stay in your habits'),
              onTap: () => Navigator.pop(context, 'hide'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'edit':
        await showHygieneSetup(context);
      case 'add':
        await Navigator.of(context)
            .push(EditHabitScreen.route(categoryId: category.id));
      case 'hide':
        await _setCardIds(
          store,
          todayCardIds(store).where((id) => id != category.id).toList(),
        );
    }
  }
}

/// One step: a soap bubble that pops (with a little burst) when done.
class RoutineBubble extends StatefulWidget {
  const RoutineBubble({
    super.key,
    required this.habit,
    required this.value,
    required this.color,
    required this.onTap,
    required this.onLongPress,
    this.width = 76,
  });

  final double width;
  final Habit habit;
  final double value;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<RoutineBubble> createState() => _RoutineBubbleState();
}

class _RoutineBubbleState extends State<RoutineBubble>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void didUpdateWidget(RoutineBubble old) {
    super.didUpdateWidget(old);
    if (widget.value > old.value) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final done = widget.value >= h.goal;
    final part = (widget.value / h.goal).clamp(0.0, 1.0);
    final color = widget.color;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    const size = 54.0;
    return Semantics(
      button: true,
      label:
          '${h.name}, ${done
              ? 'done'
              : h.isAmount
              ? '${formatAmount(widget.value)} of ${formatAmount(h.goal)}'
              : 'not done'}',
      child: GestureDetector(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: Bouncy(
          scale: 0.9,
          child: SizedBox(
            width: widget.width,
            child: Column(
              children: [
                AnimatedBuilder(
                  animation: _pop,
                  builder: (context, child) {
                    final t = _pop.value;
                    // Squish, then a springy overshoot.
                    final s = t < 0.18
                        ? 1 - 0.16 * (t / 0.18)
                        : 0.84 +
                              0.16 *
                                  Curves.elasticOut.transform(
                                    ((t - 0.18) / 0.82).clamp(0.0, 1.0),
                                  );
                    return CustomPaint(
                      foregroundPainter: _BurstPainter(
                        t: t,
                        color: color,
                        show: t < 1 && done,
                      ),
                      child: Transform.scale(scale: s, child: child),
                    );
                  },
                  child: SizedBox.square(
                    dimension: size + 8,
                    child: CustomPaint(
                      painter: _BubblePainter(
                        color: color,
                        fill: done ? 1 : part,
                        done: done,
                        surface: scheme.surface,
                      ),
                      child: Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (c, a) =>
                              ScaleTransition(scale: a, child: c),
                          child: Icon(
                            done ? Icons.check_rounded : habitIcon(h),
                            key: ValueKey(done),
                            size: done ? 28 : 24,
                            color: done ? Colors.white : color,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Pips for 2× steps (room kept for all, so labels line up).
                SizedBox(
                  height: 9,
                  child: h.isAmount && h.goal > 1 && h.goal <= 6
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < h.goal; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: i < widget.value
                                      ? color
                                      : color.withValues(alpha: 0.22),
                                ),
                              ),
                          ],
                        )
                      : null,
                ),
                Text(
                  h.name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall?.copyWith(
                    height: 1.15,
                    color: done ? color : scheme.onSurfaceVariant,
                    fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A soap bubble: a pearly rim, a shine, and color rising inside.
class _BubblePainter extends CustomPainter {
  _BubblePainter({
    required this.color,
    required this.fill,
    required this.done,
    required this.surface,
  });

  final Color color;
  final double fill;
  final bool done;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 4;
    final circle = Rect.fromCircle(center: c, radius: r);
    // Body.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          colors: done
              ? [Color.lerp(color, Colors.white, 0.25)!, color]
              : [
                  Color.alphaBlend(color.withValues(alpha: 0.05), surface),
                  Color.alphaBlend(color.withValues(alpha: 0.16), surface),
                ],
        ).createShader(circle),
    );
    // Partly done (1 of 2): color rises from the bottom.
    if (!done && fill > 0) {
      canvas.save();
      canvas.clipPath(Path()..addOval(circle));
      final top = c.dy + r - 2 * r * fill;
      canvas.drawRect(
        Rect.fromLTRB(c.dx - r, top, c.dx + r, c.dy + r),
        Paint()..color = color.withValues(alpha: 0.35),
      );
      canvas.restore();
    }
    // Pearly rim.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..shader = SweepGradient(
          colors: [
            color.withValues(alpha: 0.9),
            const Color(0xFFB9A7E8).withValues(alpha: 0.8),
            const Color(0xFFF5B8D0).withValues(alpha: 0.7),
            const Color(0xFF9FD8F5).withValues(alpha: 0.8),
            color.withValues(alpha: 0.9),
          ],
        ).createShader(circle),
    );
    // Shine.
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(-r * 0.42, -r * 0.48),
        width: r * 0.42,
        height: r * 0.26,
      ),
      Paint()..color = Colors.white.withValues(alpha: done ? 0.5 : 0.75),
    );
  }

  @override
  bool shouldRepaint(_BubblePainter o) =>
      o.color != color ||
      o.fill != fill ||
      o.done != done ||
      o.surface != surface;
}

/// Little bubbles flying out of a popped one.
class _BurstPainter extends CustomPainter {
  _BurstPainter({required this.t, required this.color, required this.show});

  final double t;
  final Color color;
  final bool show;

  @override
  void paint(Canvas canvas, Size size) {
    if (!show) return;
    final c = size.center(Offset.zero);
    final e = Curves.easeOutCubic.transform(t);
    final fade = (1 - t).clamp(0.0, 1.0);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + 0.3;
      final d = size.shortestSide * (0.38 + 0.32 * e) * (i.isEven ? 1 : 0.8);
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      final r = (i.isEven ? 4.0 : 2.8) * (1 - 0.4 * e);
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: 0.8 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter o) => o.t != t || o.show != show;
}

/// A round bubble that fills with foam as the routine gets done; at the
/// end a few bubbles float up out of it. Animates only on change.
class FreshOrb extends StatefulWidget {
  const FreshOrb({
    super.key,
    required this.fraction,
    required this.color,
    this.size = 64,
  });

  final double fraction;
  final Color color;
  final double size;

  @override
  State<FreshOrb> createState() => _FreshOrbState();
}

class _FreshOrbState extends State<FreshOrb> with TickerProviderStateMixin {
  late final _level = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    animationBehavior: AnimationBehavior.preserve,
  );
  late final _float = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  late double _from = widget.fraction;

  /// Scrolling makes the foam bounce.
  late final _slosh = Slosh(this, () => setState(() {}));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _slosh.listen(ScrollSlosh.of(context));
  }

  @override
  void didUpdateWidget(FreshOrb old) {
    super.didUpdateWidget(old);
    if (old.fraction != widget.fraction) {
      _from = _shown;
      _level.forward(from: 0);
      if (widget.fraction >= 1 && old.fraction < 1) {
        HapticFeedback.mediumImpact();
        _float.forward(from: 0);
      }
    }
  }

  double get _shown =>
      _from +
      (widget.fraction - _from) * Curves.easeOutBack.transform(_level.value);

  @override
  void dispose() {
    _level.dispose();
    _float.dispose();
    _slosh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: AnimatedBuilder(
      animation: Listenable.merge([_level, _float]),
      builder: (context, _) => CustomPaint(
        painter: _OrbPainter(
          fill: _level.isAnimating ? _shown : widget.fraction,
          color: widget.color,
          float: _float.value,
          tilt: _slosh.tilt,
          wobble: _slosh.phase,
          surface: Theme.of(context).colorScheme.surface,
        ),
      ),
    ),
  );
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.fill,
    required this.color,
    required this.float,
    required this.surface,
    this.tilt = 0,
    this.wobble = 0,
  });

  /// From scrolling: lean of the foam (-1..1) and a moving phase.
  final double tilt;
  final double wobble;

  /// Share of the goal; drawn by amount (a round orb holds less near the
  /// top and bottom, so a quarter sits a bit higher than a quarter up).
  final double fill;
  final Color color;
  final double float;
  final Color surface;

  // Foam bubbles inside: (x, y, radius) in units of the orb's radius.
  static const _foam = [
    (-0.45, 0.55, 0.18),
    (-0.05, 0.62, 0.22),
    (0.4, 0.5, 0.16),
    (-0.3, 0.2, 0.13),
    (0.18, 0.25, 0.15),
    (0.5, 0.05, 0.1),
    (-0.55, -0.1, 0.1),
    (0.0, -0.15, 0.12),
    (-0.25, -0.45, 0.09),
    (0.3, -0.4, 0.1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 3;
    final circle = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Color.alphaBlend(color.withValues(alpha: 0.08), surface),
    );
    final f = fill.clamp(0.0, 1.05);
    if (f > 0) {
      canvas.save();
      canvas.clipPath(Path()..addOval(circle));
      final top = c.dy + r - 2 * r * (f <= 1 ? circleHeightFor(f) : f);
      // Foam body with a soft wavy top, leaning when scrolled.
      double y(double x) =>
          top +
          tilt * r * 0.35 * (x / r) +
          math.sin(x / r * 3 + wobble * 2) * tilt.abs() * r * 0.06;
      final body = Path()..moveTo(c.dx - r, y(-r));
      for (var x = -r; x < r - 0.01; x += r / 4) {
        body.quadraticBezierTo(
          c.dx + x + r / 8,
          y(x + r / 8) - r * 0.08,
          c.dx + x + r / 4,
          y(x + r / 4),
        );
      }
      body
        ..lineTo(c.dx + r, c.dy + r)
        ..lineTo(c.dx - r, c.dy + r)
        ..close();
      canvas.drawPath(
        body,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(color, Colors.white, 0.35)!, color],
          ).createShader(circle),
      );
      // Foam bubbles below the surface.
      for (final (x, y, br) in _foam) {
        final p =
            c +
            Offset(
              x * r + math.sin(wobble * 3 + y * 5) * tilt.abs() * 3,
              y * r,
            );
        if (p.dy - br * r < top + tilt * r * 0.35 * x) continue;
        canvas.drawCircle(
          p,
          br * r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = Colors.white.withValues(alpha: 0.55),
        );
      }
      canvas.restore();
    }
    // Rim and shine.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..shader = SweepGradient(
          colors: [
            color,
            const Color(0xFFB9A7E8),
            const Color(0xFFF5B8D0),
            const Color(0xFF9FD8F5),
            color,
          ],
        ).createShader(circle),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: c + Offset(-r * 0.4, -r * 0.5),
        width: r * 0.45,
        height: r * 0.26,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.7),
    );
    // All done: bubbles float up and away.
    if (float < 1) {
      final e = Curves.easeOut.transform(float);
      for (var i = 0; i < 6; i++) {
        final x = c.dx + (i - 2.5) * r * 0.32 + math.sin(float * 6 + i) * 4;
        final y = c.dy - r * 0.2 - e * r * (1.6 + (i % 3) * 0.35);
        canvas.drawCircle(
          Offset(x, y),
          r * (0.08 + (i % 3) * 0.03),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = color.withValues(alpha: (1 - float) * 0.9),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_OrbPainter o) =>
      o.fill != fill ||
      o.float != float ||
      o.color != color ||
      o.tilt != tilt ||
      o.wobble != wobble ||
      o.surface != surface;
}
