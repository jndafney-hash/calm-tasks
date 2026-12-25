import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../core/vibe_palette.dart';
import '../../data/task_store.dart';
import 'glow_icons.dart';

/// Build 310: Vibe Coding's looks. Terminal (the default): monospace,
/// green phosphor, paths and comments. Neon IDE: code-colored status lines
/// on deep purple. Classic: the look from before. Every feature is the
/// same in all three; only colors, fonts, words and motion change.
enum VibeStyle { terminal, ide, classic }

/// Pref `vibe.style.<hobby id>`: '' (= terminal), 'ide' or 'classic'.
VibeStyle vibeStyleNamed(String? s) => switch (s) {
  'ide' => VibeStyle.ide,
  'classic' => VibeStyle.classic,
  _ => VibeStyle.terminal,
};

/// The page theme each look wears (page_theme.dart ids).
String vibeThemeId(VibeStyle s) => switch (s) {
  VibeStyle.terminal => 'terminal',
  VibeStyle.ide => 'ide',
  VibeStyle.classic => 'code',
};

VibeStyle vibeStyleOf(TaskStore store, int hobbyId) =>
    vibeStyleNamed(store.pref('vibe.style.$hobbyId'));

/// Build 344: the hobby's theme (colors), if one is picked.
VibePalette? vibePaletteOf(TaskStore store, int hobbyId) =>
    decodePalette(store.pref(vibePaletteKey(hobbyId)));

/// The look and its theme.
VibeLook vibeLookOf(TaskStore store, int hobbyId) =>
    VibeLook(vibeStyleOf(store, hobbyId), vibePaletteOf(store, hobbyId));

String vibeStyleLabel(VibeStyle s) => switch (s) {
  VibeStyle.terminal => 'Terminal',
  VibeStyle.ide => 'Neon IDE',
  VibeStyle.classic => 'Classic',
};

/// Colors, fonts and words for one look.
class VibeLook {
  const VibeLook(this.style, [this.palette]);
  final VibeStyle style;

  /// Build 344: a theme from the 🎨 Themes sheet repaints the look.
  final VibePalette? palette;

  bool get terminal => style == VibeStyle.terminal;
  bool get ide => style == VibeStyle.ide;
  bool get classic => style == VibeStyle.classic;

  /// Monospace for everything (Terminal) or for status lines (IDE).
  static const mono = 'JetBrainsMono';
  String get bodyFont => terminal ? mono : 'Manrope';
  String get headFont => terminal ? mono : 'Manrope';
  String? get statusFont => classic ? null : mono;

  /// Build 334: long text, notes and chips stay easy to read in every
  /// look (Terminal keeps mono for titles and status lines).
  String get readFont => 'Manrope';

