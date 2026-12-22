import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/habits.dart';
import '../store_scope.dart';
import 'habit_widgets.dart';
import 'log_sheet.dart';

/// Today's big card for a "glass" habit (water): a glass that fills as you
/// tap + Glass, with a ripple each time and a cheer at the goal.
/// Long-press for a note or a typed total.
class WaterCard extends StatelessWidget {
  const WaterCard({super.key, required this.habit, required this.day});

  final Habit habit;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = Color(habit.color);
    final value = store.habits.valueOn(habit.id, day);
    final goal = habit.goal;
    final done = value >= goal;
    final left = goal - value;
    final unit = habit.unit.isEmpty ? 'glasses' : habit.unit;
    final stepLabel = habit.unit.isEmpty || habit.unit.startsWith('glass')
        ? 'Glass'
        : '${formatAmount(habit.step)} ${habit.unit}';

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: () => showLogSheet(context, habit, day),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.10),
                color.withValues(alpha: 0.02),
              ],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
          child: Row(
            children: [
              Semantics(
                label:
                    '${habit.name}: ${formatAmount(value)} of ${formatAmount(goal)} $unit',
                child: WaterGlass(
                  fraction: goal <= 0 ? 0 : value / goal,
                  marks: goal / habit.step <= 12
                      ? (goal / habit.step).round()
                      : 0,
                  color: color,
                  width: 74,
                  height: 104,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.name.toUpperCase(),
                      style: text.labelMedium?.copyWith(
                        color: color,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatAmount(value),
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                            ),
                          ),
                          TextSpan(
                            text: ' / ${formatAmount(goal)} $unit',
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
                        key: ValueKey(done),
                        done
                            ? value > goal
                                  ? 'Goal reached · ${formatAmount(value - goal)} extra'
                                  : 'Goal reached · nicely done'
                            : '${formatAmount(left)} to go',
                        style: text.bodyMedium?.copyWith(
                          color: done ? color : scheme.onSurfaceVariant,
                          fontWeight: done ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => habitTap(context, habit, day),
                            style: FilledButton.styleFrom(
                              backgroundColor: color,
                              shape: const StadiumBorder(),
                              minimumSize: const Size(0, 46),
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(stepLabel),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Take one off',
                          onPressed: value > 0
                              ? () => store.undoLastAmount(habit, day)
                              : null,
                          icon: const Icon(Icons.undo_rounded),
                        ),
                      ],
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
}

/// A glass with water at [fraction] (0..1, more is full). The surface
/// sways gently all the time; adding water makes it rise with a small
/// overshoot, a splash of droplets, a choppy surface and bubbles; taking
/// it away lets it fall back with a ripple. Still when the phone asks for
/// less motion.
class WaterGlass extends StatefulWidget {
  const WaterGlass({
    super.key,
    required this.fraction,
    required this.color,
    this.marks = 0,
    this.width = 74,
    this.height = 104,
  });

  final double fraction;
  final Color color;

  /// Level marks up the side (one per glass), 0 for none.
  final int marks;
  final double width;
  final double height;

  @override
  State<WaterGlass> createState() => _WaterGlassState();
}

class _WaterGlassState extends State<WaterGlass> with TickerProviderStateMixin {
  // One splash per change.
  late final _splash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
    value: 1,
  );

  // The slow sway, forever (not under tests: pumpAndSettle would wait).
  late final _sway = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  static final _testing = Platform.environment.containsKey('FLUTTER_TEST');

  late double _from = widget.fraction.clamp(0.0, 1.0);
  var _rising = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations || _testing;
    if (still && _sway.isAnimating) _sway.stop();
    if (!still && !_sway.isAnimating) _sway.repeat();
  }

  @override
  void didUpdateWidget(WaterGlass old) {
    super.didUpdateWidget(old);
    if (old.fraction != widget.fraction) {
      _from = _level(old.fraction);
      _rising = widget.fraction > old.fraction;
      _splash.forward(from: 0);
    }
  }

  double _level(double f) {
    final t = _splash.value;
    final target = f.clamp(0.0, 1.0);
    if (!_rising) {
      return _from + (target - _from) * Curves.easeOutCubic.transform(t);
    }
    // Rises past the mark a little, then settles (a soft spring).
    final e = 1 - math.pow(1 - t, 3).toDouble();
    final over = math.sin(t * math.pi * 1.6) * math.exp(-4 * t) * 0.07;
    return (_from +
            (target - _from) * e +
            over * (target - _from).abs().clamp(0.1, 1.0) * 3)
        .clamp(0.0, 1.06);
  }

  @override
  void dispose() {
    _splash.dispose();
    _sway.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: Listenable.merge([_splash, _sway]),
      builder: (context, _) {
        final t = _splash.value;
        return CustomPaint(
          size: Size(widget.width, widget.height),
          painter: _GlassPainter(
            level: _level(widget.fraction),
            chop: 1 - Curves.easeOut.transform(t),
            phase: _sway.value * math.pi * 2 + t * math.pi * 5,
            splash: _rising && t < 1 ? t : -1,
            color: widget.color,
            marks: widget.marks,
          ),
        );
      },
    ),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter({
    required this.level,
    required this.chop,
    required this.phase,
    required this.splash,
    required this.color,
    required this.marks,
  });

  final double level;

  /// 1 right after a change, 0 when calm.
  final double chop;
  final double phase;

  /// 0–1 through a splash; < 0 none.
  final double splash;
  final Color color;
  final int marks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const inset = 3.0;
    final top = inset, bottom = h - inset;
    final topL = inset, topR = w - inset;
    final botL = w * 0.17, botR = w * 0.83;

    final glass = Path()
      ..moveTo(topL, top)
      ..lineTo(botL, bottom - 8)
      ..quadraticBezierTo(botL + 1, bottom, botL + 9, bottom)
      ..lineTo(botR - 9, bottom)
      ..quadraticBezierTo(botR - 1, bottom, botR, bottom - 8)
      ..lineTo(topR, top);
    final inside = Path.from(glass)..close();

    // A faint tint, so an empty glass still reads as a glass.
    canvas.drawPath(inside, Paint()..color = color.withValues(alpha: 0.07));

    final inner = top + 6;
    final surface = bottom - (bottom - inner) * level;
    if (level > 0.001) {
      canvas.save();
      canvas.clipPath(inside);
      final amp = 1.3 + 4.2 * chop;
      Path wave(double shift, double scale, double speed) {
        final p = Path()..moveTo(0, surface);
        for (var x = 0.0; x <= w; x += 2) {
          final a = x / w * math.pi * 2;
          final y =
              math.sin(a + phase * speed + shift) * amp * scale +
              math.sin(a * 2.3 - phase * 0.7 + shift) * amp * 0.25 * chop;
          p.lineTo(x, surface + y);
        }
        return p
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
      }

      // A paler wave behind, moving the other way, then the water.
      canvas.drawPath(
        wave(math.pi * 0.8, 0.9, -1),
        Paint()..color = color.withValues(alpha: 0.3),
      );
      canvas.drawPath(
        wave(0, 1, 1),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.5),
              color.withValues(alpha: 0.92),
            ],
          ).createShader(Rect.fromLTWH(0, surface, w, h - surface)),
      );

      // Bubbles rising, wobbling a little.
      if (splash >= 0) {
        final fade = 1 - splash;
        final bubble = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.75 * fade);
        for (var i = 0; i < 7; i++) {
          final start = bottom - 4 - (i % 3) * 5;
          final rise = ((splash * 1.5 + i * 0.14) % 1) * (start - surface);
          final y = start - rise;
          final x = w * (0.28 + 0.07 * i) + math.sin(splash * 9 + i) * 2;
          if (y > surface + 3) {
            canvas.drawCircle(Offset(x, y), 1.4 + (i % 3) * 0.8, bubble);
          }
        }
      }
      canvas.restore();

      // Droplets thrown up from the surface, falling back.
      if (splash >= 0 && splash < 0.45) {
        final t = splash / 0.45;
        final drop = Paint()..color = color.withValues(alpha: 0.8 * (1 - t));
        for (var i = 0; i < 5; i++) {
          final dx = (i - 2) * 5.5 * t * 1.4;
          final up = math.sin(t * math.pi) * (10 + (i % 3) * 5);
          canvas.drawCircle(
            Offset(w / 2 + dx, surface - up),
            1.8 - (i % 2) * 0.5,
            drop,
          );
        }
      }
    }

    // Level marks.
    if (marks > 1) {
      final mp = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (var i = 1; i < marks; i++) {
        final y = bottom - (bottom - inner) * i / marks;
        final t = (y - top) / (bottom - top);
        final left = topL + (botL - topL) * t;
        canvas.drawLine(Offset(left + 4, y), Offset(left + 10, y), mp);
      }
    }

    // The glass itself and a highlight.
    canvas.drawPath(
      glass,
      Paint()
        ..color = color.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.74, top + 10),
      Offset(w * 0.69, bottom - 18),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_GlassPainter o) =>
      o.level != level ||
      o.chop != chop ||
      o.phase != phase ||
      o.splash != splash ||
      o.color != color ||
      o.marks != marks;
}
