import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'vibe_hobby.dart' show CodeBackdrop;
import '../../core/vibe_palette.dart';
import 'vibe_look.dart' show vibeThemeId, vibeStyleNamed;

/// The theme [listId]'s page wears: its own choice, else its name, else
/// its hobby's (so a hobby's projects all match). null = plain.
PageTheme? pageThemeOf(TaskStore store, int listId) {
  final path = store.index.listPath(listId).reversed.toList();
  for (final l in path) {
    final own = store.pref('theme.${l.id}');
    if (own == 'none') return null;
    final picked = pageThemeById(own);
    if (picked != null) {
      return _gameMode(store, l.id, _clayMode(store, l.id, picked));
    }
    final named = themeForName(l.name, pottery: potteryMode(store, l.id));
    if (named != null) {
      // Build 310: coding pages wear their Vibe look (Terminal by default).
      if (named.id == 'code') {
        final base = pageThemeById(
          vibeThemeId(vibeStyleNamed(store.pref('vibe.style.${l.id}'))),
        )!;
        // Build 344: a picked theme repaints every coding page.
        final p = decodePalette(store.pref(vibePaletteKey(l.id)));
        if (p == null) return base;
        return PageTheme(
          base.id,
          base.label,
          base.motif,
          top: p.top,
          bottom: p.bottom,
          ink: base.id == 'ide' ? p.text : p.ink,
          accent: p.ink,
          accent2: p.ink2,
          blurb: p.blurb,
        );
      }
      return _gameMode(store, l.id, named);
    }
  }
  return null;
}

PageTheme _gameMode(TaskStore store, int id, PageTheme t) =>
    t.id == 'pixels' || t.id.startsWith('pixels-')
    ? pageThemeById(
        store.pref('gaming.mode.$id') == 'modern'
            ? 'pixels-cool'
            : 'pixels-warm',
      )!
    : t;

PageTheme _clayMode(TaskStore store, int id, PageTheme t) =>
    t.motif == PageMotif.clay && potteryMode(store, id)
    ? pageThemeById('pottery')!
    : t;

/// Clay pages: Molding (polymer, default) or Pottery (build 239).
/// Build 383: Pottery is hidden for now (user: "I want to do pottery but
/// I don't right now so it's in the way"); the saved choice and pottery
/// pieces are kept for when it comes back.
const potteryShown = false;
bool potteryMode(TaskStore store, int listId) =>
    potteryShown && store.pref('clay.mode.$listId') == 'pottery';

/// A themed header: the gradient and its motif play for about 30 s when
/// the page opens, then rest (battery). Reduced motion: no animation.
class ThemedHeader extends StatefulWidget {
  const ThemedHeader({
    super.key,
    required this.theme,
    required this.child,
    this.onPage = false,
    this.loop = false,
  });
  final PageTheme theme;
  final Widget child;

  /// Build 323: keeps playing (Today's hobby cards) instead of resting
  /// after 30 s. Stops by itself when Today isn't on screen or the app
  /// is in the background.
  final bool loop;

  /// The whole page wears the theme (build 247): no box of its own, the
  /// motif plays over the page's gradient.
  final bool onPage;

  @override
  State<ThemedHeader> createState() => _ThemedHeaderState();
}

