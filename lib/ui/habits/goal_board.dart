import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/goals.dart';

/// The Goals board look: cork, paper notes, pins and tape. Everything is
/// painted once (no running animations), so it stays light on battery.

/// Each goal's own color, picked from its id so it never changes.
const goalColors = [
  Color(0xFF4F8FB8), // blue
  Color(0xFFC96F4A), // orange
  Color(0xFF6B5AA8), // purple
  Color(0xFF3F8F6A), // green
  Color(0xFFC9A24A), // gold
  Color(0xFFC45C8A), // pink
];

int _hash(String s) {
  var h = 7;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

Color goalColor(HabitGoal g) => goalColors[_hash(g.id) % goalColors.length];

/// A small tilt, -2..2 degrees, the same every time for the same id.
double tiltOf(String id, {double max = 2}) {
  final t = (_hash('$id-tilt') % 1000) / 999.0; // 0..1
  return (t * 2 - 1) * max * math.pi / 180;
}

/// The paper a note is printed on, for this color.
Color paperOf(BuildContext context, Color c) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return dark
      ? Color.lerp(const Color(0xFF2E2922), c, 0.28)!
      : Color.lerp(const Color(0xFFFFFCF2), c, 0.16)!;
}

/// Plain cream paper (quotes, check-in slips, tags).
Color creamOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF3A3328)
    : const Color(0xFFFFFBEA);

/// Ink on paper.
Color inkOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFF3EBDD)
    : const Color(0xFF4A3F20);

Color faintInkOf(BuildContext context) => inkOf(context).withValues(alpha: 0.7);

/// The cork panel: tan, dotted, with a darker frame.
class CorkBoard extends StatelessWidget {
  const CorkBoard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 18, 14, 16),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF5A4630) : const Color(0xFFD9B98A);
    final dot = dark ? const Color(0xFF4A3A27) : const Color(0xFFC9A06B);
    final frame = dark ? const Color(0xFF3E2F20) : const Color(0xFFB98C58);
    return Container(
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: frame, width: 4),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: CustomPaint(
          painter: _CorkDots(dot),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _CorkDots extends CustomPainter {
  _CorkDots(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    const step = 9.0;
    for (var y = 4.0; y < size.height; y += step) {
      final shift = ((y / step).floor().isOdd) ? step / 2 : 0.0;
      for (var x = 4.0 + shift; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.1, p);
      }
    }
  }

  @override
  bool shouldRepaint(_CorkDots old) => old.color != color;
}

/// A round push pin.
class PushPin extends StatelessWidget {
  const PushPin({super.key, required this.color, this.size = 13});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        center: const Alignment(-0.35, -0.35),
        colors: [Color.lerp(color, Colors.white, 0.35)!, color],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x55000000),
          blurRadius: 2,
          offset: Offset(0, 1),
        ),
      ],
    ),
  );
}

/// A strip of see-through tape.
class TapeStrip extends StatelessWidget {
  const TapeStrip({super.key, this.width = 44});
  final double width;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -4 * math.pi / 180,
    child: Container(
      width: width,
      height: 15,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 2)],
      ),
    ),
  );
}

/// A paper note on the cork: tilted a little, with a pin (or tape) at the
/// top and a soft shadow.
class PaperNote extends StatelessWidget {
  const PaperNote({
    super.key,
    required this.child,
    this.paper,
    this.pin,
    this.tape = false,
    this.tilt = 0,
    this.padding = const EdgeInsets.fromLTRB(12, 15, 12, 12),
    this.onTap,
    this.onLongPress,
  });
  final Widget child;
  final Color? paper;

  /// The pin's color; null = no pin.
  final Color? pin;
  final bool tape;
  final double tilt;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final body = Material(
      color: paper ?? creamOf(context),
      borderRadius: BorderRadius.circular(4),
      elevation: 3,
      shadowColor: const Color(0x66000000),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: padding,
          child: DefaultTextStyle.merge(
            style: TextStyle(color: inkOf(context), fontSize: 12.5),
            child: child,
          ),
        ),
      ),
    );
    return Transform.rotate(
      angle: tilt,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          body,
          if (pin != null)
            Positioned(
              top: -6,
              left: 0,
              right: 0,
              child: Center(child: PushPin(color: pin!)),
            ),
          if (tape)
            const Positioned(
              top: -8,
              left: 0,
              right: 0,
              child: Center(child: TapeStrip()),
            ),
        ],
      ),
    );
  }
}

/// A photo in a white frame, taped to the board.
class Polaroid extends StatelessWidget {
  const Polaroid({
    super.key,
    required this.child,
    this.caption = '',
    this.tilt = 0,
    this.height = 80,
    this.onTap,
  });
  final Widget child;
  final String caption;
  final double tilt;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Transform.rotate(
      angle: tilt,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: dark ? const Color(0xFFE9E3D6) : Colors.white,
            elevation: 3,
            shadowColor: const Color(0x66000000),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: height, child: child),
                    SizedBox(
                      height: 16,
                      child: Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF6B5A3A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(
            top: -8,
            left: 0,
            right: 0,
            child: Center(child: TapeStrip()),
          ),
        ],
      ),
    );
  }
}

/// A thin progress bar in the goal's color.
class NoteBar extends StatelessWidget {
  const NoteBar({super.key, required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => LinearProgressIndicator(
        value: v,
        minHeight: 7,
        color: color,
        backgroundColor: inkOf(context).withValues(alpha: 0.12),
      ),
    ),
  );
}

/// Milestone dots: filled when reached.
class MilestoneDots extends StatelessWidget {
  const MilestoneDots({super.key, required this.goal});
  final HabitGoal goal;

  @override
  Widget build(BuildContext context) {
    final ink = inkOf(context);
    return Row(
      children: [
        for (final m in goal.sortedMilestones)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: goal.reached(m) ? ink : ink.withValues(alpha: 0.18),
            ),
          ),
      ],
    );
  }
}

/// Small caps label on the cork: MILESTONES, INSPIRATION…
class CorkLabel extends StatelessWidget {
  const CorkLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: dark ? const Color(0xFFF0E2C8) : const Color(0xFF5A4220),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
