/// The Clay Stash shelf (build 361): clay packets hanging on hooks over
/// wooden shelves, drawn with their true finish (speckles, pearl sheen,
/// metallic shine, glitter, see-through translucent), plus scanning a
/// packet's barcode and 📷 Match my block.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../data/task_store.dart';
import '../widgets/scanner.dart';
import 'clay_library.dart';
import 'clay_piece_parts.dart';
import 'clay_ui.dart';

/// The band color on a brand's packets (plain colors, not logos).
Color brandBand(String brand) => switch (brand.toLowerCase()) {
  'sculpey' => const Color(0xFF2F62D8),
  'fimo' => const Color(0xFFE03A3A),
  'kato' || 'kato polyclay' => const Color(0xFF26282C),
  'cernit' => const Color(0xFF7A3FB8),
  'pardo' => const Color(0xFF2E8B57),
  'staedtler' => const Color(0xFFE03A3A),
  _ => HSLColor.fromAHSL(
    1,
    (brand.codeUnits.fold(0, (a, b) => a * 31 + b) % 360).toDouble(),
    0.55,
    0.45,
  ).toColor(),
};

/// Paints [finish] over clay already filled with [color] inside [rect]
/// (the caller clips). Shared by the balls and the packets.
void paintClayFinish(Canvas canvas, Rect rect, Color color, ClayFinish finish) {
  final r = rect.shortestSide / 2;
  final rnd = math.Random(color.toARGB32() ^ finish.index);
  Offset at() => Offset(
    rect.left + rnd.nextDouble() * rect.width,
    rect.top + rnd.nextDouble() * rect.height,
  );
  switch (finish) {
    case ClayFinish.pearl:
      // A soft sheen that shifts pink → blue, like mica.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = SweepGradient(
            center: const Alignment(-0.2, -0.3),
            colors: [
              Colors.white.withValues(alpha: 0),
              const Color(0xFFFFE3F1).withValues(alpha: 0.5),
              Colors.white.withValues(alpha: 0.05),
              const Color(0xFFDDEBFF).withValues(alpha: 0.45),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    case ClayFinish.metallic:
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.65),
              Colors.white.withValues(alpha: 0),
              Colors.black.withValues(alpha: 0.32),
              Colors.white.withValues(alpha: 0.35),
              Colors.black.withValues(alpha: 0.18),
            ],
            stops: const [0, 0.32, 0.55, 0.72, 1],
          ).createShader(rect),
      );
    case ClayFinish.glitter:
      final dot = Paint();
      for (var i = 0; i < (r * 3).round(); i++) {
        dot.color =
            (rnd.nextInt(3) == 0
                    ? Color.lerp(color, Colors.white, 0.7)!
                    : Colors.white)
                .withValues(alpha: 0.45 + rnd.nextDouble() * 0.55);
        canvas.drawCircle(at(), r * (0.02 + rnd.nextDouble() * 0.025), dot);
      }
      // A few four-point sparkles.
      final star = Paint()..color = Colors.white;
      for (var i = 0; i < 3; i++) {
        final c = at(), s = r * (0.09 + rnd.nextDouble() * 0.06);
        canvas.drawPath(
          Path()
            ..moveTo(c.dx, c.dy - s)
            ..quadraticBezierTo(c.dx, c.dy, c.dx + s, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + s)
            ..quadraticBezierTo(c.dx, c.dy, c.dx - s, c.dy)
            ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - s),
          star,
        );
      }
    case ClayFinish.stone:
      // Granite: flecks of black, white and darker/lighter clay, all sizes.
      final dot = Paint();
      for (var i = 0; i < (r * 4).round(); i++) {
        dot.color = switch (rnd.nextInt(4)) {
          0 => Colors.black,
          1 => Colors.white,
          2 => Color.lerp(color, Colors.black, 0.45)!,
          _ => Color.lerp(color, Colors.white, 0.5)!,
        }.withValues(alpha: 0.35 + rnd.nextDouble() * 0.45);
        canvas.drawCircle(at(), r * (0.015 + rnd.nextDouble() * 0.05), dot);
      }
    case ClayFinish.translucent:
      // Frosted: a milky edge, the middle lets what's behind show.
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.35),
            ],
          ).createShader(rect),
      );
    case ClayFinish.solid:
      break;
  }
}

