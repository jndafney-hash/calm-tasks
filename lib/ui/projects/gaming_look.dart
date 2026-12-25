import 'dart:io' show Platform;
import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'glow_icons.dart';

import '../../data/task_store.dart';
import 'gaming_widgets.dart';

/// The Gaming page's two looks (build 282): Emulation is retro (pixel
/// font, 16-bit colors, chunky borders with hard shadows, CRT scanlines,
/// pixels rising in steps); Modern is a gamer HUD (cut corners, esports
/// type, neon grid, glow) in one of five color schemes you pick.
class HudPalette {
  const HudPalette(
    this.id,
    this.name,
    this.a,
    this.b,
    this.c,
    this.end,
    this.bg,
    this.panel,
    this.panel2,
    this.sub, [
    this.ink = Colors.white,
  ]);
  final String id;
  final String name;

  /// Main, second and third neon.
  final Color a, b, c;

  /// Where the selected tab's gradient ends.
  final Color end;
  final Color bg, panel, panel2, sub, ink;
}

/// Retro schemes (build 282). Build 286: the bubbly warm "Plum" leads.
const retroPalettes = [
  HudPalette(
    'plum',
    'Warm Plum',
    Color(0xFFFF7A59),
    Color(0xFFFFB84F),
    Color(0xFFFF4FD8),
    Color(0xFFB565F0),
    Color(0xFF321B44),
    Color(0xFF412858),
    Color(0xFF4E3266),
    Color(0xFFDCC6E4),
  ),
  HudPalette(
    'clay',
    'Rosy Clay',
    Color(0xFFFF8A6B),
    Color(0xFFFFC46B),
    Color(0xFFFF6FA8),
    Color(0xFFD07A9C),
    Color(0xFF3A2027),
    Color(0xFF4A2C33),
    Color(0xFF583840),
    Color(0xFFE6CCC8),
  ),
  HudPalette(
    'berry',
    'Berry',
    Color(0xFFFF6F91),
    Color(0xFFFFB36B),
    Color(0xFFD46BFF),
    Color(0xFFA15DE0),
    Color(0xFF2E1636),
    Color(0xFF3D2148),
    Color(0xFF4A2B57),
    Color(0xFFDAC2E2),
  ),
];

/// Background patterns, per mode.
enum LookPattern { scanlines, pixelRain, dither, grid, hex, circuit, off, dots }

const retroPatterns = [LookPattern.dots, LookPattern.off];
const hudPatterns = [LookPattern.grid, LookPattern.off];

String patternName(LookPattern p) => switch (p) {
  LookPattern.scanlines => 'Scanlines',
  LookPattern.pixelRain => 'Pixel rain',
  LookPattern.dither => 'Dither',
  LookPattern.grid => 'Neon grid',
  LookPattern.hex => 'Hex',
  LookPattern.circuit => 'Circuit',
  LookPattern.off => 'Off',
  LookPattern.dots => 'Pixel dots',
};

const hudPalettes = [
  HudPalette(
    'indigo',
    'Cool Indigo',
    Color(0xFF4FD8FF),
    Color(0xFF7C8CFF),
    Color(0xFF8CFF5A),
    Color(0xFFB565F0),
    Color(0xFF1C2150),
    Color(0xFF282F66),
    Color(0xFF333C7A),
    Color(0xFFBEC6EE),
  ),
  HudPalette(
    'teal',
    'Deep Teal',
    Color(0xFF4FFFD8),
    Color(0xFF5AB8FF),
    Color(0xFFB6FF6B),
    Color(0xFF7C8CFF),
    Color(0xFF14303A),
    Color(0xFF1E3F4A),
    Color(0xFF284C58),
    Color(0xFFBEE0E4),
  ),
  HudPalette(
    'midnight',
    'Midnight',
    Color(0xFF6BB8FF),
    Color(0xFF9C8CFF),
    Color(0xFF6BFFC8),
    Color(0xFFC07CFF),
    Color(0xFF151B33),
    Color(0xFF212944),
    Color(0xFF2C3554),
    Color(0xFFC2C8E6),
  ),
];

