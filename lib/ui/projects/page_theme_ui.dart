import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';

/// The theme [listId]'s page wears: its own choice, else its name, else
/// its hobby's (so a hobby's projects all match). null = plain.
PageTheme? pageThemeOf(TaskStore store, int listId) {
  final path = store.index.listPath(listId).reversed.toList();
  for (final l in path) {
    final own = store.pref('theme.${l.id}');
    if (own == 'none') return null;
    final picked = pageThemeById(own);
    if (picked != null) return _clayMode(store, l.id, picked);
    final named = themeForName(l.name, pottery: potteryMode(store, l.id));
    if (named != null) return named;
  }
  return null;
}

PageTheme _clayMode(TaskStore store, int id, PageTheme t) =>
    t.motif == PageMotif.clay && potteryMode(store, id)
    ? pageThemeById('pottery')!
    : t;

/// Clay pages: Molding (polymer, default) or Pottery (build 239).
bool potteryMode(TaskStore store, int listId) =>
    store.pref('clay.mode.$listId') == 'pottery';

/// A themed header: the gradient and its motif play for about 30 s when
/// the page opens, then rest (battery). Reduced motion: no animation.
class ThemedHeader extends StatefulWidget {
  const ThemedHeader({
    super.key,
    required this.theme,
    required this.child,
    this.onPage = false,
  });
  final PageTheme theme;
  final Widget child;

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
        child: child,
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
      final p = Paint()
        ..shader = RadialGradient(
          center: Alignment(-0.4 + 0.1 * math.sin(roll), -0.4),
          colors: [Colors.white.withValues(alpha: 0.9), colors[i]],
          stops: const [0, 0.55],
        ).createShader(Rect.fromCircle(center: Offset(x, y), radius: r));
      c.drawCircle(Offset(x, y), r, p);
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
