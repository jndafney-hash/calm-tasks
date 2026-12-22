import 'package:material_ui/material_ui.dart';

/// The bubbly card look of the water and hygiene cards, for everything:
/// a soft wash of [tint] fading through lavender, a glossy shine in the
/// corner, a pearly edge and a colored shadow. A drop-in for [Card].
class BubbleCard extends StatelessWidget {
  const BubbleCard({
    super.key,
    required this.child,
    this.tint,
    this.base,
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.strength = 1,
    this.shine = true,
    this.color,
    this.clipBehavior,
  });

  /// Like [Card.color]: the surface under the wash.
  final Color? color;

  /// Always clipped (kept so it drops in for [Card]).
  final Clip? clipBehavior;

  final Widget child;

  /// The card's color (the theme's primary if null).
  final Color? tint;

  /// The surface under the wash (the theme's card color if null).
  final Color? base;
  final EdgeInsetsGeometry margin;
  final double radius;

  /// How strong the wash is (task rows use less).
  final double strength;
  final bool shine;

  static const _lavender = Color(0xFFB9A7E8);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = tint ?? scheme.primary;
    final surface = base ?? color ?? scheme.surfaceContainerLowest;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: c.withValues(alpha: (dark ? 0.22 : 0.14) * strength),
      ),
    );
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: (dark ? 0.0 : 0.10) * strength),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  c.withValues(alpha: 0.12 * strength),
                  _lavender.withValues(alpha: 0.05 * strength),
                  c.withValues(alpha: 0.025 * strength),
                ],
              ),
            ),
            child: shine
                ? CustomPaint(
                    foregroundPainter: _Shine(dark: dark, strength: strength),
                    child: child,
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

/// The glossy highlight of a soap bubble, small, in the top-left corner.
class _Shine extends CustomPainter {
  _Shine({required this.dark, required this.strength});

  final bool dark;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: (dark ? 0.06 : 0.55) * strength);
    canvas.drawOval(const Rect.fromLTWH(12, 7, 26, 7), p);
    canvas.drawOval(const Rect.fromLTWH(41, 8, 6, 5), p);
  }

  @override
  bool shouldRepaint(_Shine o) => o.dark != dark || o.strength != strength;
}

/// A round soap-bubble icon (like the hygiene steps): soft fill, pearly
/// rim, shine.
class BubbleIcon extends StatelessWidget {
  const BubbleIcon({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
    this.filled = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: filled
              ? [Color.lerp(color, Colors.white, 0.3)!, color]
              : [
                  Color.alphaBlend(color.withValues(alpha: 0.06), surface),
                  Color.alphaBlend(color.withValues(alpha: 0.2), surface),
                ],
        ),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.4),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: size * 0.2,
            top: size * 0.14,
            child: Container(
              width: size * 0.26,
              height: size * 0.14,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(size),
              ),
            ),
          ),
          Icon(icon, size: size * 0.52, color: filled ? Colors.white : color),
        ],
      ),
    );
  }
}