  Color get top => palette != null
      ? Color(palette!.top)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF0B1F17),
          VibeStyle.ide => const Color(0xFF2A1650),
          VibeStyle.classic => const Color(0xFF1E2433),
        };
  Color get bottom => palette != null
      ? Color(palette!.bottom)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF06110C),
          VibeStyle.ide => const Color(0xFF120B24),
          VibeStyle.classic => const Color(0xFF2E3A55),
        };

  /// Headings and selected things.
  Color get ink => palette != null
      ? Color(palette!.ink)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF39FF9A),
          VibeStyle.ide => const Color(0xFFFF79C6),
          VibeStyle.classic => const Color(0xFFB9F6CA),
        };

  /// Second accent (cyan in both new looks).
  Color get ink2 => palette != null
      ? Color(palette!.ink2)
      : switch (style) {
          VibeStyle.classic => const Color(0xFFB9F6CA),
          _ => const Color(0xFF8BE9FD),
        };
  Color get text => palette != null
      ? Color(palette!.text)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFFD9FBE8),
          VibeStyle.ide => const Color(0xFFF1EDFF),
          VibeStyle.classic => Colors.white,
        };
  Color get sub => palette != null
      ? Color(palette!.sub)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF7FB89A),
          VibeStyle.ide => const Color(0xFFA99BD1),
          VibeStyle.classic => const Color(0xFFAAB3C5),
        };
  Color get panel => palette != null
      ? Color(palette!.ink).withValues(alpha: 0.05)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF39FF9A).withValues(alpha: 0.05),
          VibeStyle.ide => Colors.white.withValues(alpha: 0.06),
          VibeStyle.classic => Colors.white.withValues(alpha: 0.08),
        };
  Color get border => palette != null
      ? Color(palette!.ink).withValues(alpha: 0.28)
      : switch (style) {
          VibeStyle.terminal => const Color(0xFF39FF9A).withValues(alpha: 0.28),
          VibeStyle.ide => const Color(0xFFBD93F9).withValues(alpha: 0.28),
          VibeStyle.classic => Colors.white.withValues(alpha: 0.07),
        };
  double get radius => terminal ? 14 : 18;

  /// Build 344: the Today card's pop-out panel and its tab (one color, so
  /// they read as joined).
  Color get pop => Color.alphaBlend(ink.withValues(alpha: 0.07), top);

  /// A heading: "~/vibe-coding", "const vibeCoding" or the name.
  String title(String name) {
    final words = name
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return name;
    return switch (style) {
      VibeStyle.terminal => '~/${words.join('-')}',
      VibeStyle.ide =>
        'const ${words.first}${words.skip(1).map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join()}',
      VibeStyle.classic => name,
    };
  }

  /// An app's name: kebab-case in Terminal.
  String appName(String name) => terminal
      ? name
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9]+'))
            .where((w) => w.isNotEmpty)
            .join('-')
      : name;

  /// A section title ("Needs you" → "// needs you" in Terminal).
  String section(String t) => switch (style) {
    VibeStyle.terminal => '// ${t.toLowerCase()}',
    VibeStyle.ide => t,
    VibeStyle.classic => t,
  };

  /// The summary under the heading.
  String summary({
    required int apps,
    required int building,
    required int testing,
    required int needs,
  }) => switch (style) {
    VibeStyle.terminal =>
      '// $building building · $testing to test · $needs needs you',
    VibeStyle.ide => '// $apps apps · $building building · $needs await you',
    VibeStyle.classic => '$apps apps · 🛠️ Building · 🧪 Testing',
  };

  /// A status line, in the look's own words.
  String status(VibeState? s) {
    final b = s?.build ?? 0;
    final left = s == null || s.left == Duration.zero
        ? ''
        : s.left.inMinutes >= 90
        ? '~${(s.left.inMinutes / 60).round()} h'
        : '~${math.max(1, s.left.inMinutes)} min';
    return switch ((style, s?.kind)) {
      (VibeStyle.classic, _) => _classic(s),
      (VibeStyle.terminal, VibeKind.building) =>
        '▸ building #$b${left.isEmpty ? '' : ' · $left'}',
      (VibeStyle.terminal, VibeKind.working) => '▸ claude is working…',
      (VibeStyle.terminal, VibeKind.question) => '? waiting on you',
      (VibeStyle.terminal, VibeKind.render) => '◧ render to review',
      (VibeStyle.terminal, VibeKind.ready) => '✓ build $b ready to test',
      (VibeStyle.terminal, VibeKind.failed) => '× build $b failed',
      (VibeStyle.terminal, _) => '\$ idle',
      (VibeStyle.ide, VibeKind.building) =>
        'build($b)${left.isEmpty ? '' : ' // $left'}',
      (VibeStyle.ide, VibeKind.working) => 'await claude.work()',
      (VibeStyle.ide, VibeKind.question) => 'await you() // 1 question',
      (VibeStyle.ide, VibeKind.render) => 'review(render) // ${s?.build ?? 1}',
      (VibeStyle.ide, VibeKind.ready) => "test('build $b')",
      (VibeStyle.ide, VibeKind.failed) => 'throw Failed($b)',
      (VibeStyle.ide, _) => 'idle()',
    };
  }

  static String _classic(VibeState? s) => switch (s?.kind) {
    VibeKind.question => 'waiting on you',
    VibeKind.render => renderCountText(s!.build),
    VibeKind.failed => 'build ${s!.build} failed',
    VibeKind.ready => 'build ${s!.build} ready to test',
    VibeKind.building => 'building ${s!.build}',
    VibeKind.working => 'Claude is working',
    _ => 'idle',
  };

  /// The status's color (status lines and icons).
  Color statusColor(VibeState? s) => switch (s?.kind) {
    VibeKind.question => const Color(0xFFFFB86C),
    VibeKind.render => const Color(0xFF7AB8FF),
    VibeKind.failed => const Color(0xFFFF5C6C),
    VibeKind.ready =>
      terminal ? const Color(0xFF8BE9FD) : const Color(0xFF50FA7B),
    VibeKind.building ||
    VibeKind.working => ide ? const Color(0xFF8BE9FD) : ink,
    _ => sub,
  };
}

/// The glow icon for an app's status.
GlowGlyph vibeGlyph(VibeState? s) => switch (s?.kind) {
  VibeKind.building || VibeKind.working => GlowGlyph.hammer,
  VibeKind.ready => GlowGlyph.flask,
  VibeKind.question || VibeKind.render => GlowGlyph.question,
  VibeKind.failed => GlowGlyph.failed,
  _ => GlowGlyph.rocket,
};

bool get _testing => Platform.environment.containsKey('FLUTTER_TEST');

/// A status glow icon that pulses gently while its app builds.
class VibeStatusIcon extends StatefulWidget {
  const VibeStatusIcon({
    super.key,
    required this.state,
    required this.look,
    this.size = 20,
  });
  final VibeState? state;
  final VibeLook look;
  final double size;

