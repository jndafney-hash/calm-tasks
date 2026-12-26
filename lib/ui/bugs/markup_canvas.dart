import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import 'markup.dart';
import 'markup_board.dart';
import 'touch_sheet.dart';

/// Build 378: the picture you draw on. One finger draws, two fingers
/// zoom; with the Zoom tool one finger scrolls the picture.
class MarkupCanvas extends StatefulWidget {
  const MarkupCanvas({
    super.key,
    required this.controller,
    required this.palette,
    required this.onText,
    required this.onDrawn,
    this.maxHeight,
    this.onFull,
  });
  final MarkupController controller;
  final MarkupPalette palette;

  /// Null: as tall as the space it's given.
  final double? maxHeight;
  final void Function(Offset at) onText;

  /// After a mark in this color (it may ask what the color means).
  final void Function(Color c) onDrawn;

  /// Opens the full screen page; null hides the button.
  final VoidCallback? onFull;

  @override
  State<MarkupCanvas> createState() => _MarkupCanvasState();
}

class _MarkupCanvasState extends State<MarkupCanvas> {
  MarkupController get _c => widget.controller;

  // How the picture sits in its window.
  double _zoom = 1;
  Offset _at = Offset.zero;
  Size _view = Size.zero;

  // Fingers down, in the window's own coordinates.
  final _down = <int, Offset>{};
  bool _pinch = false;
  double _span0 = 1, _zoom0 = 1;
  Offset _mid0 = Offset.zero, _at0 = Offset.zero;

  bool _drawing = false;
  bool _erased = false;
  int _moving = -1;

  static const _maxZoom = 6.0;

  void _place(double zoom, Offset at) {
    final z = zoom.clamp(1.0, _maxZoom);
    setState(() {
      _zoom = z;
      _at = Offset(
        at.dx.clamp(_view.width * (1 - z), 0.0),
        at.dy.clamp(_view.height * (1 - z), 0.0),
      );
    });
  }

  void _zoomBy(double f) {
    final z = (_zoom * f).clamp(1.0, _maxZoom);
    final mid = _view.center(Offset.zero);
    _place(z, mid - (mid - _at) * (z / _zoom));
  }