class _ThemedHeaderState extends State<ThemedHeader>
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
    } else if (!_c.isAnimating &&
        !Platform.environment.containsKey('FLUTTER_TEST')) {
      // Build 357: page headers keep moving (not only the Today card's).
      _c.repeat();
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(ThemedHeader old) {
    super.didUpdateWidget(old);
    // A new theme plays again.
    if (old.theme.id != widget.theme.id &&
        !MediaQuery.disableAnimationsOf(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final ink = Color(t.ink);
    final dark =
        ThemeData.estimateBrightnessForColor(Color(t.bottom)) ==
        Brightness.dark;
    return Container(
      key: ValueKey('page-theme-${t.id}'),
      margin: widget.onPage
          ? const EdgeInsets.only(bottom: 6)
          : const EdgeInsets.fromLTRB(12, 0, 12, 10),
      decoration: widget.onPage
          ? const BoxDecoration()
          : BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(t.top), Color(t.bottom)],
              ),
            ),
      clipBehavior: widget.onPage ? Clip.hardEdge : Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _MotifPainter(t.motif, _c, ink)),
            ),
          ),
          // Keeps the words readable: the motif lives on the right.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(t.top).withValues(alpha: 0.9),
                    Color(t.top).withValues(alpha: 0.55),
                    Color(t.top).withValues(alpha: 0),
                  ],
                  stops: const [0, 0.45, 0.7],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 16),
            child: Theme(
              data: Theme.of(context).copyWith(
                textTheme: Theme.of(context).textTheme
                    .apply(bodyColor: ink, displayColor: ink),
                colorScheme: Theme.of(context).colorScheme.copyWith(
                  onSurface: ink,
                  onSurfaceVariant: ink.withValues(alpha: 0.75),
                  primary: dark ? ink : Theme.of(context).colorScheme.primary,
                ),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The whole project page in its theme (build 247): the theme's
/// gradient behind everything, cards see-through and tinted, words in
/// the theme's ink. Wrap the page's Scaffold; it gets a clear background.
/// What drifts behind a themed page; empty = code typing in.
const _backdropGlyphs = <PageMotif, List<String>>{
  PageMotif.code: [],
  PageMotif.pixels: ['👾', '🎮', '★', '◆', '🕹️', '▲'],
  PageMotif.clay: ['🏺', '🧸', '●', '✦', '🎨'],
  PageMotif.wheel: ['🏺', '☕', '🥣', '●', '🔥'],
  PageMotif.printer: ['🧩', '▤', '⚙️', '◼', '🧵'],
  PageMotif.terrarium: ['🌿', '🍃', '💧', '🍄', '🌱'],
};

class ThemedPage extends StatelessWidget {
  const ThemedPage({super.key, required this.theme, required this.child});
  final PageTheme? theme;
  final Widget child;

  /// The colors a themed page uses (cached per theme and brightness).
  static final _schemes = <String, ColorScheme>{};

  static ColorScheme schemeFor(PageTheme t) {
    final dark =
        ThemeData.estimateBrightnessForColor(Color(t.top)) == Brightness.dark;
    return _schemes.putIfAbsent(t.id, () {
      final ink = Color(t.ink);
      final base = ColorScheme.fromSeed(
        seedColor: Color(t.bottom),
        brightness: dark ? Brightness.dark : Brightness.light,
      );
      Color glass(double a) =>
          Color.lerp(base.surface, Color(t.top), 0.35)!.withValues(alpha: a);
      return base.copyWith(
        surface: glass(0.0),
        onSurface: ink,
        onSurfaceVariant: ink.withValues(alpha: 0.72),
        surfaceContainerLowest: glass(0.45),
        surfaceContainerLow: glass(0.55),
        surfaceContainer: glass(0.62),
        surfaceContainerHigh: glass(0.7),
        surfaceContainerHighest: glass(0.78),
        outlineVariant: ink.withValues(alpha: 0.18),
        primary: t.accent == null ? null : Color(t.accent!),
        onPrimary: t.accent == null ? null : const Color(0xFF0B0B12),
        primaryContainer: t.accent == null
            ? null
            : Color(t.accent!).withValues(alpha: 0.22),
        onPrimaryContainer: t.accent == null ? null : ink,
        secondary: t.accent2 == null ? null : Color(t.accent2!),
        onSecondary: t.accent2 == null ? null : const Color(0xFF0B0B12),
        secondaryContainer: t.accent2 == null
            ? null
            : Color(t.accent2!).withValues(alpha: 0.22),
        onSecondaryContainer: t.accent2 == null ? null : ink,
        tertiary: t.accent2 == null ? null : Color(t.accent2!),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = theme;
    if (t == null) return child;
    final scheme = schemeFor(t);
    final base = Theme.of(context);
    final soft = scheme.brightness == Brightness.dark ? 0.0 : 0.25;
    // Build 273: sheets, dialogs and menus get a solid color that suits the
    // page's ink (they were light under pale ink on dark pages).
    final solid = scheme.brightness == Brightness.dark
        ? Color.lerp(Color(t.top), Colors.black, 0.35)!
        : Color.lerp(Colors.white, Color(t.top), 0.12)!;
    return DecoratedBox(
      key: ValueKey('themed-page-${t.id}'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          // The top stays the header's color so there's no seam.
          colors: [
            Color(t.top),
            Color(t.top),
            Color.lerp(Color(t.bottom), Colors.white, soft)!,
            Color.lerp(Color(t.top), Color(t.bottom), 0.5)!,
          ],
          stops: const [0, 0.2, 0.6, 1],
        ),
      ),
      child: Theme(
        data: base.copyWith(
          colorScheme: scheme,
          scaffoldBackgroundColor: Colors.transparent,
          canvasColor: Colors.transparent,
          textTheme: base.textTheme.apply(
            bodyColor: scheme.onSurface,
            displayColor: scheme.onSurface,
          ),
          iconTheme: base.iconTheme.copyWith(color: scheme.onSurface),
          bottomSheetTheme: base.bottomSheetTheme.copyWith(
            backgroundColor: solid,
            modalBackgroundColor: solid,
            surfaceTintColor: Colors.transparent,
          ),
          dialogTheme: base.dialogTheme.copyWith(
            backgroundColor: solid,
            surfaceTintColor: Colors.transparent,
          ),
          popupMenuTheme: base.popupMenuTheme.copyWith(color: solid),
          inputDecorationTheme: base.inputDecorationTheme.copyWith(
            fillColor: scheme.onSurface.withValues(alpha: 0.08),
          ),
          cardTheme: base.cardTheme.copyWith(
            color: scheme.surfaceContainerLow,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          appBarTheme: base.appBarTheme.copyWith(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: scheme.onSurface,
            iconTheme: IconThemeData(color: scheme.onSurface),
            actionsIconTheme: IconThemeData(color: scheme.onSurface),
          ),
        ),
        // Build 263: code pages get code typing in behind everything.
        // Hobby pages get their own things drifting behind (build 263).
        child: switch (_backdropGlyphs[t.motif]) {
          final g? => Stack(
            children: [
              Positioned.fill(
                child: CodeBackdrop(
                  ink: Color(t.ink),
                  glyphs: g.isEmpty ? null : g,
                ),
              ),
              child,
            ],
          ),
          null => child,
        },
      ),
    );
  }
}

/// The motifs, all drawn (no images): light on the CPU, and the
/// controller stops after 30 s so nothing repaints after that.
class _MotifPainter extends CustomPainter {
  _MotifPainter(this.motif, this.a, this.ink) : super(repaint: a);
  final PageMotif motif;
  final Animation<double> a;
  final Color ink;

  /// Seconds into the 30 s show.
  double get s => a.value * 30;

  @override
  void paint(Canvas canvas, Size size) {
    switch (motif) {
      case PageMotif.code:
        _code(canvas, size);
      case PageMotif.clay:
        _clay(canvas, size);
      case PageMotif.wheel:
        _wheel(canvas, size);
      case PageMotif.yarn:
        _yarn(canvas, size);
      case PageMotif.pixels:
        _pixels(canvas, size);
      case PageMotif.leaves:
        _leaves(canvas, size);
      case PageMotif.stars:
        _stars(canvas, size);
      case PageMotif.printer:
        _printer(canvas, size);
      case PageMotif.terrarium:
        _terrarium(canvas, size);
    }
  }

  static const _lines = [
    'final today = calm.tasks();',
    'if (done) celebrate();',
    'build(context) => Card(',
    '  child: Text("ship it"),',
    'await claude.ask(idea);',
    '// TODO: something fun',
    'git push origin main',
    'flutter test ✓',
    'const vibe = 0xFFB9F6CA;',
    'return happy ? ✨ : ☕;',
  ];

  late final List<TextPainter> _codeLines = [
    for (var i = 0; i < 14; i++)
      TextPainter(
        text: TextSpan(
          text: _lines[i % _lines.length],
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            color: ink.withValues(alpha: 0.14 + (i % 3) * 0.04),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  void _code(Canvas c, Size z) {
    const lh = 17.0;
    final drift = s * 8; // px per second, upward
    for (var i = 0; i < 14; i++) {
      final y = z.height - ((i * lh + drift) % (lh * 14));
      _codeLines[i].paint(c, Offset(z.width * 0.55 + (i % 4) * 8, y));
    }
    // A blinking cursor (rests visible).
    final on = a.value >= 1 || (s * 2).floor().isEven;
    if (on) {
      c.drawRect(
        Rect.fromLTWH(z.width - 26, 14, 8, 14),
        Paint()..color = ink.withValues(alpha: 0.7),
      );
    }
  }

  void _clay(Canvas c, Size z) {
    final settle = Curves.easeOutBack.transform(
      (s / 3).clamp(0.0, 1.0).toDouble(),
    );
    const colors = [Color(0xFF7CC4B8), Color(0xFFF3B04F), Color(0xFFB07CD6)];
    for (var i = 0; i < 3; i++) {
      final r = 16.0 + i * 5;
      final x = z.width - 30 - i * 40.0 - (1 - settle) * (120 + i * 40);
      final y = z.height - 30 - r - (i == 1 ? 20 : 0);
      final roll = s * (i + 1) * 0.6;
      // Build 383: claymation squash and stretch as each ball lands.
      final land = ((s - 0.4 * i) / 1.2).clamp(0.0, 1.0).toDouble();
      final squash = 0.22 * math.sin(land * math.pi) * (1 - land * 0.4);
      final rect = Rect.fromCenter(
        center: Offset(x, y + r * squash * 0.5),
        width: 2 * r * (1 + squash),
        height: 2 * r * (1 - squash),
      );
      final p = Paint()
        ..shader = RadialGradient(
          center: Alignment(-0.4 + 0.1 * math.sin(roll), -0.4),
          colors: [Colors.white.withValues(alpha: 0.9), colors[i]],
          stops: const [0, 0.55],
        ).createShader(rect);
      c.drawOval(
        rect.shift(const Offset(2, 3)),
        Paint()..color = Colors.black.withValues(alpha: 0.18),
      );
      c.drawOval(rect, p);
      // A thumbprint, like real clay.
      c.drawArc(
        rect.deflate(r * 0.45).shift(Offset(r * 0.15, r * 0.1)),
        0.4,
        2.2,
        false,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.08)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
    // A clay snake stretches out.
    final len = 30 + 60 * ((s / 6).clamp(0.0, 1.0));
    final snake = RRect.fromLTRBR(
      z.width - 30 - len,
      z.height - 24,
      z.width - 30,
      z.height - 12,
      const Radius.circular(6),
    );
    c.drawRRect(
      snake,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFB07CD6), Color(0xFFE98FB0), Color(0xFFF3B04F)],
        ).createShader(snake.outerRect),
    );
    // The cutter stamps once around 4 s.
    final stamp = s < 4 ? 0.0 : math.sin(((s - 4) / 0.6).clamp(0, 1) * math.pi);
    final cut = Rect.fromCenter(
      center: Offset(z.width * 0.55, 30 + stamp * 14),
      width: 26,
      height: 26,
    );
    c.save();
    c.translate(cut.center.dx, cut.center.dy);
    c.rotate(0.2);
    c.translate(-cut.center.dx, -cut.center.dy);
    c.drawRRect(
      RRect.fromRectAndRadius(cut, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..color = ink.withValues(alpha: 0.5),
    );
    c.restore();
  }

  void _wheel(Canvas c, Size z) {
    final cx = z.width - 80;
    final base = z.height - 24;
    // Wheel head.
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, base), width: 130, height: 30),
      Paint()..color = const Color(0xFF8B5A44),
    );
    // The pot: grows a little as it's pulled up.
    final grow = 0.75 + 0.25 * ((s / 10).clamp(0.0, 1.0));
    final h = 62 * grow;
    final pot = Path()
      ..moveTo(cx - 26, base - 4)
      ..cubicTo(
        cx - 40,
        base - h * 0.5,
        cx - 16,
        base - h * 0.8,
        cx - 18,
        base - h,
      )
      ..lineTo(cx + 18, base - h)
      ..cubicTo(
        cx + 16,
        base - h * 0.8,
        cx + 40,
        base - h * 0.5,
        cx + 26,
        base - 4,
      )
      ..close();
    c.drawPath(
      pot,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFB0694F), Color(0xFFDDA083), Color(0xFFA9614A)],
        ).createShader(Rect.fromLTWH(cx - 40, base - h, 80, h)),
    );
    // Throwing lines spin while the wheel turns.
    final spin = s * 3;
    final p = Paint()
      ..color = Colors.white.withValues(alpha: a.value >= 1 ? 0.15 : 0.35)
      ..strokeWidth = 1.6;
    for (var i = 0; i < 4; i++) {
      final y = base - h * (0.25 + i * 0.18);
      final off = math.sin(spin + i) * 10;
      c.drawLine(Offset(cx - 14 + off, y), Offset(cx + 4 + off, y), p);
    }
  }

  void _yarn(Canvas c, Size z) {
    final center = Offset(z.width - 70, z.height - 46);
    const r = 30.0;
    c.drawCircle(center, r, Paint()..color = const Color(0xFFE98F6B));
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFC0634A);
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(s * 0.25);
    for (var i = 0; i < 5; i++) {
      c.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r - 3 - i * 4),
        i * 0.9,
        2.2,
        false,
        p,
      );
    }
    c.restore();
    // The thread unwinds across the header in a gentle wave.
    final unwind = (s / 8).clamp(0.0, 1.0);
    final thread = Path()..moveTo(center.dx - r + 4, center.dy + 10);
    final end = center.dx - r - (z.width * 0.25) * unwind;
    for (var x = center.dx - r; x > end; x -= 6) {
      thread.lineTo(x, center.dy + 12 + math.sin(x / 14 + s) * 5);
    }
    c.drawPath(thread, p..strokeWidth = 2.2);
    // A hook.
    c.drawLine(
      Offset(z.width - 30, 16),
      Offset(z.width - 70, 60),
      Paint()
        ..color = ink.withValues(alpha: 0.45)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  TextPainter? _score;

  void _pixels(Canvas c, Size z) {
    final rnd = math.Random(7);
    const cols = [Color(0xFFFF6B9A), Color(0xFF6BD5FF), Color(0xFFFFE082)];
    for (var i = 0; i < 14; i++) {
      final x = z.width * 0.4 + rnd.nextDouble() * z.width * 0.6;
      final y0 = rnd.nextDouble() * z.height;
      final y = (y0 + s * (6 + i % 4 * 3)) % z.height;
      c.drawRect(
        Rect.fromLTWH(x, y, 7, 7),
        Paint()..color = cols[i % 3].withValues(alpha: 0.55),
      );
    }
    // Build 261: a little pixel invader bobbing on the right.
    const art = [
      '..X.....X..',
      '...X...X...',
      '..XXXXXXX..',
      '.XX.XXX.XX.',
      'XXXXXXXXXXX',
      'X.XXXXXXX.X',
      'X.X.....X.X',
      '...XX.XX...',
    ];
    // Pixel stars twinkle.
    final tw = math.Random(21);
    for (var i = 0; i < 10; i++) {
      final o = Offset(
        z.width * 0.35 + tw.nextDouble() * z.width * 0.6,
        tw.nextDouble() * z.height,
      );
      final on = 0.15 + 0.85 * (0.5 + 0.5 * math.sin(s * 3.9 + i * 1.7));
      c.drawRect(
        Rect.fromCenter(center: o, width: 4, height: 4),
        Paint()..color = Colors.white.withValues(alpha: on * 0.8),
      );
    }
    // The high score ticks up while the show plays.
    final score = 1250 + (s.clamp(0, 30) * 50).round() ~/ 250 * 250;
    (_score ??= TextPainter(textDirection: TextDirection.ltr))
      ..text = TextSpan(
        text: score.toString().padLeft(6, '0'),
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.w900,
          fontSize: 11,
          color: ink.withValues(alpha: 0.85),
          letterSpacing: 1,
        ),
      )
      ..layout()
      ..paint(c, Offset(z.width - 70, z.height - 22));
    const px = 4.0;
    // Two-step bob, like an arcade sprite.
    final bob = a.value >= 1 ? 0.0 : ((s * 1.7).floor().isEven ? 0.0 : -5.0);
    final ox = z.width - 64.0;
    final oy = 18 + bob;
    final paint = Paint()..color = ink.withValues(alpha: 0.8);
    for (var r = 0; r < art.length; r++) {
      for (var k = 0; k < art[r].length; k++) {
        if (art[r][k] == 'X') {
          c.drawRect(Rect.fromLTWH(ox + k * px, oy + r * px, px, px), paint);
        }
      }
    }
  }

  /// Build 261: a nozzle sweeps side to side laying colored layers until
  /// a little cube is printed (about 20 s), then rests.
  TextPainter? _layer;

  void _printer(Canvas c, Size z) {
    const layers = 14;
    const lh = 4.0;
    const w = 56.0;
    final cx = z.width - 70;
    final base = z.height - 18;
    final t = (s / 20).clamp(0.0, 1.0);
    final done = t * layers;
    const cols = [Color(0xFFE8743B), Color(0xFF4FB3A9), Color(0xFFF2C14E)];
    // Bed.
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - w * 0.8, base, w * 1.6, 5),
        const Radius.circular(3),
      ),
      Paint()..color = ink.withValues(alpha: 0.35),
    );
    for (var i = 0; i < done.ceil() && i < layers; i++) {
      final part = (done - i).clamp(0.0, 1.0);
      final y = base - (i + 1) * lh;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - w / 2, y, w * part, lh - 0.6),
          const Radius.circular(1.5),
        ),
        Paint()..color = cols[i ~/ 5 % 3].withValues(alpha: 0.85),
      );
    }
    // Nozzle: follows the layer being printed, rests above when done.
    final i = done.floor().clamp(0, layers - 1);
    // The nozzle zips side to side (about 2.5 passes a second).
    final zip = 0.5 + 0.5 * math.sin(s * 15.7);
    final nx = t >= 1 ? cx : cx - w / 2 + w * zip;
    final layerNo = 100 + (done * 11).floor();
    (_layer ??= TextPainter(textDirection: TextDirection.ltr))
      ..text = TextSpan(
        text: t >= 1 ? 'done ✓' : 'layer $layerNo',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: ink.withValues(alpha: 0.7),
        ),
      )
      ..layout()
      ..paint(c, Offset(cx - w / 2 - 70, base - 14));
    final ny = t >= 1 ? base - layers * lh - 22 : base - (i + 1) * lh - 1;
    final p = Path()
      ..moveTo(nx - 9, ny - 14)
      ..lineTo(nx + 9, ny - 14)
      ..lineTo(nx + 3, ny - 4)
      ..lineTo(nx, ny)
      ..lineTo(nx - 3, ny - 4)
      ..close();
    c.drawPath(p, Paint()..color = ink.withValues(alpha: 0.75));
    c.drawRect(
      Rect.fromLTWH(nx - 26, ny - 20, 52, 6),
      Paint()..color = ink.withValues(alpha: 0.25),
    );
  }

  /// Build 261: a jar; a sprout grows, leaves unfold, a mushroom pops up.
  void _terrarium(Canvas c, Size z) {
    final cx = z.width - 66;
    final base = z.height - 14;
    const jw = 70.0, jh = 78.0;
    final jar = RRect.fromRectAndCorners(
      Rect.fromLTWH(cx - jw / 2, base - jh, jw, jh),
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
      bottomLeft: const Radius.circular(18),
      bottomRight: const Radius.circular(18),
    );
    c.drawRRect(jar, Paint()..color = Colors.white.withValues(alpha: 0.25));
    // Soil and moss.
    c.drawRect(
      Rect.fromLTWH(cx - jw / 2 + 4, base - 18, jw - 8, 14),
      Paint()..color = const Color(0xFF7A5536).withValues(alpha: 0.7),
    );
    c.drawRect(
      Rect.fromLTWH(cx - jw / 2 + 4, base - 22, jw - 8, 5),
      Paint()..color = const Color(0xFF6DAE5A).withValues(alpha: 0.85),
    );
    // Mist inside the glass, breathing in and out.
    final mist = 0.25 + 0.35 * (0.5 + 0.5 * math.sin(s * 2.1));
    c.drawRRect(
      jar,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.3),
          colors: [
            Colors.white.withValues(alpha: a.value >= 1 ? 0.2 : mist),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(jar.outerRect),
    );
    // Drops fall from the lid while it plays.
    if (a.value < 1) {
      for (var k = 0; k < 3; k++) {
        final f = (s * 0.7 + k * 0.33) % 1;
        final dy = base - jh + 8 + f * (jh - 34);
        c.drawOval(
          Rect.fromCenter(
            center: Offset(cx - 20 + k * 18, dy),
            width: 4,
            height: 6,
          ),
          Paint()
            ..color = const Color(0xFF9EE0FF).withValues(alpha: (1 - f) * 0.9),
        );
      }
    }
    final grow = Curves.easeOut.transform((s / 14).clamp(0.0, 1.0));
    final stem = 40 * grow;
    final sway = a.value >= 1 ? 0.0 : math.sin(s * 1.6) * 4;
    final top = Offset(cx - 8 + sway, base - 22 - stem);
    c.drawLine(
      Offset(cx - 8, base - 22),
      top,
      Paint()
        ..color = const Color(0xFF3E8E41)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    final leaf = Paint()..color = const Color(0xFF4CAF50);
    for (final (k, side) in [(0.45, -1.0), (0.75, 1.0), (1.0, -1.0)]) {
      final open = ((grow - k + 0.35) / 0.35).clamp(0.0, 1.0);
      if (open <= 0) continue;
      final at = Offset(cx - 8 + sway * k, base - 22 - stem * k);
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(side * 0.7);
      c.drawOval(
        Rect.fromCenter(
          center: Offset(side * 7 * open, 0),
          width: 14 * open,
          height: 7 * open,
        ),
        leaf,
      );
      c.restore();
    }
    // Mushroom pops up after the sprout.
    final pop = Curves.easeOutBack.transform(((s - 12) / 3).clamp(0.0, 1.0));
    if (pop > 0) {
      final m = Offset(cx + 16, base - 22);
      c.drawRect(
        Rect.fromLTWH(m.dx - 2.5, m.dy - 10 * pop, 5, 10 * pop),
        Paint()..color = const Color(0xFFF4EBDD),
      );
      c.drawArc(
        Rect.fromCenter(
          center: Offset(m.dx, m.dy - 10 * pop),
          width: 18 * pop,
          height: 14 * pop,
        ),
        math.pi,
        math.pi,
        true,
        Paint()..color = const Color(0xFFE0533D),
      );
    }
    // Glass shine.
    c.drawLine(
      Offset(cx + jw / 2 - 10, base - jh + 14),
      Offset(cx + jw / 2 - 10, base - jh + 34),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  void _leaves(Canvas c, Size z) {
    final rnd = math.Random(3);
    for (var i = 0; i < 8; i++) {
      final x0 = z.width * 0.35 + rnd.nextDouble() * z.width * 0.65;
      final y = (rnd.nextDouble() * z.height + s * (5 + i % 3 * 2)) % z.height;
      final x = x0 + math.sin(s * 0.8 + i) * 10;
      c.save();
      c.translate(x, y);
      c.rotate(math.sin(s + i) * 0.6);
      c.drawOval(
        const Rect.fromLTWH(-7, -3.5, 14, 7),
        Paint()..color = ink.withValues(alpha: 0.35),
      );
      c.restore();
    }
  }

  void _stars(Canvas c, Size z) {
    final rnd = math.Random(11);
    for (var i = 0; i < 26; i++) {
      final o = Offset(
        z.width * 0.3 + rnd.nextDouble() * z.width * 0.7,
        rnd.nextDouble() * z.height,
      );
      final tw = 0.35 + 0.35 * (1 + math.sin(s * 1.5 + i)) / 2;
      c.drawCircle(
        o,
        1 + (i % 3) * 0.6,
        Paint()..color = ink.withValues(alpha: tw),
      );
    }
  }

  @override
  bool shouldRepaint(_MotifPainter old) => old.motif != motif || old.ink != ink;
}

/// ✨ Theme ideas: every built-in theme, with a live mini preview; picking
/// one saves `theme.<listId>` (projects in a hobby follow it).
Future<void> showThemeIdeas(BuildContext context, int listId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ThemeIdeas(listId: listId),
    );

class _ThemeIdeas extends StatelessWidget {
  const _ThemeIdeas({required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = pageThemeOf(store, listId);
    final own = store.pref('theme.$listId');
    final name = store.index.list(listId)?.name ?? '';
    final suggested = themeForName(name);
    Future<void> pick(String id) async {
      await store.setPref('theme.$listId', id);
      if (context.mounted) Navigator.pop(context);
    }

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              '✨ Theme ideas',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 10),
              child: Text(
                'Plays for about 30 seconds when the page opens. '
                'Projects in a hobby wear the hobby\'s theme.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            for (final t in pageThemes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  key: ValueKey('theme-pick-${t.id}'),
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => pick(t.id),
                  child: Container(
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: now?.id == t.id
                          ? Border.all(width: 3, color: Color(t.ink))
                          : null,
                      gradient: LinearGradient(
                        colors: [Color(t.top), Color(t.bottom)],
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.id == suggested?.id
                                    ? '${t.label} · suggested'
                                    : t.label,
                                style: TextStyle(
                                  color: Color(t.ink),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                t.blurb,
                                style: TextStyle(
                                  color: Color(t.ink).withValues(alpha: 0.8),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final a in [t.accent, t.accent2])
                          if (a != null)
                            Container(
                              width: 14,
                              height: 14,
                              margin: const EdgeInsets.only(left: 6),
                              decoration: BoxDecoration(
                                color: Color(a),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(a).withValues(alpha: 0.6),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                        if (now?.id == t.id)
                          Icon(Icons.check_circle_rounded, color: Color(t.ink)),
                      ],
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                if (own != null && own.isNotEmpty)
                  TextButton(
                    key: const ValueKey('theme-auto'),
                    onPressed: () => pick(''),
                    child: const Text('Pick from the name'),
                  ),
                const Spacer(),
                TextButton(
                  key: const ValueKey('theme-none'),
                  onPressed: () => pick('none'),
                  child: const Text('No theme'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