/// Retro colors: cartridge blue, red, green, gold, white on black.
abstract final class Retro {
  static const bg = Color(0xFF101010);
  static const panel = Color(0xFF181818);
  static const blue = Color(0xFF2038A8);
  static const red = Color(0xFFE83860);
  static const green = Color(0xFF58D858);
  static const gold = Color(0xFFF8D030);
  static const white = Color(0xFFF8F8F8);
  static const sub = Color(0xFFA8A8A8);
  static const accents = [red, green, gold, Color(0xFF5878F8)];
}

const hudPref = 'gaming.hud';
const retroPref = 'gaming.retro';

HudPalette hudPaletteOf(TaskStore store) => paletteOf(store, retro: false);

HudPalette paletteOf(TaskStore store, {required bool retro}) {
  final list = retro ? retroPalettes : hudPalettes;
  final id = store.pref(retro ? retroPref : hudPref);
  return list.firstWhere((p) => p.id == id, orElse: () => list.first);
}

Future<void> setPalette(TaskStore store, String id, {required bool retro}) =>
    store.setPref(retro ? retroPref : hudPref, id);

LookPattern patternOf(TaskStore store, {required bool retro}) {
  final list = retro ? retroPatterns : hudPatterns;
  final n = store.pref(retro ? 'gaming.retroPat' : 'gaming.hudPat');
  return list.firstWhere((p) => p.name == n, orElse: () => list.first);
}

Future<void> setPattern(
  TaskStore store,
  LookPattern p, {
  required bool retro,
}) => store.setPref(retro ? 'gaming.retroPat' : 'gaming.hudPat', p.name);

/// Which look a Gaming list is in.
class GamingLook extends InheritedWidget {
  const GamingLook({
    super.key,
    required this.retro,
    required this.hud,
    this.pattern = LookPattern.off,
    required super.child,
  });

  factory GamingLook.forList(TaskStore store, int listId, Widget child) =>
      GamingLook.forEra(store, retro: !modernMode(store, listId), child);

  /// Build 298: a device page follows the device's own Retro/Modern.
  factory GamingLook.forEra(
    TaskStore store,
    Widget child, {
    required bool retro,
  }) {
    return GamingLook(
      retro: retro,
      hud: paletteOf(store, retro: retro),
      pattern: patternOf(store, retro: retro),
      child: child,
    );
  }

  final bool retro;

  /// This mode's color scheme (retro or HUD).
  final HudPalette hud;
  final LookPattern pattern;

  @override
  bool updateShouldNotify(GamingLook old) =>
      old.retro != retro || old.hud.id != hud.id || old.pattern != pattern;

  static GamingLook? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GamingLook>();

  Color get bg => hud.bg;
  Color get panel => hud.panel;
  Color get panel2 => hud.panel2;
  Color get a => hud.a;
  Color get b => hud.b;
  Color get c => hud.c;
  Color get ink => hud.ink;
  Color get sub => hud.sub;

  /// Build 286: Retro headings in the pixel font, Modern in the app's
  /// own round font; corners a little squarer in Retro.
  String? get titleFont => retro ? 'PressStart2P' : null;
  double get radius => retro ? 10 : 24;

  /// Retro moves in chunky steps like old sprites; Modern glides.
  Curve get curve => retro ? const StepCurve(6) : Curves.easeOutBack;

  /// Color for the [i]th item (cards, rows).
  Color accent(int i) => (retro
      ? [hud.a, hud.b, hud.c, hud.end]
      : [hud.a, hud.b, hud.c])[i % (retro ? 4 : 3)];

  TextStyle title({double? size, Color? color}) => TextStyle(
    fontFamily: titleFont,
    fontSize: size ?? (retro ? 10 : 16),
    fontWeight: FontWeight.w800,
    letterSpacing: retro ? 0.5 : 0,
    height: retro ? 1.5 : 1.2,
    color: color ?? hud.ink,
  );

