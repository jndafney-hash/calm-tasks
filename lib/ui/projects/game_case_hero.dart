import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import 'game_media.dart';

/// Build 296: the top of a game page. The case that flew in from the shelf
/// swings open, the disc (with the cover printed on it) slides out and
/// spins; a cart just lifts out. Over the blurred cover art.
class GameCaseHero extends StatefulWidget {
  const GameCaseHero({super.key, required this.info, this.backdrop = ''});
  final MediaInfo info;

  /// Wide art for the blurred background ('' = the cover).
  final String backdrop;

  @override
  State<GameCaseHero> createState() => _GameCaseHeroState();
}

class _GameCaseHeroState extends State<GameCaseHero>
    with TickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  Timer? _start;
  Timer? _rest;
  static final _test = Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _open.value = 1;
      return;
    }
    // After the flight from the shelf lands.
    _start = Timer(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      _open.forward().whenComplete(() {
        if (!mounted || _test) return;
        _spin.repeat();
        // Battery: the disc rests after a while.
        _rest = Timer(const Duration(seconds: 25), () {
          if (mounted) _spin.stop();
        });
      });
    });
  }

  @override
  void dispose() {
    _start?.cancel();
    _rest?.cancel();
    _open.dispose();
    _spin.dispose();
    super.dispose();
  }

  void _replay() {
    _rest?.cancel();
    _spin.stop();
    _open.forward(from: 0).whenComplete(() {
      if (mounted && !_test) _spin.repeat();
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final cart =
        info.media == GameMedia.cart || info.media == GameMedia.miniCart;
    final w = cart ? 140.0 : (info.media == GameMedia.disc ? 160.0 : 148.0);
    final glow = info.media == GameMedia.gameCase
        ? const Color(0xFF4FD8FF)
        : const Color(0xFFFF7A59);
    final back = widget.backdrop.isNotEmpty ? widget.backdrop : info.art;
    return GestureDetector(
      key: const ValueKey('game-case-hero'),
      onTap: _replay,
      child: SizedBox(
        height: 260,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Blurred art behind, fading into the page.
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xAAFFFFFF), Color(0x00FFFFFF)],
                  ).createShader(r),
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: CoverArt(title: info.title, art: back, width: 300),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: Listenable.merge([_open, _spin]),
              builder: (context, _) {
                final t = _open.value;
                double iv(double a, double b, [Curve c = Curves.easeInOut]) =>
                    c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
                if (cart) {
                  final lift = iv(0, 0.5, Curves.easeOutBack);
                  return Positioned(
                    left: 34,
                    top: 40 - 18 * lift,
                    child: _glowing(
                      glow,
                      lift,
                      Hero(
                        tag: info.tag,
                        child: GameMediaPiece(info: info, width: w),
                      ),
                    ),
                  );
                }
                // Open (0–.3), disc out (.25–.75), close (.6–.9).
                final open = iv(0, 0.3) * (1 - iv(0.6, 0.9));
                final out = iv(0.25, 0.75, Curves.easeOutBack);
                final h = info.media == GameMedia.disc ? w * 0.9 : w * 1.42;
                final disc = h * 0.72;
                final spin = _spin.value * 2 * math.pi + out * 3.5;
                return Positioned(
                  left: 28,
                  top: (260 - h) / 2,
                  child: SizedBox(
                    width: w + disc * 0.9,
                    height: h,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        // The tray (inside of the case), seen when open.
                        if (open > 0.02)
                          Positioned(
                            left: 0,
                            top: 0,
                            width: w,
                            height: h,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity:
                                    ((open * 3).clamp(0.0, 1.0) * (1 - out))
                                        .clamp(0.0, 1.0),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                      w * 0.06,
                                    ),
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF1A1430),
                                        Color(0xFF0D0A1C),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // The disc: in the tray, then out to the right.
                        Positioned(
                          left: (w - disc) / 2 + out * (w * 0.72),
                          top: (h - disc) / 2 - out * 6,
                          child: Opacity(
                            opacity: t > 0.08 ? 1 : 0,
                            child: Transform.rotate(
                              angle: spin,
                              child: Container(
                                key: const ValueKey('game-disc'),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: glow.withValues(alpha: 0.35 * out),
                                      blurRadius: 24,
                                    ),
                                  ],
                                ),
                                child: GameDiscView(
                                  info: info,
                                  size: disc * (1 + 0.15 * out),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // The case; its front swings open on the spine.
                        Positioned(
                          left: 0,
                          top: 0,
                          child: Transform(
                            alignment: Alignment.centerLeft,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0012)
                              ..rotateY(-open * 2.1),
                            child: _glowing(
                              glow,
                              1,
                              Hero(
                                tag: info.tag,
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.mode(
                                    Colors.black.withValues(alpha: open * 0.45),
                                    BlendMode.srcATop,
                                  ),
                                  child: GameMediaPiece(info: info, width: w),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _glowing(Color c, double a, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      boxShadow: [
        BoxShadow(color: c.withValues(alpha: 0.55 * a), blurRadius: 26),
        const BoxShadow(
          color: Color(0xAA000000),
          blurRadius: 24,
          offset: Offset(8, 14),
        ),
      ],
    ),
    child: child,
  );
}