  void _pointerDown(PointerDownEvent e) {
    _down[e.pointer] = e.localPosition;
    if (_down.length != 2) return;
    // A second finger: it's a pinch, so the stroke it started goes.
    _pinch = true;
    if (_drawing) {
      _drawing = false;
      _c.cancelLast();
    }
    final p = _down.values.toList();
    _span0 = math.max(1, (p[0] - p[1]).distance);
    _mid0 = (p[0] + p[1]) / 2;
    _zoom0 = _zoom;
    _at0 = _at;
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_down.containsKey(e.pointer)) return;
    _down[e.pointer] = e.localPosition;
    if (!_pinch || _down.length < 2) return;
    final p = _down.values.toList();
    final z = (_zoom0 * (p[0] - p[1]).distance / _span0).clamp(1.0, _maxZoom);
    _place(z, (p[0] + p[1]) / 2 - (_mid0 - _at0) * (z / _zoom0));
  }

  void _pointerUp(PointerEvent e) {
    _down.remove(e.pointer);
    if (_down.isEmpty) _pinch = false;
  }

  void _erase(Offset p) {
    final i = _c.markAt(p);
    if (i < 0) return;
    if (!_erased) {
      _erased = true;
      _c.checkpoint();
    }
    _c.marks.removeAt(i);
    _c.tick.value++;
  }

  void _start(DragStartDetails d) {
    if (_pinch) return;
    if (_c.tool == MarkTool.zoom) return;
    if (_c.tool == MarkTool.eraser) {
      _erased = false;
      _erase(d.localPosition);
      return;
    }
    _drawing = true;
    _c.checkpoint();
    _c.marks.add(Mark(_c.tool, _c.color, 4, [d.localPosition]));
    _c.tick.value++;
  }

  void _update(DragUpdateDetails d, double fit) {
    if (_pinch) return;
    if (_c.tool == MarkTool.zoom) {
      _place(_zoom, _at + d.delta * (fit * _zoom));
      return;
    }
    if (_c.tool == MarkTool.eraser) {
      _erase(d.localPosition);
      return;
    }
    if (!_drawing || _c.marks.isEmpty) return;
    final m = _c.marks.last;
    if (m.tool != MarkTool.pen &&
        m.tool != MarkTool.highlight &&
        m.points.length > 1) {
      m.points.removeLast();
    }
    m.points.add(d.localPosition);
    _c.tick.value++;
  }

  void _end() {
    if (_c.tool == MarkTool.eraser) {
      if (_erased) _c.notify();
      _erased = false;
      return;
    }
    if (!_drawing) return;
    _drawing = false;
    _c.notify();
    final last = _c.marks.lastOrNull;
    if (last != null && last.tool != MarkTool.blur) widget.onDrawn(last.color);
  }

  Future<void> _touch(Offset p) async {
    var i = _c.touchAt(p);
    if (i < 0) {
      _c.checkpoint();
      _c.marks.add(
        Mark(MarkTool.touch, touchColor, 0, [p], null, const TouchPoint()),
      );
      i = _c.marks.length - 1;
      _c.notify();
    }
    await editTouchPoint(context, _c, _c.marks[i], widget.palette);
  }

  Widget _gestures(double fit, Widget child) {
    const key = ValueKey('markup-canvas');
    switch (_c.tool) {
      case MarkTool.text:
        return GestureDetector(
          key: key,
          onTapUp: (d) => widget.onText(d.localPosition),
          child: child,
        );
      case MarkTool.touch:
        return GestureDetector(
          key: key,
          onTapUp: (d) => unawaited(_touch(d.localPosition)),
          // Hold a touch point to move it.
          onLongPressStart: (d) {
            _moving = _c.touchAt(d.localPosition);
            if (_moving < 0) return;
            HapticFeedback.mediumImpact();
            _c.checkpoint();
            _c.marks[_moving] = _c.marks[_moving].copy();
          },
          onLongPressMoveUpdate: (d) {
            if (_moving < 0 || _moving >= _c.marks.length) return;
            _c.marks[_moving].points[0] = d.localPosition;
            _c.tick.value++;
          },
          onLongPressEnd: (_) {
            if (_moving >= 0) _c.notify();
            _moving = -1;
          },
          child: child,
        );
      case MarkTool.zoom when _zoom <= 1:
        // Nothing to scroll yet: the page scrolls as usual.
        return KeyedSubtree(key: key, child: child);
      default:
        return RawGestureDetector(
          key: key,
          gestures: {
            _DrawPan: GestureRecognizerFactoryWithHandlers<_DrawPan>(
              _DrawPan.new,
              (r) => r
                ..onStart = _start
                ..onUpdate = ((d) => _update(d, fit))
                ..onEnd = ((_) => _end())
                ..onCancel = _end,
            ),
          },
          child: child,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _c.image;
    if (img == null) return const SizedBox.shrink();
    final p = widget.palette;
    final w = img.width.toDouble(), h = img.height.toDouble();
    return LayoutBuilder(
      builder: (context, box) {
        final tall = widget.maxHeight ?? box.maxHeight;
        final fit = math.min(box.maxWidth / w, tall / h);
        _view = Size(w * fit, h * fit);
        final picture = CustomPaint(
          painter: MarkupPainter(
            img,
            _c.marks,
            repaint: _c.tick,
            labels: _c.labels,
          ),
        );
        return Center(
          heightFactor: widget.maxHeight == null ? null : 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(p.radius + 2),
            child: SizedBox.fromSize(
              size: _view,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      onPointerDown: _pointerDown,
                      onPointerMove: _pointerMove,
                      onPointerUp: _pointerUp,
                      onPointerCancel: _pointerUp,
                      child: Transform(
                        transform: Matrix4(
                          _zoom,
                          0,
                          0,
                          0, //
                          0,
                          _zoom,
                          0,
                          0, //
                          0,
                          0,
                          1,
                          0, //
                          _at.dx,
                          _at.dy,
                          0,
                          1,
                        ),
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            width: w,
                            height: h,
                            child: _gestures(fit, picture),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_c.tool == MarkTool.zoom ||
                      _zoom > 1 ||
                      widget.maxHeight == null)
                    Positioned(left: 8, bottom: 8, child: _zoomBar(p)),
                  if (widget.onFull != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: _round(
                        const ValueKey('markup-full'),
                        Icons.open_in_full_rounded,
                        'Full screen',
                        widget.onFull!,
                        p,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _round(
    Key key,
    IconData icon,
    String label,
    VoidCallback onTap,
    MarkupPalette p,
  ) => Tooltip(
    message: label,
    child: Material(
      color: p.hot,
      shape: const CircleBorder(),
      child: InkWell(
        key: key,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Icon(icon, color: p.onHot, size: 21),
        ),
      ),
    ),
  );

  Widget _zoomBar(MarkupPalette p) {
    Widget b(String key, IconData icon, String label, double f) => IconButton(
      key: ValueKey(key),
      tooltip: label,
      icon: Icon(icon, color: p.text, size: 20),
      onPressed: () => _zoomBy(f),
    );
    return Material(
      color: p.sheet,
      elevation: 2,
      shape: const StadiumBorder(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          b('zoom-out', Icons.remove_rounded, 'Zoom out', 1 / 1.4),
          Text(
            '${(_zoom * 100).round()}%',
            style: TextStyle(
              color: p.text,
              fontFamily: p.font,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          b('zoom-in', Icons.add_rounded, 'Zoom in', 1.4),
        ],
      ),
    );
  }
}

/// A pan that takes the touch right away (else the page would scroll).
class _DrawPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Two rows of named tools; Shapes opens the shape picker above them.
class MarkupTools extends StatelessWidget {
  const MarkupTools({
    super.key,
    required this.controller,
    required this.palette,
  });
  final MarkupController controller;
  final MarkupPalette palette;

  void _pick(MarkTool t) {
    controller.tool = t;
    if (shapeTools.contains(t)) controller.shape = t;
    controller.notify();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final p = palette;
    final shapes = shapeTools.contains(c.tool);

    Widget button(
      String key,
      IconData icon,
      String label, {
      bool on = false,
      bool enabled = true,
      bool tile = false,
      required VoidCallback onTap,
    }) {
      final ink = on ? p.onHot : p.text;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            key: ValueKey(key),
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: on
                    ? p.hot
                    : tile
                    ? p.chip
                    : p.hot.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Opacity(
                opacity: enabled ? 1 : 0.35,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 22, color: ink),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: TextStyle(
                          color: ink,
                          fontFamily: p.font,
                          fontSize: 12,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget tool(MarkTool t, IconData icon, String label, {bool tile = false}) =>
        button(
          'tool-${t.name}',
          icon,
          label,
          on: c.tool == t,
          tile: tile,
          onTap: () => _pick(t),
        );

    return Column(
      key: const ValueKey('markup-tools'),
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: !shapes
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    key: const ValueKey('shape-picker'),
                    children: [
                      tool(
                        MarkTool.star,
                        Icons.star_outline_rounded,
                        'Star',
                        tile: true,
                      ),
                      tool(
                        MarkTool.rect,
                        Icons.rectangle_outlined,
                        'Rectangle',
                        tile: true,
                      ),
                      tool(
                        MarkTool.circle,
                        Icons.circle_outlined,
                        'Circle',
                        tile: true,
                      ),
                      tool(
                        MarkTool.arrow,
                        Icons.north_east_rounded,
                        'Arrow',
                        tile: true,
                      ),
                      tool(
                        MarkTool.line,
                        Icons.horizontal_rule_rounded,
                        'Line',
                        tile: true,
                      ),
                    ],
                  ),
                ),
        ),
        Row(
          children: [
            tool(MarkTool.pen, Icons.edit_outlined, 'Pen'),
            tool(MarkTool.highlight, Icons.border_color_rounded, 'Highlight'),
            tool(MarkTool.eraser, Icons.auto_fix_normal_rounded, 'Eraser'),
            button(
              'tool-shapes',
              Icons.category_outlined,
              'Shapes',
              on: shapes,
              onTap: () => _pick(c.shape),
            ),
            tool(MarkTool.touch, Icons.touch_app_outlined, 'Touch'),
          ],
        ),
        Row(
          children: [
            tool(MarkTool.text, Icons.sticky_note_2_outlined, 'Note'),
            tool(MarkTool.blur, Icons.blur_on_rounded, 'Blur'),
            tool(MarkTool.zoom, Icons.zoom_in_rounded, 'Zoom'),
            button(
              'tool-undo',
              Icons.undo_rounded,
              'Undo',
              enabled: c.canUndo,
              onTap: c.undo,
            ),
            button(
              'tool-redo',
              Icons.redo_rounded,
              'Redo',
              enabled: c.canRedo,
              onTap: c.redo,
            ),
          ],
        ),
      ],
    );
  }
}

/// The same picture and tools, filling the screen. Marks are shared, so
/// closing it keeps everything.
Future<void> openFullMarkup(
  BuildContext context,
  MarkupController c,
  MarkupPalette p,
) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => FullMarkupPage(controller: c, palette: p),
  ),
);

class FullMarkupPage extends StatelessWidget {
  const FullMarkupPage({
    super.key,
    required this.controller,
    required this.palette,
  });
  final MarkupController controller;
  final MarkupPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Scaffold(
      key: const ValueKey('markup-full-page'),
      backgroundColor: p.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            children: [
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) {
                  final scroll = controller.tool == MarkTool.zoom;
                  return Row(
                    children: [
                      IconButton(
                        key: const ValueKey('markup-shrink'),
                        tooltip: 'Back to the report',
                        icon: Icon(
                          Icons.close_fullscreen_rounded,
                          color: p.text,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Text(
                          'Mark up',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.text,
                            fontFamily: p.font,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('markup-hand'),
                        tooltip: scroll ? 'Draw' : 'Scroll without drawing',
                        isSelected: scroll,
                        style: IconButton.styleFrom(
                          backgroundColor: scroll ? p.hot : p.chip,
                        ),
                        icon: Icon(
                          Icons.pan_tool_outlined,
                          size: 20,
                          color: scroll ? p.onHot : p.text,
                        ),
                        onPressed: () {
                          controller.tool = scroll
                              ? MarkTool.pen
                              : MarkTool.zoom;
                          controller.notify();
                        },
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        key: const ValueKey('markup-full-done'),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.hot,
                          foregroundColor: p.onHot,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Expanded(
                child: MarkupBoard(
                  controller: controller,
                  palette: p,
                  full: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
