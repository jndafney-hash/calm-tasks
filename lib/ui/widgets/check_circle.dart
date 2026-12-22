import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The round (task) or rounded-square (subtask) tick box, with a soft
/// fill-and-pop animation. 44 px touch target.
class CheckCircle extends StatelessWidget {
  const CheckCircle({
    super.key,
    required this.done,
    required this.onTap,
    this.size = 26,
    this.square = false,
    this.color,
    this.semanticLabel,
  });

  final bool done;
  final VoidCallback onTap;
  final double size;
  final bool square;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = color ?? doneColor(context);
    final radius = square ? size * 0.3 : size / 2;
    return Semantics(
      checked: done,
      button: true,
      label: semanticLabel ?? (done ? 'Mark not done' : 'Mark done'),
      child: InkResponse(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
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
                  duration: const Duration(milliseconds: 180),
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

/// A small coloured dot (list colour).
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
