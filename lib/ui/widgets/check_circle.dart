import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'bouncy.dart';

/// The round (task) or rounded-square (subtask) tick box. Ticking it
/// pops the box and sends out a little burst of dots, with a light buzz.
/// 44 px touch target.
class CheckCircle extends StatefulWidget {
  const CheckCircle({
    super.key,
    required this.done,
    required this.onTap,
    this.size = 26,
    this.square = false,
    this.color,
    this.semanticLabel,
    this.onSettled,
  });

  /// After a tick's pop finishes (e.g. to let the row leave the list).
  final VoidCallback? onSettled;

  final bool done;
  final VoidCallback onTap;
  final double size;
  final bool square;
  final Color? color;
  final String? semanticLabel;

  @override
  State<CheckCircle> createState() => _CheckCircleState();
}

class _CheckCircleState extends State<CheckCircle>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    _pop.addStatusListener((s) {
      if (s == AnimationStatus.completed && widget.done) {
        widget.onSettled?.call();
      }
    });
  }

  @override
  void didUpdateWidget(CheckCircle old) {
    super.didUpdateWidget(old);
    // Ticked (here or elsewhere, e.g. a swipe): celebrate.
    if (widget.done && !old.done) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = widget.color ?? doneColor(context);
    final size = widget.size;
    final done = widget.done;
    final radius = widget.square ? size * 0.3 : size / 2;
    return Semantics(
      checked: done,
      button: true,
      label: widget.semanticLabel ?? (done ? 'Mark not done' : 'Mark done'),
      child: InkResponse(
        onTap: () {
          if (done) {
            HapticFeedback.selectionClick();
          } else {
            HapticFeedback.lightImpact();
          }
          widget.onTap();
        },
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: AnimatedBuilder(
            animation: _pop,
            builder: (context, child) {
              final t = _pop.value;
              // 1 → 1.28 → a little under → 1.
              final pop = t >= 1
                  ? 1.0
                  : 1 + math.sin(t * math.pi * 2) * math.exp(-3.5 * t) * 0.28;
              return CustomPaint(
                foregroundPainter: t < 1
                    ? BurstPainter(t: t, color: fill)
                    : null,
                child: Center(
                  child: Transform.scale(scale: pop, child: child),
                ),
              );
            },
            child: AnimatedScale(
              scale: done ? 1.0 : 0.94,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: done ? fill : Colors.transparent,
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: done ? fill : scheme.outline,
                    width: 2,
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (c, a) =>
                      ScaleTransition(scale: a, child: c),
                  child: done
                      ? Icon(
                          Icons.check_rounded,
                          key: const ValueKey(1),
                          size: size * 0.62,
                          color: Colors.white,
                        )
                      : const SizedBox.shrink(key: ValueKey(0)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small colored dot (list color).
class ListDot extends StatelessWidget {
  const ListDot(this.color, {super.key, this.size = 8});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
