import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import '../../platform/file_vault.dart';
import '../voice.dart';

/// Build 306: drawing on a bug report's screenshot.
///
/// Build 378 added shapes and [touch]; [eraser] and [zoom] are tools that
/// leave no mark. Saved in drafts by name.
enum MarkTool {
  pen,
  highlight,
  arrow,
  circle,
  text,
  blur,
  rect,
  star,
  line,
  touch,
  eraser,
  zoom,
}

/// The tools behind the Shapes button.
const shapeTools = [
  MarkTool.star,
  MarkTool.rect,
  MarkTool.circle,
  MarkTool.arrow,
  MarkTool.line,
];

/// Touch points are blue; yellow ones ask for an animation.
const touchColor = Color(0xFF2F6BFF);
const animateColor = Color(0xFFFFD166);

class Mark {
  Mark(
    this.tool,
    this.color,
    this.width, [
    List<Offset>? points,
    this.text,
    this.touch,
  ]) : points = points ?? [];
  final MarkTool tool;
  final Color color;
  final double width;
  final List<Offset> points;
  String? text;

  /// What a touch point says (only for [MarkTool.touch]).
  TouchPoint? touch;

  /// Its own copy, to change without changing what Undo goes back to.
  Mark copy() => Mark(tool, color, width, [...points], text, touch);

  Map<String, Object?> toJson() => {
    'k': tool.name,
    'c': color.toARGB32(),
    'w': width,
    'p': [
      for (final p in points) ...[p.dx.roundToDouble(), p.dy.roundToDouble()],
    ],
    if (text != null) 'x': text,
    if (touch != null) 't': touch!.toJson(),
  };

  static Mark? fromJson(Object? j) {
    if (j is! Map) return null;
    final tool = MarkTool.values.where((t) => t.name == j['k']).firstOrNull;
    final c = j['c'], p = j['p'];
    if (tool == null || c is! int || p is! List) return null;
    final n = [
      for (final x in p)
        if (x is num) x.toDouble(),
    ];
    if (n.length < 2) return null;
    return Mark(
      tool,
      Color(c),
      (j['w'] as num?)?.toDouble() ?? 4,
      [for (var i = 0; i + 1 < n.length; i += 2) Offset(n[i], n[i + 1])],
      j['x'] as String?,
      j['t'] == null ? null : TouchPoint.fromJson(j['t']),
    );
  }

  Rect get box => points.length < 2
      ? Rect.fromCenter(center: points.first, width: 0, height: 0)
      : Rect.fromPoints(points.first, points.last);
}

const markColors = [
  Color(0xFFFF4D5E),
  Color(0xFFFF9A3C),
  Color(0xFFFFD166),
  Color(0xFF39E58C),
  Color(0xFF7FE3FF),
  Colors.white,
];

/// A five-point star that fills [r].
Path starPath(Rect r) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final d = i.isEven ? 1.0 : 0.42;
    final at = Offset(
      r.center.dx + math.cos(a) * d * r.width / 2,
      r.center.dy + math.sin(a) * d * r.height / 2,
    );
    i == 0 ? p.moveTo(at.dx, at.dy) : p.lineTo(at.dx, at.dy);
  }
  return p..close();
}

/// Draws the picture and the marks on it, in the picture's own pixels:
/// the same painter shows the page and makes the saved file.
class MarkupPainter extends CustomPainter {
  MarkupPainter(this.image, this.marks, {super.repaint, this.labels});
  final ui.Image image;
  final List<Mark> marks;

