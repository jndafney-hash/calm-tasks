import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import '../../core/gaming.dart' show artColors;

/// Build 296: games as physical media. Every piece shows the game's cover
/// art and, where the store has one, its logo instead of plain text.

/// What a piece of media needs to draw.
class MediaInfo {
  const MediaInfo({
    required this.title,
    this.source = '',
    this.art = '',
    this.logo = '',
    this.media = GameMedia.gameCase,
    this.faded = false,
  });
  final String title;
  final String source;
  final String art;
  final String logo;
  final GameMedia media;
  final bool faded;

  /// Hero tag shared by the shelf and the game page.
  String get tag => 'game-media-${title.toLowerCase()}';
}

/// Cover art over the game's own colors (they stay if it can't load).
class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.title,
    required this.art,
    this.width = 200,
    this.fallback = '',
  });
  final String title;
  final String art;
  final double width;

  /// Build 314: tried when [art] doesn't load (e.g. Steam DLC has no tall
  /// library picture, only its header).
  final String fallback;

  Widget _net(String url, double dpr, Widget Function() failed) =>
      Image.network(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: (width * dpr).round().clamp(64, 900),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => failed(),
      );

  @override
  Widget build(BuildContext context) {
    final (a, b) = artColors(title);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(a), Color(b)],
        ),
      ),
      child: () {
        Widget none() => const SizedBox.expand();
        Widget second() => fallback.startsWith('https://')
            ? _net(fallback, dpr, none)
            : none();
        return art.startsWith('https://') ? _net(art, dpr, second) : second();
      }(),
    );
  }
}

/// The game's logo picture, or its title in a bold styled font.
class GameLogo extends StatelessWidget {
  const GameLogo({
    super.key,
    required this.title,
    this.logo = '',
    this.size = 16,
    this.retro = false,
    this.align = TextAlign.center,
  });
  final String title;
  final String logo;
  final double size;
  final bool retro;
  final TextAlign align;

  Widget _text() => Text(
    title,
    key: const ValueKey('game-logo-text'),
    textAlign: align,
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: retro ? 'PressStart2P' : null,
      fontSize: retro ? size * 0.6 : size,
      height: retro ? 1.5 : 1.0,
      fontWeight: FontWeight.w900,
      fontStyle: retro ? FontStyle.normal : FontStyle.italic,
      letterSpacing: retro ? 0 : -0.3,
      color: Colors.white,
      shadows: [
        Shadow(
          color: const Color(0xFF000000).withValues(alpha: 0.7),
          offset: const Offset(0, 1.5),
          blurRadius: 2,
        ),
        const Shadow(color: Color(0x88FF4FD8), blurRadius: 12),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!logo.startsWith('https://')) return _text();
    return Image.network(
      logo,
      key: const ValueKey('game-logo-image'),
      height: size * 2.6,
      fit: BoxFit.contain,
      cacheHeight: (size * 2.6 * MediaQuery.devicePixelRatioOf(context))
          .round(),
      errorBuilder: (_, _, _) => _text(),
      frameBuilder: (_, child, frame, sync) =>
          sync || frame != null ? child : _text(),
    );
  }
}

