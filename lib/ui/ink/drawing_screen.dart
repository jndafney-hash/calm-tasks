import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ink.dart';
import '../store_scope.dart';
import 'ink_painter.dart';

/// Ink colors: the usual pen colors plus a few brights.
const inkColors = <int>[
  0xFF1F2430, // ink black
  0xFF2F5D9C, // blue
  0xFFC0392B, // red
  0xFF2E8B57, // green
  0xFF7E57C2, // purple
  0xFFE67E22, // orange
  0xFF8D6E63, // brown
  0xFFFFD400, // yellow (good for the highlighter)
  0xFF4DD0E1, // cyan
  0xFFF48FB1, // pink
];

const _widths = <InkTool, List<double>>{
  InkTool.pen: [3, 6, 11],
  InkTool.pencil: [2.5, 5, 9],
  InkTool.highlighter: [18, 30, 46],
};

/// Draw or handwrite on a page saved at [path] (strokes JSON). With a
/// [background] (a PDF page) the page is that image's shape and doesn't
/// grow. Saves as you go and on leaving.
class DrawingScreen extends StatefulWidget {
  const DrawingScreen({
    super.key,
    required this.path,
    this.background,
    this.title = 'Drawing',
  });

  final String path;
  final ui.Image? background;
  final String title;

  static Route<bool> route(
    String path, {
    ui.Image? background,
    String title = 'Drawing',
  }) => MaterialPageRoute(
    builder: (_) =>
        DrawingScreen(path: path, background: background, title: title),
  );

  @override
  State<DrawingScreen> createState() => _DrawingScreenState();
}

class _DrawingScreenState extends State<DrawingScreen> {
  late InkPage _page = InkPreview.read(widget.path);
  final _undo = <InkPage>[];
  final _redo = <InkPage>[];

  var _tool = InkTool.pen;
  var _erasing = false;
  final _color = <InkTool, int>{
    InkTool.pen: inkColors[0],
    InkTool.pencil: inkColors[0],
    InkTool.highlighter: inkColors[7],
  };
  final _width = <InkTool, double>{
    InkTool.pen: 6,
    InkTool.pencil: 5,
    InkTool.highlighter: 30,
  };

  /// Only a stylus draws; fingers scroll. Turns on by itself the first
  /// time a stylus touches the page.
  var _penOnly = false;
  var _sawStylus = false;

  // Pointers on the page and what they're doing.
  final _down = <int, Offset>{};
  int? _drawer;
  var _livePts = <InkPoint>[];
  Stroke? _live;
  var _liveStarted = DateTime(0);
  Offset? _eraserAt;
  InkPage? _beforeErase;

  /// Scrolled down this far, in page units.
  var _top = 0.0;
  var _scale = 1.0;
  var _visible = 1000.0;

  var _changed = false;
  Timer? _saveTimer;

  double get _pageHeight {
    final b = widget.background;
    if (b != null) return InkPage.pageWidth * b.height / b.width;
    return math.max(_page.height, _top + _visible);
  }