  /// Readable text on [bg].
  Color _on(Color bg) =>
      bg.computeLuminance() > 0.35 ? const Color(0xFF0B0B12) : Colors.white;

  /// A dark theme in this look's colors, for everything inside the page.
  ThemeData theme(ThemeData base) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: a,
          brightness: Brightness.dark,
        ).copyWith(
          primary: a,
          onPrimary: _on(a),
          secondary: b,
          tertiary: c,
          surface: bg,
          onSurface: ink,
          onSurfaceVariant: sub,
          outline: sub,
          surfaceContainerLowest: bg,
          surfaceContainerLow: panel,
          surfaceContainer: panel,
          surfaceContainerHigh: panel2,
          surfaceContainerHighest: panel2,
          primaryContainer: a.withValues(alpha: 0.25),
          onPrimaryContainer: ink,
          secondaryContainer: b.withValues(alpha: 0.25),
          onSecondaryContainer: ink,
        );
    const square = StadiumBorder();
    return base.copyWith(
      colorScheme: scheme,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconTheme: IconThemeData(color: ink),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: panel2,
        selectedColor: a.withValues(alpha: 0.35),
        labelStyle: TextStyle(color: ink),
        side: BorderSide(color: sub.withValues(alpha: 0.4)),
        shape: square,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(square),
          side: WidgetStatePropertyAll(
            BorderSide(color: hud.panel2, width: 1.5),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? a : panel,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? _on(a) : sub,
          ),
          textStyle: WidgetStatePropertyAll(
            title(size: retro ? 9 : 15, color: null),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c,
          foregroundColor: _on(c),
          shape: square,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: b),
      ),
      dividerColor: sub.withValues(alpha: 0.25),
      listTileTheme: ListTileThemeData(
        textColor: ink,
        iconColor: c,
        subtitleTextStyle: TextStyle(color: sub, fontSize: 13.5),
      ),
      // Build 318: sheets and dialogs on Gaming pages are dark too (they
      // kept the app's light color under the look's white words).
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: Color.alphaBlend(panel2, bg),
        modalBackgroundColor: Color.alphaBlend(panel2, bg),
        dragHandleColor: sub.withValues(alpha: 0.6),
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: Color.alphaBlend(panel2, bg),
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: TextStyle(color: sub, fontSize: 15),
      ),
    );
  }
}

/// The page backdrop: dark ground with the look's moving decor (scanlines
/// and stepping pixels, or a scrolling neon grid with a glow), and a quick
/// wipe in the new look's colors when you switch modes. Motion runs ~30 s
/// after opening or switching, then rests; off with reduce motion.
/// [screen] (build 290): fills the whole screen, no rounded edge.
enum BackdropPart { whole, top, bottom, screen }

class GamingBackdrop extends StatefulWidget {
  const GamingBackdrop({
    super.key,
    required this.child,
    this.part = BackdropPart.whole,
    this.still = false,
  });
  final Widget child;

  /// Pinned top and scrolling rest join into one rounded panel.
  final BackdropPart part;

  /// A measuring copy: no motion.
  final bool still;

  @override
  State<GamingBackdrop> createState() => _GamingBackdropState();
}