  @override
  State<VibeStatusIcon> createState() => _VibeStatusIconState();
}

class _VibeStatusIconState extends State<VibeStatusIcon>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool get _busy =>
      widget.state?.kind == VibeKind.building ||
      widget.state?.kind == VibeKind.working;

  void _sync() {
    if (_busy && !_testing && !MediaQuery.disableAnimationsOf(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VibeStatusIcon old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.look.statusColor(widget.state);
    final icon = GlowIcon(
      vibeGlyph(widget.state),
      key: ValueKey('vibe-status-${vibeGlyph(widget.state).name}'),
      size: widget.size,
      color: color,
      accent: color,
    );
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => Transform.scale(
        scale: 1 + 0.12 * Curves.easeInOut.transform(_c.value),
        child: Opacity(opacity: 0.75 + 0.25 * _c.value, child: child),
      ),
      child: icon,
    );
  }
}

/// A blinking block cursor (stops after a while unless [live]).
class BlinkCursor extends StatefulWidget {
  const BlinkCursor({
    super.key,
    required this.color,
    this.height = 14,
    this.live = false,
  });
  final Color color;
  final double height;

  /// A build is live: blinks for 2 min instead of 30 s.
  final bool live;

  @override
  State<BlinkCursor> createState() => _BlinkCursorState();
}

class _BlinkCursorState extends State<BlinkCursor> {
  Timer? _t;
  Timer? _stop;
  var _on = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_t != null || _testing || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _t = Timer.periodic(const Duration(milliseconds: 560), (_) {
      if (mounted) setState(() => _on = !_on);
    });
    // Battery: rests after 30 s (2 min while a build is live).
    {
      _stop = Timer(Duration(seconds: widget.live ? 120 : 30), () {
        _t?.cancel();
        if (mounted) setState(() => _on = true);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _stop?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Opacity(
    key: const ValueKey('vibe-cursor'),
    opacity: _on ? 1 : 0,
    child: Container(
      width: widget.height * 0.55,
      height: widget.height,
      margin: const EdgeInsets.only(left: 3),
      decoration: BoxDecoration(
        color: widget.color,
        boxShadow: [
          BoxShadow(color: widget.color.withValues(alpha: 0.6), blurRadius: 6),
        ],
      ),
    ),
  );
}

/// A building app's bar: blocks (Terminal) or a gradient (IDE) whose
/// stripes scroll while the build is live.
class StripeBar extends StatefulWidget {
  const StripeBar({
    super.key,
    required this.value,
    required this.look,
    required this.color,
  });
  final double value;
  final VibeLook look;
  final Color color;

  @override
  State<StripeBar> createState() => _StripeBarState();
}

class _StripeBarState extends State<StripeBar>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_testing && !MediaQuery.disableAnimationsOf(context)) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('vibe-stripe-bar'),
    height: widget.look.terminal ? 8 : 6,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(
        painter: _StripePainter(
          widget.value.clamp(0.0, 1.0),
          _c.value,
          widget.look,
          widget.color,
        ),
      ),
    ),
  );
}

class _StripePainter extends CustomPainter {
  _StripePainter(this.v, this.t, this.look, this.color);
  final double v, t;
  final VibeLook look;
  final Color color;