  @override
  void initState() {
    super.initState();
    _penOnly =
        StoreScope.read(context).pref('ink_pen_only') == 'yes' &&
        widget.background == null;
    _sawStylus = _penOnly;
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_changed) _writeNow();
    super.dispose();
  }

  void _writeNow() {
    try {
      File(widget.path).writeAsStringSync(_page.toJsonString());
      inkEdits.value++;
    } catch (e) {
      debugPrint('save drawing failed: $e');
    }
  }

  void _commit(InkPage next, {InkPage? before}) {
    _undo.add(before ?? _page);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    _page = next;
    _changed = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _writeNow);
  }

  InkPoint _toPage(Offset local, PointerEvent e) {
    final min = e.pressureMin, max = e.pressureMax;
    final p =
        e.kind == PointerDeviceKind.stylus ||
            e.kind == PointerDeviceKind.invertedStylus
        ? (max > min ? ((e.pressure - min) / (max - min)).clamp(0.0, 1.0) : 0.5)
        : 0.5;
    return InkPoint(local.dx / _scale, local.dy / _scale + _top, p);
  }

  bool _isStylus(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus ||
      e.kind == PointerDeviceKind.invertedStylus;

  void _onDown(PointerDownEvent e) {
    _down[e.pointer] = e.localPosition;
    if (_isStylus(e) && !_sawStylus) {
      _sawStylus = true;
      if (widget.background == null) {
        setState(() => _penOnly = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pen found: now only the pen draws, fingers scroll'),
          ),
        );
      }
    }
    final fingerScrolls = _penOnly && !_isStylus(e);
    if (fingerScrolls) return;
    if (_drawer != null) {
      // A second finger: that was a scroll, not a stroke.
      if (DateTime.now().difference(_liveStarted).inMilliseconds < 400) {
        _cancelStroke();
      }
      return;
    }
    if (_down.length > 1) return;
    _drawer = e.pointer;
    _liveStarted = DateTime.now();
    final pt = _toPage(e.localPosition, e);
    final erase = _erasing || e.kind == PointerDeviceKind.invertedStylus;
    if (erase) {
      _beforeErase = _page;
      _eraseAt(pt);
    } else {
      _livePts = [pt];
      _live = Stroke(
        tool: _tool,
        color: _color[_tool]!,
        width: _width[_tool]!,
        points: _livePts,
      );
    }
    setState(() {});
  }

  void _onMove(PointerMoveEvent e) {
    final last = _down[e.pointer];
    _down[e.pointer] = e.localPosition;
    if (e.pointer == _drawer) {
      final pt = _toPage(e.localPosition, e);
      if (_live != null) {
        _livePts = [..._livePts, pt];
        _live = _live!.withPoints(_livePts);
        // Writing near the bottom: more page.
        if (widget.background == null && pt.y > _page.height - 300) {
          _page = _page.copyWith(height: _page.height + 800);
        }
      } else {
        _eraseAt(pt);
      }
      setState(() {});
      return;
    }
    // Scrolling: a finger when only the pen draws, or two fingers.
    if (last == null) return;
    final scrolling = (_penOnly && !_isStylus(e)) || _down.length > 1;
    if (!scrolling) return;
    final dy = (e.localPosition.dy - last.dy) / _scale / _down.length;
    setState(() {
      _top = (_top - dy).clamp(0.0, math.max(0.0, _pageHeight - _visible));
    });
  }

  void _onUp(PointerEvent e) {
    _down.remove(e.pointer);
    if (e.pointer != _drawer) return;
    _drawer = null;
    if (_live != null) {
      final s = _live!.withPoints(thinPoints(_livePts));
      _live = null;
      _livePts = [];
      _commit(_page.copyWith(strokes: [..._page.strokes, s]));
    } else if (_beforeErase != null) {
      if (!identical(_beforeErase, _page)) {
        final now = _page;
        _page = _beforeErase!;
        _commit(now);
      }
      _beforeErase = null;
      _eraserAt = null;
    }
    setState(() {});
  }

  void _cancelStroke() {
    _drawer = null;
    _live = null;
    _livePts = [];
    if (_beforeErase != null) {
      _page = _beforeErase!;
      _beforeErase = null;
    }
    _eraserAt = null;
  }

  void _eraseAt(InkPoint pt) {
    _eraserAt = Offset(pt.x, pt.y);
    _page = _page.erase(pt.x, pt.y, eraserRadius);
  }

  void _doUndo() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_page);
      _page = _undo.removeLast();
      _changed = true;
    });
    _writeSoon();
  }

  void _doRedo() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_page);
      _page = _redo.removeLast();
      _changed = true;
    });
    _writeSoon();
  }

  void _writeSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _writeNow);
  }

  Future<void> _clear() async {
    if (_page.isEmpty) return;
    setState(() => _commit(_page.copyWith(strokes: const [])));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: const Text('Page cleared'),
          action: SnackBarAction(label: 'Undo', onPressed: _doUndo),
        ),
      );
  }

  void _setPenOnly(bool on) {
    setState(() => _penOnly = on);
    StoreScope.read(context).setPref('ink_pen_only', on ? 'yes' : 'no');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: scheme.surfaceContainer,
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            IconButton(
              tooltip: 'Undo',
              onPressed: _undo.isEmpty ? null : _doUndo,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: 'Redo',
              onPressed: _redo.isEmpty ? null : _doRedo,
              icon: const Icon(Icons.redo_rounded),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                switch (v) {
                  case 'pen':
                    _setPenOnly(!_penOnly);
                  case 'clear':
                    _clear();
                  default:
                    final paper = Paper.values.byName(v);
                    setState(() => _commit(_page.copyWith(paper: paper)));
                }
              },
              itemBuilder: (_) => [
                if (widget.background == null) ...[
                  for (final (p, label) in [
                    (Paper.plain, 'Plain paper'),
                    (Paper.lined, 'Lined paper'),
                    (Paper.grid, 'Grid paper'),
                    (Paper.dots, 'Dotted paper'),
                  ])
                    CheckedPopupMenuItem(
                      value: p.name,
                      checked: _page.paper == p,
                      child: Text(label),
                    ),
                  const PopupMenuDivider(),
                ],
                CheckedPopupMenuItem(
                  value: 'pen',
                  checked: _penOnly,
                  child: const Text('Only the pen draws'),
                ),
                const PopupMenuItem(value: 'clear', child: Text('Clear page')),
              ],
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    _scale = c.maxWidth / InkPage.pageWidth;
                    _visible = c.maxHeight / _scale;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onDown,
                      onPointerMove: _onMove,
                      onPointerUp: _onUp,
                      onPointerCancel: _onUp,
                      child: CustomPaint(
                        size: Size(c.maxWidth, c.maxHeight),
                        painter: InkPainter(
                          page: _page,
                          live: _live,
                          background: widget.background,
                          top: _top,
                          eraser: _eraserAt,
                        ),
                      ),
                    );
                  },
                ),
              ),
              _ToolBar(
                tool: _erasing ? null : _tool,
                color: Color(_color[_tool]!),
                width: _width[_tool]!,
                widths: _widths[_tool]!,
                onTool: (t) => setState(() {
                  _erasing = t == null;
                  if (t != null) _tool = t;
                }),
                onColor: (c) => setState(() {
                  _color[_tool] = c;
                  _erasing = false;
                }),
                onWidth: (w) => setState(() {
                  _width[_tool] = w;
                  _erasing = false;
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolBar extends StatelessWidget {
  const _ToolBar({
    required this.tool,
    required this.color,
    required this.width,
    required this.widths,
    required this.onTool,
    required this.onColor,
    required this.onWidth,
  });

  /// null = eraser.
  final InkTool? tool;
  final Color color;
  final double width;
  final List<double> widths;
  final ValueChanged<InkTool?> onTool;
  final ValueChanged<int> onColor;
  final ValueChanged<double> onWidth;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget toolButton(InkTool? t, IconData icon, String label) {
      final on = tool == t;
      return IconButton(
        tooltip: label,
        isSelected: on,
        style: IconButton.styleFrom(
          backgroundColor: on ? scheme.primaryContainer : null,
          foregroundColor: on ? scheme.onPrimaryContainer : scheme.onSurface,
        ),
        onPressed: () => onTool(t),
        icon: Icon(icon),
      );
    }

    return Material(
      color: scheme.surfaceContainerLowest,
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                toolButton(InkTool.pen, Icons.edit_rounded, 'Pen'),
                toolButton(InkTool.pencil, Icons.create_outlined, 'Pencil'),
                toolButton(
                  InkTool.highlighter,
                  Icons.format_paint_rounded,
                  'Highlighter',
                ),
                toolButton(null, Icons.auto_fix_normal_rounded, 'Eraser'),
                const Spacer(),
                for (final w in widths)
                  Semantics(
                    button: true,
                    selected: w == width && tool != null,
                    label: 'Size ${widths.indexOf(w) + 1}',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => onWidth(w),
                      child: Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: w == width && tool != null
                            ? BoxDecoration(
                                shape: BoxShape.circle,
                                color: scheme.surfaceContainerHigh,
                              )
                            : null,
                        child: Container(
                          width: 6 + widths.indexOf(w) * 6.0,
                          height: 6 + widths.indexOf(w) * 6.0,
                          decoration: BoxDecoration(
                            color: tool == null ? scheme.outline : color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final c in inkColors)
                    Semantics(
                      button: true,
                      selected: Color(c) == color,
                      label: 'Color',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => onColor(c),
                        child: Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: Color(c) == color ? 28 : 22,
                            height: Color(c) == color ? 28 : 22,
                            decoration: BoxDecoration(
                              color: Color(c),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Color(c) == color
                                    ? scheme.onSurface
                                    : scheme.outlineVariant,
                                width: Color(c) == color ? 2.5 : 1,
                              ),
                            ),
                          ),
                        ),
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