class _GamingBackdropState extends State<GamingBackdrop>
    with TickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  late final _wipe = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
    value: 1,
  );
  Timer? _rest;
  bool? _retro;
  String? _hud;
  LookPattern? _pat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final look = GamingLook.of(context);
    if (look == null) return;
    final changed =
        _retro != null &&
        (_retro != look.retro || _hud != look.hud.id || _pat != look.pattern);
    _retro = look.retro;
    _hud = look.hud.id;
    _pat = look.pattern;
    final still = widget.still || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _loop.stop();
      return;
    }
    if (changed) _wipe.forward(from: 0);
    if (!_loop.isAnimating) _loop.repeat();
    _rest?.cancel();
    // Build 357: keeps moving; only tests rest (so they settle).
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _rest = Timer(const Duration(seconds: 30), () {
        if (mounted) _loop.stop();
      });
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _loop.dispose();
    _wipe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context)!;
    final r = Radius.circular(look.retro ? 6 : 22);
    final radius = switch (widget.part) {
      BackdropPart.whole => BorderRadius.all(r),
      BackdropPart.top => BorderRadius.vertical(top: r),
      BackdropPart.bottom => BorderRadius.vertical(bottom: r),
      BackdropPart.screen => BorderRadius.zero,
    };
    return AnimatedContainer(
      key: ValueKey('gaming-backdrop-${widget.part.name}'),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: look.bg, borderRadius: radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _loop,
                  builder: (_, _) => CustomPaint(
                    painter: _Decor(look.pattern, look.hud, _loop.value),
                  ),
                ),
              ),
            ),
          ),
          Theme(
            data: look.theme(Theme.of(context)),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: look.ink),
              child: widget.child,
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _wipe,
                builder: (_, _) {
                  if (_wipe.value >= 1) return const SizedBox.shrink();
                  // Build 288: a soft pass, not a full color cover.
                  // Retro: a band of pixel stripes stepping down;
                  // Modern: a light sweep gliding across.
                  if (look.retro) {
                    final t = const StepCurve(8).transform(_wipe.value);
                    return FractionalTranslation(
                      translation: Offset(0, -1 + 2 * t),
                      child: CustomPaint(
                        key: const ValueKey('gaming-wipe'),
                        painter: _Stripes(look.hud.b.withValues(alpha: 0.22)),
                        child: const SizedBox.expand(),
                      ),
                    );
                  }
                  final t = Curves.easeInOut.transform(_wipe.value);
                  return FractionalTranslation(
                    translation: Offset(-1.2 + 2.4 * t, 0),
                    child: DecoratedBox(
                      key: const ValueKey('gaming-wipe'),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.14),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  _Stripes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 4), p);
    }
  }

  @override
  bool shouldRepaint(_Stripes old) => old.color != color;
}