/// One packet on a hook: a brand-colored card on top, the clay behind a
/// clear window, ×N, a low tag and a ♡ for wanted. [ghost] = on the
/// brand's chart but not on your shelf (faded, dashed).
class ClayPacket extends StatelessWidget {
  const ClayPacket({
    super.key,
    required this.stock,
    this.ghost = false,
    this.picked,
    this.width = 54,
    this.onTap,
    this.onLongPress,
  });
  final ClayStock stock;
  final bool ghost;
  final bool? picked;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final h = width * 1.3;
    final low = stock.status == ColorStatus.low;
    return SizedBox(
      width: width + 14,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Opacity(
                  opacity: ghost ? 0.5 : 1,
                  child: CustomPaint(
                    size: Size(width, h),
                    painter: _PacketPainter(
                      color: Color(stock.color),
                      finish: stock.finish,
                      band: brandBand(stock.brand),
                      dashed: ghost || (stock.wish && stock.count <= 0),
                    ),
                  ),
                ),
                if (stock.count > 1)
                  Positioned(
                    right: -6,
                    top: 2,
                    child: _Tag(
                      '×${stock.count}',
                      const Color(0xFF1F6B57),
                      key: ValueKey('clay-packet-count-${stock.name}'),
                    ),
                  ),
                if (low)
                  const Positioned(
                    left: -4,
                    bottom: 4,
                    child: _Tag('low', Color(0xFFF29A1B), dark: true),
                  ),
                if (stock.wish && !ghost)
                  const Positioned(
                    left: -4,
                    top: 0,
                    child: Text('♡', style: TextStyle(fontSize: 13)),
                  ),
                if (stock.matched)
                  const Positioned(
                    right: -4,
                    bottom: 4,
                    child: Text('📷', style: TextStyle(fontSize: 11)),
                  ),
                if (picked == true)
                  const Positioned(
                    right: -6,
                    bottom: -4,
                    child: CircleAvatar(
                      radius: 10,
                      child: Icon(Icons.check_rounded, size: 14),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              stock.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.5,
                height: 1.1,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF4A3A22)
                    .withValues(alpha: ghost ? 0.6 : 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color, {super.key, this.dark = false});
  final String text;
  final Color color;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: Colors.white, width: 1.5),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: dark ? const Color(0xFF3A2400) : Colors.white,
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _PacketPainter extends CustomPainter {
  _PacketPainter({
    required this.color,
    required this.finish,
    required this.band,
    required this.dashed,
  });
  final Color color;
  final ClayFinish finish;
  final Color band;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final card = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(w * 0.12),
    );
    // Shadow on the pegboard.
    canvas.drawRRect(
      card.shift(const Offset(1, 3)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawRRect(card, Paint()..color = const Color(0xFFF8F7F3));
    // Brand band with the hanging hole.
    final bandH = h * 0.2;
    canvas.save();
    canvas.clipRRect(card);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, bandH), Paint()..color = band);
    canvas.restore();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w / 2, bandH * 0.42),
          width: w * 0.3,
          height: bandH * 0.32,
        ),
        Radius.circular(bandH),
      ),
      Paint()..color = const Color(0xFF3A3328),
    );
    // The clear window and the clay behind it.
    final win = Rect.fromLTWH(w * 0.12, bandH + h * 0.06, w * 0.76, h * 0.62);
    final wr = RRect.fromRectAndRadius(win, Radius.circular(w * 0.1));
    canvas.save();
    canvas.clipRRect(wr);
    if (finish == ClayFinish.translucent) {
      // What's behind shows through: the card's stripes.
      canvas.drawRect(win, Paint()..color = const Color(0xFFE9E2D2));
      final stripe = Paint()..color = const Color(0xFFD4C7AA);
      for (var x = win.left - win.height; x < win.right; x += 7) {
        canvas.drawLine(
          Offset(x, win.bottom),
          Offset(x + win.height, win.top),
          stripe..strokeWidth = 2,
        );
      }
    }
    final base = finish == ClayFinish.translucent
        ? color.withValues(alpha: 0.55)
        : color;
    canvas.drawRect(
      win,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(base, Colors.white, 0.18)!,
            base,
            Color.lerp(base, Colors.black, 0.18)!,
          ],
        ).createShader(win),
    );
    paintClayFinish(canvas, win, color, finish);
    // Plastic shine.
    canvas.drawPath(
      Path()
        ..moveTo(win.left, win.top + win.height * 0.35)
        ..lineTo(win.left + win.width * 0.45, win.top)
        ..lineTo(win.left + win.width * 0.65, win.top)
        ..lineTo(win.left, win.top + win.height * 0.6)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: 0.28),
    );
    canvas.restore();
    canvas.drawRRect(
      wr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.12),
    );
    if (dashed) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFF8A7A5C);
      final path = Path()..addRRect(card.deflate(0.7));
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 7) {
          canvas.drawPath(m.extractPath(d, d + 3.5), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PacketPainter old) =>
      old.color != color ||
      old.finish != finish ||
      old.band != band ||
      old.dashed != dashed;
}