  @override
  void paint(Canvas canvas, Size z) {
    final r = Radius.circular(look.terminal ? 2 : z.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & z, r),
      Paint()..color = Colors.white.withValues(alpha: 0.08),
    );
    final w = z.width * v;
    if (w <= 0) return;
    final fill = Rect.fromLTWH(0, 0, w, z.height);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(fill, r));
    if (look.terminal) {
      // Blocks, like a progress bar in a shell.
      const step = 9.0;
      final p = Paint()..color = color;
      for (var x = 0.0; x < w; x += step) {
        canvas.drawRect(Rect.fromLTWH(x, 0, step - 2.5, z.height), p);
      }
      final glow = (t * (w + 40)) - 20;
      canvas.drawRect(
        Rect.fromLTWH(glow, 0, 20, z.height),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      );
    } else {
      canvas.drawRect(
        fill,
        Paint()
          ..shader = LinearGradient(colors: [look.ink, look.ink2])
              .createShader(fill),
      );
      final stripe = Paint()..color = Colors.white.withValues(alpha: 0.18);
      for (var x = -z.height * 2 + t * 16; x < w; x += 16) {
        canvas.drawPath(
          Path()
            ..moveTo(x, z.height)
            ..lineTo(x + 6, z.height)
            ..lineTo(x + 6 + z.height, 0)
            ..lineTo(x + z.height, 0)
            ..close(),
          stripe,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StripePainter o) => o.v != v || o.t != t;
}

/// Build 310: the motion behind the Vibe card and page, like Gaming's
/// backdrop. Terminal: faint code drifting up, scanlines and a slow CRT
/// glow sweep. Neon IDE: syntax-colored brackets drifting and a soft
/// purple glow. Classic: nothing extra. Plays ~30 s, then rests.
class VibeMotion extends StatefulWidget {
  const VibeMotion({super.key, required this.look, this.loop = false});
  final VibeLook look;

  /// Build 323: keeps playing (the Today card) instead of resting.
  final bool loop;

  @override
  State<VibeMotion> createState() => _VibeMotionState();
}

class _VibeMotionState extends State<VibeMotion>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_testing || MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.35;
    } else if (widget.loop && !_c.isAnimating) {
      _c.repeat();
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.look.classic) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          key: ValueKey('vibe-motion-${widget.look.style.name}'),
          painter: _MotionPainter(_c, widget.look),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _MotionPainter extends CustomPainter {
  _MotionPainter(this.a, this.look) : super(repaint: a);
  final Animation<double> a;
  final VibeLook look;

  static const _lines = [
    'git push origin main',
    'build(300) ✓',
    'flutter test',
    'await review();',
    'commit -m "wishlist"',
    'status.json → working',
    'for (final app in vibe) watch(app);',
    'release latest · sha256 ok',
    'flutter analyze ✓',
    'gh run watch',
  ];
  static const _brackets = ['{ }', '( )', '=>', '</>', '[ ]', ';'];
  final _tp = <String, TextPainter>{};

  TextPainter _text(String s, double size, Color c) => _tp.putIfAbsent(
    '$s|$size|${c.toARGB32()}',
    () {
      return TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(fontFamily: VibeLook.mono, fontSize: size, color: c),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    },
  );

  @override
  void paint(Canvas canvas, Size z) {
    final t = a.value * 30; // seconds
    final r = math.Random(11);
    canvas.clipRect(Offset.zero & z);
    if (look.terminal) {
      // Code drifting up, very faint.
      const gap = 22.0;
      final drift = (t * 6) % gap;
      for (var i = -1; i * gap < z.height + gap; i++) {
        final line = _lines[(i + 20) % _lines.length];
        final x = 8 + r.nextDouble() * z.width * 0.45;
        _text(
          line,
          10.5,
          look.ink.withValues(alpha: 0.07),
        ).paint(canvas, Offset(x, i * gap - drift + 6));
      }
      // Scanlines.
      final scan = Paint()..color = Colors.black.withValues(alpha: 0.16);
      for (var y = 0.0; y < z.height; y += 3) {
        canvas.drawRect(Rect.fromLTWH(0, y, z.width, 1), scan);
      }
      // A slow glow sweep, like a CRT.
      final sy = (t / 6 % 1) * (z.height + 160) - 80;
      final band = Rect.fromLTWH(0, sy - 60, z.width, 120);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              look.ink.withValues(alpha: 0),
              look.ink.withValues(alpha: 0.06),
              look.ink.withValues(alpha: 0),
            ],
          ).createShader(band),
      );
    } else {
      // Soft purple glow, breathing.
      final g = 0.5 + 0.5 * math.sin(t * 0.8);
      final c = Offset(z.width * 0.8, z.height * 0.15);
      canvas.drawCircle(
        c,
        z.width * 0.55,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFBD93F9).withValues(alpha: 0.10 + 0.06 * g),
              const Color(0xFFBD93F9).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: z.width * 0.55)),
      );
      // Syntax-colored brackets drifting.
      const colors = [
        Color(0xFFFF79C6),
        Color(0xFF8BE9FD),
        Color(0xFF50FA7B),
        Color(0xFFF1FA8C),
        Color(0xFFBD93F9),
      ];
      for (var i = 0; i < 12; i++) {
        final x = r.nextDouble() * z.width;
        final y0 = r.nextDouble() * z.height;
        final y = (y0 - t * (4 + i % 3 * 2)) % (z.height + 30) - 15;
        _text(
          _brackets[i % _brackets.length],
          14 + (i % 3) * 3,
          colors[i % colors.length].withValues(alpha: 0.12),
        ).paint(canvas, Offset(x, y));
      }
    }
  }

  @override
  bool shouldRepaint(_MotionPainter o) => o.look.style != look.style;
}

/// Hands the look down to the Vibe widgets (Classic when there is none).
class VibeLookScope extends InheritedWidget {
  const VibeLookScope({super.key, required this.look, required super.child});
  final VibeLook look;

  static VibeLook of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VibeLookScope>()?.look ??
      const VibeLook(VibeStyle.classic);

  @override
  bool updateShouldNotify(VibeLookScope old) =>
      old.look.style != look.style || old.look.palette != look.palette;
}