  /// Build 320: color (ARGB) → its number, drawn by that color's first
  /// mark so "1 red = I hate this font" points somewhere.
  final Map<int, int>? labels;

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final dst = Offset.zero & size;
    canvas.drawImageRect(image, src, dst, Paint());
    final k = size.width / 400; // marks scale with the picture
    var touches = 0;
    for (final m in marks) {
      if (m.points.isEmpty) continue;
      final w = m.width * k;
      final p = Paint()
        ..color = m.color
        ..strokeWidth = w
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      switch (m.tool) {
        case MarkTool.pen:
        case MarkTool.highlight:
          if (m.tool == MarkTool.highlight) {
            p
              ..color = m.color.withValues(alpha: 0.38)
              ..strokeWidth = w * 3.2
              ..strokeCap = StrokeCap.square;
          }
          final path = Path()..moveTo(m.points.first.dx, m.points.first.dy);
          for (final q in m.points.skip(1)) {
            path.lineTo(q.dx, q.dy);
          }
          if (m.points.length == 1) {
            canvas.drawCircle(
              m.points.first,
              w / 2,
              p..style = PaintingStyle.fill,
            );
          } else {
            canvas.drawPath(path, p);
          }
        case MarkTool.arrow:
          if (m.points.length < 2) break;
          final a = m.points.first, b = m.points.last;
          canvas.drawLine(a, b, p);
          final ang = math.atan2(b.dy - a.dy, b.dx - a.dx);
          final head = 9 * k + w * 2;
          for (final s in [-0.5, 0.5]) {
            canvas.drawLine(
              b,
              b - Offset(math.cos(ang + s), math.sin(ang + s)) * head,
              p,
            );
          }
        case MarkTool.circle:
          if (m.points.length < 2) break;
          canvas.drawOval(m.box, p);
        case MarkTool.rect:
          if (m.points.length < 2) break;
          canvas.drawRRect(
            RRect.fromRectAndRadius(m.box, Radius.circular(3 * k)),
            p,
          );
        case MarkTool.star:
          if (m.points.length < 2) break;
          canvas.drawPath(starPath(m.box), p);
        case MarkTool.line:
          if (m.points.length < 2) break;
          canvas.drawLine(m.points.first, m.points.last, p);
        case MarkTool.touch:
          _touch(canvas, m, ++touches, k);
        case MarkTool.eraser:
        case MarkTool.zoom:
          break;
        case MarkTool.blur:
          if (m.points.length < 2) break;
          final r = m.box.intersect(dst);
          if (r.isEmpty) break;
          canvas.save();
          canvas.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(6 * k)));
          canvas.drawImageRect(
            image,
            src,
            dst,
            Paint()
              ..imageFilter = ui.ImageFilter.blur(
                sigmaX: 14 * k,
                sigmaY: 14 * k,
                tileMode: TileMode.clamp,
              ),
          );
          canvas.drawRect(r, Paint()..color = const Color(0x33FFFFFF));
          canvas.restore();
        case MarkTool.text:
          final t = m.text?.trim() ?? '';
          if (t.isEmpty) break;
          final tp = TextPainter(
            text: TextSpan(
              text: t,
              style: TextStyle(
                color: m.color.computeLuminance() > 0.5
                    ? const Color(0xFF2A2000)
                    : Colors.white,
                fontSize: 15 * k,
                fontWeight: FontWeight.w700,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: size.width * 0.6);
          final pad = 8 * k;
          final box = Rect.fromLTWH(
            m.points.first.dx,
            m.points.first.dy,
            tp.width + pad * 2,
            tp.height + pad * 2,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              box.shift(Offset(0, 3 * k)),
              Radius.circular(10 * k),
            ),
            Paint()..color = const Color(0x55000000),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(box, Radius.circular(10 * k)),
            Paint()..color = m.color,
          );
          tp.paint(canvas, box.topLeft + Offset(pad, pad));
      }
    }
    _labels(canvas, k);
  }

  /// A numbered dot in a soft ring.
  void _touch(Canvas canvas, Mark m, int n, double k) {
    final at = m.points.first;
    final c = (m.touch?.animate ?? false) ? animateColor : touchColor;
    canvas
      ..drawCircle(at, 24 * k, Paint()..color = c.withValues(alpha: 0.28))
      ..drawCircle(
        at,
        24 * k,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * k,
      )
      ..drawCircle(
        at,
        24 * k,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * k,
      )
      ..drawCircle(at, 13 * k, Paint()..color = c);
    final tp = TextPainter(
      text: TextSpan(
        text: '$n',
        style: TextStyle(
          color: c == animateColor ? const Color(0xFF1D2433) : Colors.white,
          fontSize: 15 * k,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  void _labels(Canvas canvas, double k) {
    final l = labels;
    if (l == null) return;
    final done = <int>{};
    for (final m in marks) {
      final c = m.color.toARGB32();
      final n = l[c];
      if (n == null || m.points.isEmpty) continue;
      if (m.tool == MarkTool.blur || m.tool == MarkTool.touch) continue;
      if (!done.add(c)) continue;
      var at = m.points.first;
      if (shapeTools.contains(m.tool)) {
        at = m.box.topRight;
      } else {
        for (final p in m.points) {
          if (p.dy < at.dy) at = p;
        }
      }
      final r = 11 * k;
      final centre = at + Offset(r * 0.6, -r * 0.6);
      canvas.drawCircle(
        centre.translate(0, 2 * k),
        r,
        Paint()..color = const Color(0x66000000),
      );
      canvas.drawCircle(centre, r, Paint()..color = m.color);
      final tp = TextPainter(
        text: TextSpan(
          text: '$n',
          style: TextStyle(
            color: const Color(0xFF15132B),
            fontSize: 13 * k,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(MarkupPainter old) => true;
}

/// Opens [path] to draw on; the new file's path (in Test Run files), or
/// null if nothing was drawn or it was closed. [note] is the report's
/// note: the mic here types into it while you draw.
Future<String?> markUp(
  BuildContext context,
  String path, {
  TextEditingController? note,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => MarkupScreen(path: path, note: note),
  ),
);

class MarkupScreen extends StatefulWidget {
  const MarkupScreen({super.key, required this.path, this.note});
  final String path;
  final TextEditingController? note;

  @override
  State<MarkupScreen> createState() => _MarkupScreenState();
}

class _MarkupScreenState extends State<MarkupScreen> {
  ui.Image? _image;
  final _marks = <Mark>[];
  var _tool = MarkTool.pen;
  var _color = markColors.first;
  final _tick = ValueNotifier(0);
  var _talking = false;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final f = await codec.getNextFrame();
      if (mounted) setState(() => _image = f.image);
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _addText(Offset at) async {
    final c = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Sticky note'),
        content: TextField(
          key: const ValueKey('sticky-text'),
          controller: c,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(suffixIcon: micSuffix(d, c)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('sticky-add'),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (t == null || t.trim().isEmpty) return;
    setState(() => _marks.add(Mark(MarkTool.text, _color, 0, [at], t)));
  }

  Future<void> _done() async {
    final img = _image;
    if (img == null || _marks.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    final size = Size(img.width.toDouble(), img.height.toDouble());
    final rec = ui.PictureRecorder();
    MarkupPainter(img, _marks).paint(Canvas(rec), size);
    final out = await rec.endRecording().toImage(img.width, img.height);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    final path = await FileVault().storeBytes(
      'testrun_files',
      'marked.png',
      png!.buffer.asUint8List(),
    );
    if (mounted) Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    const bg = Color(0xFF15132B);
    Widget tool(MarkTool t, IconData icon, String label) {
      final on = _tool == t;
      return Tooltip(
        message: label,
        child: GestureDetector(
          key: ValueKey('tool-${t.name}'),
          onTap: () => setState(() => _tool = t),
          child: AnimatedScale(
            scale: on ? 1.12 : 1,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                gradient: on
                    ? const LinearGradient(
                        colors: [Color(0xFFFF6F91), Color(0xFFFF9A5A)],
                      )
                    : null,
                color: on ? null : Colors.white.withValues(alpha: 0.08),
              ),
              child: Icon(icon, color: Colors.white, size: 21),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        title: const Text('Mark up'),
        actions: [
          TextButton(
            key: const ValueKey('markup-done'),
            onPressed: _saving ? null : _done,
            child: const Text(
              'Done',
              style: TextStyle(
                color: Color(0xFFFF9A5A),
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: img == null
                  ? const Center(child: CircularProgressIndicator())
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: FittedBox(
                            child: SizedBox(
                              width: img.width.toDouble(),
                              height: img.height.toDouble(),
                              child: GestureDetector(
                                key: const ValueKey('markup-canvas'),
                                onTapUp: (d) {
                                  if (_tool == MarkTool.text) {
                                    _addText(d.localPosition);
                                  }
                                },
                                onPanStart: (d) {
                                  if (_tool == MarkTool.text) return;
                                  final w = img.width / 400 * 0 + 4;
                                  _marks.add(
                                    Mark(_tool, _color, w, [d.localPosition]),
                                  );
                                  setState(() {});
                                },
                                onPanUpdate: (d) {
                                  if (_tool == MarkTool.text ||
                                      _marks.isEmpty) {
                                    return;
                                  }
                                  final m = _marks.last;
                                  if (m.tool == MarkTool.pen ||
                                      m.tool == MarkTool.highlight) {
                                    m.points.add(d.localPosition);
                                  } else {
                                    if (m.points.length > 1) {
                                      m.points.removeLast();
                                    }
                                    m.points.add(d.localPosition);
                                  }
                                  _tick.value++;
                                },
                                child: CustomPaint(
                                  painter: MarkupPainter(
                                    img,
                                    _marks,
                                    repaint: _tick,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                tool(MarkTool.pen, Icons.edit_rounded, 'Pen'),
                tool(
                  MarkTool.highlight,
                  Icons.highlight_rounded,
                  'Highlighter',
                ),
                tool(MarkTool.arrow, Icons.north_east_rounded, 'Arrow'),
                tool(MarkTool.circle, Icons.circle_outlined, 'Circle'),
                tool(
                  MarkTool.text,
                  Icons.sticky_note_2_outlined,
                  'Sticky note',
                ),
                tool(MarkTool.blur, Icons.blur_on_rounded, 'Blur'),
                Tooltip(
                  message: 'Undo',
                  child: GestureDetector(
                    key: const ValueKey('tool-undo'),
                    onTap: _marks.isEmpty
                        ? null
                        : () => setState(() => _marks.removeLast()),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                      child: Icon(
                        Icons.undo_rounded,
                        color: Colors.white.withValues(
                          alpha: _marks.isEmpty ? 0.3 : 1,
                        ),
                        size: 21,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final c in markColors)
                  GestureDetector(
                    key: ValueKey('color-${c.toARGB32()}'),
                    onTap: () => setState(() => _color = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      width: _color == c ? 28 : 22,
                      height: _color == c ? 28 : 22,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == c ? Colors.white : Colors.white24,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.note != null) _talkBar(widget.note!),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  /// Talk while you draw: your words type into the report's note.
  Widget _talkBar(TextEditingController note) => Container(
    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      color: Colors.white.withValues(alpha: 0.07),
      border: Border.all(
        color: _talking
            ? const Color(0xFFFF6F91)
            : Colors.white.withValues(alpha: 0.12),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: note,
            builder: (context, v, _) => Text(
              v.text.trim().isEmpty
                  ? (_talking
                        ? 'Listening…'
                        : 'Tap the mic and say what’s wrong')
                  : v.text,
              key: const ValueKey('markup-note'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: v.text.trim().isEmpty ? Colors.white54 : Colors.white,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        MicButton(
          controller: note,
          big: true,
          onListening: (on) => setState(() => _talking = on),
        ),
      ],
    ),
  );
}