/// Packets in rows: a peg rail with hooks, the packets swaying a little,
/// then a wooden shelf board under them.
class ClayShelfRows extends StatelessWidget {
  const ClayShelfRows({
    super.key,
    required this.packets,
    this.label,
    this.sway,
  });
  final List<Widget> packets;
  final String? label;
  final Animation<double>? sway;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final per = math.max(1, (box.maxWidth - 12) ~/ 68);
      final rows = <List<Widget>>[
        for (var i = 0; i < packets.length; i += per)
          packets.sublist(i, math.min(packets.length, i + per)),
      ];
      if (rows.isEmpty) rows.add(const []);
      var n = 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) ...[
            Stack(
              children: [
                // Peg rail.
                Positioned(
                  left: 4,
                  right: 4,
                  top: 6,
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFB9B4AA), Color(0xFF7D776C)],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                  child: Row(
                    children: [
                      for (final p in row)
                        _Hung(index: n++, sway: sway, child: p),
                      if (row.isEmpty) const SizedBox(height: 90),
                    ],
                  ),
                ),
                if (i == 0 && label != null)
                  Positioned(
                    right: 6,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6D68A),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        label!,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF6B4A12),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            // Shelf board.
            Container(
              height: 8,
              margin: const EdgeInsets.fromLTRB(2, 0, 2, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFDDBE8E), Color(0xFFB08A55)],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 3,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// A packet on its hook, swaying gently from the top.
class _Hung extends StatelessWidget {
  const _Hung({required this.index, required this.child, this.sway});
  final int index;
  final Animation<double>? sway;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hook = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 2, height: 6, color: const Color(0xFF8A847A)),
        child,
      ],
    );
    final s = sway;
    if (s == null) return hook;
    return AnimatedBuilder(
      animation: s,
      builder: (context, c) => Transform.rotate(
        angle: math.sin(s.value * 2 * math.pi + index * 0.9) * 0.025,
        alignment: Alignment.topCenter,
        child: c,
      ),
      child: hook,
    );
  }
}

/// The first packet of a color group, with the group's tag above it
/// (the color rail scrolls here).
class ShelfGroupStart extends StatelessWidget {
  const ShelfGroupStart({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        left: 0,
        top: -13,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF6D68A),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF6B4A12),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// The wooden back of a shelf section.
class ShelfPanel extends StatelessWidget {
  const ShelfPanel({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF7EBD3), Color(0xFFEEDDBC)],
      ),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: const Color(0xFFDCC59B), width: 2),
    ),
    child: child,
  );
}

// ── Scan a packet ─────────────────────────────────────────────────────

class ClayScan {
  /// Tests swap these.
  static Future<String?> Function(BuildContext context) scan = (context) =>
      scanBarcode(
        context,
        title: 'Scan a packet',
        hint: 'Point at the barcode on the back',
      );

  /// Which color a new barcode is: you pick it once.
  static Future<String?> Function(BuildContext context, int listId) choose = (
    context,
    listId,
  ) => Navigator.of(context).push<String>(ClayLibraryPage.chooseRoute(listId));
}