class _Decor extends CustomPainter {
  _Decor(this.pattern, this.pal, this.t);
  final LookPattern pattern;
  final HudPalette pal;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    switch (pattern) {
      case LookPattern.off:
        return;
      case LookPattern.dots:
        final p = Paint()..color = pal.b.withValues(alpha: 0.16);
        final off = ((t * 10).floor() % 10).toDouble();
        for (var y = off - 10; y < h; y += 10) {
          for (var x = 4.0; x < w; x += 10) {
            canvas.drawRect(Rect.fromLTWH(x, y, 2.5, 2.5), p);
          }
        }
      case LookPattern.scanlines:
        final p = Paint()..color = Colors.black.withValues(alpha: 0.24);
        final off = (t * 16) % 4;
        for (var y = off - 4; y < h; y += 4) {
          canvas.drawRect(Rect.fromLTWH(0, y, w, 2), p);
        }
      case LookPattern.pixelRain:
        final cols = [pal.a, pal.b, pal.c];
        for (var i = 0; i < 9; i++) {
          final x = ((i * 0.37 + 0.05) % 1) * w;
          final f = (((t + i / 9) % 1) * 14).floor() / 14;
          canvas.drawRect(
            Rect.fromLTWH(x, h * (0.95 - f * 0.8), 7, 7),
            Paint()..color = cols[i % 3].withValues(alpha: 0.75 * (1 - f)),
          );
        }
      case LookPattern.dither:
        final p = Paint()..color = pal.b.withValues(alpha: 0.16);
        final off = (t * 12).floor() % 2 * 3.0;
        for (var y = 0.0; y < h; y += 6) {
          for (var x = (y / 6).floor().isEven ? off : 3 - off; x < w; x += 6) {
            canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), p);
          }
        }
      case LookPattern.grid || LookPattern.circuit || LookPattern.hex:
        _glow(canvas, size);
        final g = Paint()
          ..color = pal.b.withValues(alpha: 0.11)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;
        if (pattern == LookPattern.grid) {
          const step = 26.0;
          for (var y = t * step - step; y < h; y += step) {
            canvas.drawLine(Offset(0, y), Offset(w, y), g);
          }
          for (var x = 0.0; x < w; x += step) {
            canvas.drawLine(Offset(x, 0), Offset(x, h), g);
          }
        } else if (pattern == LookPattern.hex) {
          const r = 14.0;
          final dy = r * 1.5, dx = r * math.sqrt(3);
          var row = 0;
          for (var y = t * dy * 2 - dy * 2; y < h + r; y += dy, row++) {
            for (var x = row.isEven ? 0.0 : dx / 2; x < w + r; x += dx) {
              final path = Path();
              for (var k = 0; k < 6; k++) {
                final an = math.pi / 3 * k + math.pi / 6;
                final pt = Offset(x + r * math.cos(an), y + r * math.sin(an));
                k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
              }
              canvas.drawPath(path..close(), g);
            }
          }
        } else {
          // Circuit traces with a dot running along them.
          final dot = Paint()..color = pal.a.withValues(alpha: 0.7);
          for (var i = 0; i < 7; i++) {
            final y = h * (0.08 + i * 0.14);
            final x1 = w * ((i * 0.29) % 0.5);
            final x2 = x1 + w * 0.35;
            final path = Path()
              ..moveTo(x1, y)
              ..lineTo(x2, y)
              ..lineTo(x2 + 18, y + 18)
              ..lineTo(w, y + 18);
            canvas.drawPath(path, g);
            canvas.drawCircle(Offset(x1, y), 2.5, g);
            final f = (t + i / 7) % 1;
            canvas.drawCircle(Offset(x1 + (x2 - x1) * f, y), 2, dot);
          }
        }
    }
  }

  void _glow(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.12, 30);
    canvas.drawCircle(
      c,
      180,
      Paint()
        ..shader = RadialGradient(
          colors: [pal.a.withValues(alpha: 0.3), pal.a.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: 180)),
    );
  }

  @override
  bool shouldRepaint(_Decor o) =>
      o.t != t || o.pattern != pattern || o.pal.id != pal.id;
}

/// Gaming looks (build 282): Retro and Modern each have their own color
/// scheme and background pattern, with a live preview. Opens on [retro].
Future<void> pickHudPalette(BuildContext context, TaskStore store) =>
    showGamingLooks(context, store, retro: false);

Future<void> showGamingLooks(
  BuildContext context,
  TaskStore store, {
  required bool retro,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => GamingLooksScreen(store: store, startRetro: retro),
  ),
);

class GamingLooksScreen extends StatefulWidget {
  const GamingLooksScreen({
    super.key,
    required this.store,
    required this.startRetro,
  });
  final TaskStore store;
  final bool startRetro;

  @override
  State<GamingLooksScreen> createState() => _GamingLooksScreenState();
}