/// A game case: store band, cover art, spine and shine, logo near the
/// bottom.
class GameCaseView extends StatelessWidget {
  const GameCaseView({
    super.key,
    required this.info,
    required this.width,
    this.showLogo = true,
  });
  final MediaInfo info;
  final double width;
  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    final h = width * 1.42;
    final (band, color) = caseBand(info.source);
    final r = BorderRadius.only(
      topLeft: Radius.circular(width * 0.04),
      bottomLeft: Radius.circular(width * 0.04),
      topRight: Radius.circular(width * 0.08),
      bottomRight: Radius.circular(width * 0.08),
    );
    return SizedBox(
      width: width,
      height: h,
      child: ClipRRect(
        borderRadius: r,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverArt(title: info.title, art: info.art, width: width),
            // Shine across the plastic.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1, -1),
                  end: Alignment(1, 1),
                  colors: [
                    Color(0x33FFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x14FFFFFF),
                  ],
                  stops: [0, 0.3, 0.7, 1],
                ),
              ),
            ),
            // Spine hinge.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: width * 0.07,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0x88000000),
                      Color(0x22FFFFFF),
                      Color(0x55000000),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: h * 0.1,
              child: Container(
                color: Color(color),
                padding: EdgeInsets.only(left: width * 0.12),
                alignment: Alignment.centerLeft,
                child: Text(
                  band,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: (width * 0.065).clamp(6, 11),
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
            if (showLogo)
              Positioned(
                left: width * 0.1,
                right: width * 0.05,
                bottom: h * 0.05,
                child: GameLogo(
                  title: info.title,
                  logo: info.logo,
                  size: width * 0.11,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A disc with the cover art printed on it and a rainbow shine.
class GameDiscView extends StatelessWidget {
  const GameDiscView({super.key, required this.info, required this.size});
  final MediaInfo info;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipOval(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.85,
            child: CoverArt(title: info.title, art: info.art, width: size),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [
                  const Color(0x55A0C8FF),
                  const Color(0x10FFFFFF),
                  const Color(0x55FF9AE8),
                  const Color(0x10FFFFFF),
                  const Color(0x55FFE48A),
                  const Color(0x10FFFFFF),
                  const Color(0x55A0C8FF),
                ],
                transform: const GradientRotation(math.pi / 5),
              ),
            ),
          ),
          Center(
            child: Container(
              width: size * 0.34,
              height: size * 0.34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xCCDDE3F0),
                border: Border.all(color: const Color(0x66FFFFFF), width: 1),
              ),
              alignment: Alignment.center,
              child: Container(
                width: size * 0.13,
                height: size * 0.13,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF1D1638),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A cartridge (big, or small for handhelds) with the cover as its label.
class GameCartView extends StatelessWidget {
  const GameCartView({super.key, required this.info, required this.width});
  final MediaInfo info;
  final double width;

  @override
  Widget build(BuildContext context) {
    final mini = info.media == GameMedia.miniCart;
    final h = width * (mini ? 1.12 : 1.08);
    return SizedBox(
      width: width,
      height: h,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(width * 0.07),
            topRight: Radius.circular(width * (mini ? 0.2 : 0.07)),
            bottomLeft: Radius.circular(width * 0.04),
            bottomRight: Radius.circular(width * 0.04),
          ),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: mini
                ? const [Color(0xFF3A3C48), Color(0xFF1F2028)]
                : const [Color(0xFF8A8E9E), Color(0xFF5D6172)],
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          width * 0.1,
          width * 0.1,
          width * 0.1,
          width * 0.2,
        ),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(width * 0.04),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CoverArt(title: info.title, art: info.art, width: width),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.all(width * 0.04),
                        child: GameLogo(
                          title: info.title,
                          logo: info.logo,
                          size: width * 0.1,
                          retro: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: width * 0.06),
            SizedBox(
              height: width * 0.07,
              child: Row(
                children: [
                  for (var i = 0; i < 8; i++)
                    Expanded(
                      child: Container(
                        margin: EdgeInsets.symmetric(horizontal: width * 0.012),
                        color: const Color(0x33000000),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A jewel case (retro disc systems) with the cover on its front.
class GameJewelView extends StatelessWidget {
  const GameJewelView({super.key, required this.info, required this.width});
  final MediaInfo info;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: width * 0.9,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(width * 0.03),
      child: Stack(
        fit: StackFit.expand,
        children: [
          CoverArt(title: info.title, art: info.art, width: width),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: width * 0.1,
            child: const ColoredBox(color: Color(0xAA222230)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1, -1),
                end: Alignment(0.2, 0.2),
                colors: [Color(0x44FFFFFF), Color(0x00FFFFFF)],
              ),
            ),
          ),
          Positioned(
            left: width * 0.14,
            right: width * 0.04,
            bottom: width * 0.05,
            child: GameLogo(
              title: info.title,
              logo: info.logo,
              size: width * 0.1,
              retro: true,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The right piece of media for [info] at [width].
class GameMediaPiece extends StatelessWidget {
  const GameMediaPiece({super.key, required this.info, required this.width});
  final MediaInfo info;
  final double width;

  @override
  Widget build(BuildContext context) => switch (info.media) {
    GameMedia.gameCase => GameCaseView(info: info, width: width),
    GameMedia.cart ||
    GameMedia.miniCart => GameCartView(info: info, width: width),
    GameMedia.disc => GameJewelView(info: info, width: width),
  };
}