/// Scans packets until you stop: a known barcode adds a block right away;
/// a new one asks which color it is once and remembers it. Only the
/// phone's camera is used; nothing is looked up online.
Future<void> scanClayPackets(
  BuildContext context,
  TaskStore store,
  int listId,
) async {
  var added = 0;
  while (true) {
    if (!context.mounted) break;
    final raw = await ClayScan.scan(context);
    if (raw == null || !context.mounted) break;
    final code = cleanCode(raw);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (code == null) {
      messenger?.showSnackBar(
        const SnackBar(content: Text("That isn't a packet barcode.")),
      );
      break;
    }
    var d = clayOf(store, listId);
    var got = scanPacket(d, code);
    if (got == null) {
      final key = await ClayScan.choose(context, listId);
      if (key == null || !context.mounted) break;
      got = rememberPacket(clayOf(store, listId), code, key);
      if (got == null) break;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Remembered: next time this barcode adds ${got.$2.name} '
            'right away.',
          ),
        ),
      );
    }
    d = got.$1;
    await saveClay(store, listId, d);
    added++;
    if (!context.mounted) break;
    final again = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClayPacket(stock: got!.$2, width: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${got.$2.brand} ${got.$2.line} · ${got.$2.name}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '+1 · you have ${got.$2.count}',
                          key: const ValueKey('clay-scan-added'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('clay-scan-done'),
                      onPressed: () => Navigator.pop(s, false),
                      child: Text('Done · $added added'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('clay-scan-again'),
                      onPressed: () => Navigator.pop(s, true),
                      child: const Text('Keep scanning'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (again != true) break;
  }
}

// ── 📷 Match my block ─────────────────────────────────────────────────

class ClayMatch {
  /// A photo's pixels, small (RGBA). Tests swap it.
  static Future<(Uint8List, int, int)?> Function(String path) read = _read;

  static Future<(Uint8List, int, int)?> _read(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 240);
      final f = await codec.getNextFrame();
      final bd = await f.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bd == null) return null;
      return (bd.buffer.asUint8List(), f.image.width, f.image.height);
    } catch (_) {
      return null;
    }
  }
}

/// Photo a block on white paper → its true color (and speckles) for
/// this color from now on. Null if you cancel or it can't be read.
Future<ClayStock?> matchClayBlock(BuildContext context, ClayStock c) async {
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('📷 Match my block'),
      content: const Text(
        'Put the block on plain white paper, in daylight, and fill the '
        'middle of the photo with it. The paper fixes the lighting.',
      ),
      actions: [
        FilledButton(
          key: const ValueKey('clay-match-go'),
          onPressed: () => Navigator.pop(d),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  if (!context.mounted) return null;
  final path = await ClayPhotos.pick(context);
  if (path == null || !context.mounted) return null;
  final px = await ClayMatch.read(path);
  final m = px == null ? null : matchBlock(px.$1, px.$2, px.$3);
  if (!context.mounted) return null;
  if (m == null) {
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        key: const ValueKey('clay-match-failed'),
        title: const Text("Couldn't read the color"),
        content: const Text(
          'Try again with the block in the middle, on plain white paper, '
          'in daylight without shadows.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return null;
  }
  var speckled = m.speckled;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, set) {
        final finish = speckled
            ? ClayFinish.stone
            : c.finish == ClayFinish.stone
            ? ClayFinish.solid
            : c.finish;
        return AlertDialog(
          title: Text(c.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Column(
                    children: [
                      ClayBall(
                        color: Color(c.color),
                        finish: c.finish,
                        size: 52,
                      ),
                      const Text('was', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                  const Icon(Icons.arrow_forward_rounded),
                  Column(
                    children: [
                      ClayBall(
                        key: const ValueKey('clay-match-ball'),
                        color: Color(m.color),
                        finish: finish,
                        size: 52,
                      ),
                      const Text('your block', style: TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
              SwitchListTile(
                key: const ValueKey('clay-match-speckled'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Speckled'),
                value: speckled,
                onChanged: (v) => set(() => speckled = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('clay-match-ok'),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Use my color'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return null;
  return c.copyWith(
    color: m.color,
    finish: speckled
        ? ClayFinish.stone
        : c.finish == ClayFinish.stone
        ? ClayFinish.solid
        : c.finish,
    matched: true,
  );
}

/// The chart's own color for [c] (to undo a match).
ClayStock? chartColor(ClayStock c) {
  for (final x in clayCatalog[c.brand]?[c.line] ?? const <CatalogColor>[]) {
    if (x.name == c.name) {
      return c.copyWith(color: x.color, finish: x.finish, matched: false);
    }
  }
  return null;
}