class _GamingLooksScreenState extends State<GamingLooksScreen> {
  late bool _retro = widget.startRetro;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final pal = paletteOf(store, retro: _retro);
      final pat = patternOf(store, retro: _retro);
      final look = GamingLook(
        retro: _retro,
        hud: pal,
        pattern: pat,
        child: const SizedBox(),
      );
      return Scaffold(
        key: const ValueKey('gaming-looks'),
        appBar: AppBar(title: const Text('Gaming looks')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            SegmentedButton<bool>(
              key: const ValueKey('looks-mode'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: true,
                  icon: GlowIcon(
                    GlowGlyph.joystick,
                    size: 18,
                    color: Color(0xFFFF7A59),
                  ),
                  label: Text('Retro'),
                ),
                ButtonSegment(
                  value: false,
                  icon: GlowIcon(GlowGlyph.controller, size: 18),
                  label: Text('Modern'),
                ),
              ],
              selected: {_retro},
              onSelectionChanged: (s) => setState(() => _retro = s.first),
            ),
            const SizedBox(height: 12),
            GamingLook(
              retro: _retro,
              hud: pal,
              pattern: pat,
              child: GamingBackdrop(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: _Preview(retro: _retro),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Live preview: how your Gaming page looks on the '
              '${_retro ? 'Retro' : 'Modern'} tab',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(height: 14),
            const _Label('COLOR SCHEME'),
            _Grid(
              children: [
                for (final p in _retro ? retroPalettes : hudPalettes)
                  _Option(
                    key: ValueKey('look-pal-${p.id}'),
                    selected: p.id == pal.id,
                    label: p.name,
                    onTap: () => setPalette(store, p.id, retro: _retro),
                    swatch: Container(
                      height: 34,
                      decoration: BoxDecoration(
                        color: p.bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final col in [p.a, p.b, p.c])
                            Container(
                              width: 16,
                              height: 16,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              color: col,
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const _Label('BACKGROUND PATTERN'),
            _Grid(
              children: [
                for (final q in _retro ? retroPatterns : hudPatterns)
                  _Option(
                    key: ValueKey('look-pat-${q.name}'),
                    selected: q == pat,
                    label: patternName(q),
                    onTap: () => setPattern(store, q, retro: _retro),
                    swatch: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        height: 34,
                        child: ColoredBox(
                          color: pal.bg,
                          child: CustomPaint(painter: _Decor(q, pal, 0.3)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Patterns move for about 30 seconds, then rest. Each mode '
              'remembers its own picks. ${look.retro ? '' : ''}',
              style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Preview extends StatelessWidget {
  const _Preview({required this.retro});
  final bool retro;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context)!;
    Widget chip(String t, Color c) => Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      color: c,
      child: Text(
        t,
        style: look.title(
          size: retro ? 8 : 13,
          color: look.c.computeLuminance() > 0.35 && c == look.c
              ? const Color(0xFF0B0B12)
              : (c.computeLuminance() > 0.35
                    ? const Color(0xFF0B0B12)
                    : Colors.white),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NOW PLAYING',
          style: look.title(size: retro ? 8 : 12, color: look.a),
        ),
        const SizedBox(height: 6),
        Text(
          retro ? 'CHRONO TRIGGER' : 'ELDEN RING',
          style: look.title(size: retro ? 13 : 24, color: look.ink),
        ),
        const SizedBox(height: 10),
        Transform(
          transform: retro
              ? Matrix4.identity()
              : (Matrix4.identity()..setEntry(0, 1, -0.35)),
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: retro
                  ? Colors.black
                  : Colors.white.withValues(alpha: 0.12),
              border: retro ? Border.all(color: look.ink, width: 2) : null,
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.66,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [look.b, look.a]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            chip(retro ? 'SNES' : 'LV 87', look.a),
            chip(retro ? '12H' : '48 H', look.b),
            chip(retro ? 'BRICK' : 'STEAM', look.c),
          ],
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _Grid extends StatelessWidget {
  const _Grid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final w = (box.maxWidth - 8) / 2;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final c in children) SizedBox(width: w, child: c)],
      );
    },
  );
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.selected,
    required this.label,
    required this.onTap,
    required this.swatch,
  });
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget swatch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : Colors.transparent,
          width: 3,
        ),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              swatch,
              const SizedBox(height: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small helper for a cut-corner (HUD) or square (retro) shape.
ShapeBorder lookShape(GamingLook look, {Color? side, double width = 2}) {
  final s = side == null
      ? BorderSide.none
      : BorderSide(color: side, width: width);
  return RoundedRectangleBorder(
    side: s,
    borderRadius: BorderRadius.circular(look.radius),
  );
}

/// [steps] equal jumps: Retro's 8-bit motion.
class StepCurve extends Curve {
  const StepCurve(this.steps);
  final int steps;

  @override
  double transformInternal(double t) =>
      t >= 1 ? 1 : (t * steps).floor() / steps;
}

/// Angle in radians for the HUD's slanted touches.
const hudSkew = -math.pi / 18;
