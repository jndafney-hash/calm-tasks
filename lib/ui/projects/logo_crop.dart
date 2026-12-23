import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The logo slot's corner rounding (as a part of its size).
const logoRounding = 0.5; // a circle, like the app icon

/// Full screen: drag and pinch the picture inside the logo's rounded
/// square, then Use it. Pops the cropped PNG (512 × 512), or null.
class LogoCropScreen extends StatefulWidget {
  const LogoCropScreen({super.key, required this.bytes});
  final Uint8List bytes;

  static Future<Uint8List?> crop(BuildContext context, Uint8List bytes) =>
      Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => LogoCropScreen(bytes: bytes),
        ),
      );

  @override
  State<LogoCropScreen> createState() => _LogoCropScreenState();
}

class _LogoCropScreenState extends State<LogoCropScreen> {
  ui.Image? _image;
  bool _bad = false;
  final _view = TransformationController();
  double _frame = 0;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final f = await codec.getNextFrame();
      if (mounted) setState(() => _image = f.image);
    } catch (_) {
      if (mounted) setState(() => _bad = true);
    }
  }

  @override
  void dispose() {
    _view.dispose();
    _image?.dispose();
    super.dispose();
  }

  /// The picture shown so its short side fills the frame.
  double get _fit {
    final i = _image!;
    return _frame / (i.width < i.height ? i.width : i.height);
  }

  void _reset() => _view.value = Matrix4.identity()
    ..translateByDouble(
      -(_image!.width * _fit - _frame) / 2,
      -(_image!.height * _fit - _frame) / 2,
      0,
      1,
    );

  Future<void> _use() async {
    final i = _image!;
    final m = _view.value;
    final s = m.getMaxScaleOnAxis();
    final t = m.getTranslation();
    final k = _fit * s;
    final src = Rect.fromLTWH(-t.x / k, -t.y / k, _frame / k, _frame / k);
    const out = 512.0;
    final rec = ui.PictureRecorder();
    // Saved as a circle (clear corners), so it matches the frame exactly.
    Canvas(rec)
      ..clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, out, out)))
      ..drawImageRect(
        i,
        src,
        const Rect.fromLTWH(0, 0, out, out),
        Paint()..filterQuality = FilterQuality.high,
      );
    final img = await rec.endRecording().toImage(out.toInt(), out.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (!mounted || data == null) return;
    Navigator.of(context).pop(data.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Fit your picture'),
        actions: [
          if (_image != null)
            IconButton(
              tooltip: 'Start over',
              onPressed: _reset,
              icon: const Icon(Icons.refresh_rounded),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              key: const ValueKey('crop-use'),
              onPressed: _image == null ? null : _use,
              child: const Text('Use'),
            ),
          ),
        ],
      ),
      body: _bad
          ? const Center(
              child: Text(
                "That picture couldn't be opened.",
                style: TextStyle(color: Colors.white70),
              ),
            )
          : _image == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, box) {
                final f =
                    (box.maxWidth < box.maxHeight
                        ? box.maxWidth
                        : box.maxHeight) -
                    48;
                if (f != _frame) {
                  _frame = f;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _reset();
                  });
                }
                final i = _image!;
                return Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: SizedBox.square(
                          dimension: f,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              // The picture moves under the frame and
                              // always fills it.
                              Positioned.fill(
                                child: InteractiveViewer(
                                  key: const ValueKey('crop-view'),
                                  transformationController: _view,
                                  constrained: false,
                                  clipBehavior: Clip.none,
                                  boundaryMargin: EdgeInsets.zero,
                                  minScale: 1,
                                  maxScale: 8,
                                  child: RawImage(
                                    image: i,
                                    width: i.width * _fit,
                                    height: i.height * _fit,
                                    fit: BoxFit.fill,
                                  ),
                                ),
                              ),
                              // Dim what's outside, outline the slot.
                              IgnorePointer(
                                child: CustomPaint(
                                  size: Size.square(f),
                                  painter: _FramePainter(color: scheme.primary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, 28),
                      child: Text(
                        'Drag to move, pinch to zoom. What’s inside the '
                        'circle is your icon.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.width * logoRounding),
    );
    // Shade everything around the circle.
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(const Offset(-2000, -2000) & const Size(4000, 4000))
      ..addRRect(r);
    canvas.drawPath(outside, Paint()..color = Colors.black54);
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color;
}
