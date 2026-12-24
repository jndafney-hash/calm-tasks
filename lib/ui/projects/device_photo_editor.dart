import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device_photo.dart';
import '../../core/gaming.dart';
import '../../platform/device_photo_fetch.dart';

/// Build 294: edit a device's picture in place: move and zoom to crop,
/// turn, flip, and make it bigger or smaller on the page. Saves a new
/// PNG (and the size) through [save].
class DevicePhotoEditor extends StatefulWidget {
  const DevicePhotoEditor({
    super.key,
    required this.device,
    required this.save,
  });
  final Device device;
  final Future<void> Function(Device) save;

  static Future<void> open(
    BuildContext context,
    Device d,
    Future<void> Function(Device) save,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => DevicePhotoEditor(device: d, save: save),
    ),
  );

  @override
  State<DevicePhotoEditor> createState() => _DevicePhotoEditorState();
}

class _DevicePhotoEditorState extends State<DevicePhotoEditor> {
  final _shot = GlobalKey();
  final _view = TransformationController();
  int _turns = 0;
  bool _flip = false;
  late double _scale = widget.device.photoScale;
  bool _busy = false;

  bool get _changedPicture =>
      _turns % 4 != 0 || _flip || !_view.value.isIdentity();

  Future<void> _done() async {
    setState(() => _busy = true);
    var d = widget.device;
    try {
      if (_changedPicture) {
        final b = _shot.currentContext?.findRenderObject();
        if (b is RenderRepaintBoundary) {
          final img = await b.toImage(pixelRatio: 3);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          if (data != null) {
            final p = await DevicePhotos.saveEdited(
              d.id,
              data.buffer.asUint8List(),
            );
            if (p != null) d = d.copyWith(photo: p);
          }
        }
      }
      await widget.save(d.copyWith(photoScale: _scale));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  Widget _tool(String key, IconData i, String label, VoidCallback on) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton.filledTonal(
        key: ValueKey(key),
        onPressed: _busy ? null : on,
        icon: Icon(i),
      ),
      Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final f = File(widget.device.photo);
    return Scaffold(
      backgroundColor: const Color(0xFF16122A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Edit picture'),
        actions: [
          TextButton(
            key: const ValueKey('photo-edit-done'),
            onPressed: _busy ? null : _done,
            child: const Text('Done', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1.3,
                  child: Container(
                    margin: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white24, width: 1.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RepaintBoundary(
                      key: _shot,
                      child: InteractiveViewer(
                        key: const ValueKey('photo-edit-view'),
                        transformationController: _view,
                        minScale: 0.5,
                        maxScale: 5,
                        boundaryMargin: const EdgeInsets.all(200),
                        onInteractionEnd: (_) => setState(() {}),
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.rotationZ(_turns * math.pi / 2)
                            ..multiply(
                              Matrix4.diagonal3Values(_flip ? -1 : 1, 1, 1),
                            ),
                          child: f.existsSync()
                              ? Image.file(f, fit: BoxFit.contain)
                              : const SizedBox(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Text(
              'Pinch and drag to crop',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _tool(
                  'photo-edit-turn',
                  Icons.rotate_90_degrees_cw_rounded,
                  'Turn',
                  () => setState(() => _turns++),
                ),
                _tool(
                  'photo-edit-flip',
                  Icons.flip_rounded,
                  'Flip',
                  () => setState(() => _flip = !_flip),
                ),
                _tool(
                  'photo-edit-reset',
                  Icons.restart_alt_rounded,
                  'Reset',
                  () => setState(() {
                    _turns = 0;
                    _flip = false;
                    _view.value = Matrix4.identity();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  const Icon(
                    Icons.photo_size_select_small_rounded,
                    color: Colors.white70,
                  ),
                  Expanded(
                    child: Slider(
                      key: const ValueKey('photo-edit-size'),
                      value: _scale,
                      min: 0.7,
                      max: 1.8,
                      divisions: 11,
                      label: '${(_scale * 100).round()}%',
                      onChanged: (v) => setState(() => _scale = v),
                    ),
                  ),
                  const Icon(
                    Icons.photo_size_select_large_rounded,
                    color: Colors.white70,
                  ),
                ],
              ),
            ),
            const Text(
              'Size on the device page',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

/// Build 294: pick one of several free photos found online.
Future<DevicePhotoHit?> pickDevicePhoto(
  BuildContext context,
  List<DevicePhotoHit> hits,
) => showModalBottomSheet<DevicePhotoHit>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (c) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(c).height * 0.6,
      child: Column(
        children: [
          Text('Pick a photo', style: Theme.of(c).textTheme.titleMedium),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.count(
              crossAxisCount: 3,
              padding: const EdgeInsets.all(12),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              children: [
                for (var i = 0; i < hits.length; i++)
                  InkWell(
                    key: ValueKey('photo-pick-$i'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(c, hits[i]),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child:
                          Uri.parse(hits[i].imageUrl).host ==
                              'upload.wikimedia.org'
                          ? Image.network(
                              hits[i].imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.broken_image_rounded),
                            )
                          : const SizedBox(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  ),
);
