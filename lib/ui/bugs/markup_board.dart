import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/bug_shortcuts.dart';
import '../../data/task_store.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import 'markup.dart';

/// Build 323: the markup board from the bug report page (pens, colors
/// with meanings, numbered marks), shared with the render page, which
/// wears the Vibe look through [MarkupPalette].

const markMeaningsPref = 'bug.meanings';

/// Build 349: what the pens mean before you change anything.
const defaultMeanings = {
  0xFFFF4D5E: 'Remove / change this',
  0xFF39E58C: 'Keep / love this',
  0xFFFF9A3C: 'Move it here',
  0xFF7FE3FF: 'Question / not sure',
};

/// Never set = the defaults; once you edit, your list is kept as is.
Map<int, String> markMeanings(TaskStore s) {
  final raw = s.pref(markMeaningsPref);
  if (raw == null || raw.isEmpty) return Map.of(defaultMeanings);
  return decodeMeanings(raw);
}

/// Build 349: pens you can add (＋ color), after the six built in.
const extraMarkColors = [
  Color(0xFFB98CFF),
  Color(0xFFFF7EC8),
  Color(0xFF2ED8C3),
  Color(0xFFB07A4F),
];

const markColorsPref = 'bug.colors';

/// Your added pens (from [extraMarkColors]).
List<Color> addedMarkColors(TaskStore s) {
  try {
    final l = jsonDecode(s.pref(markColorsPref) ?? '[]');
    return [
      for (final c in extraMarkColors)
        if (l is List && l.contains(c.toARGB32())) c,
    ];
  } on Object {
    return const [];
  }
}

List<Color> allMarkColors(TaskStore s) => [
  ...markColors,
  ...addedMarkColors(s),
];

Future<void> setAddedMarkColors(TaskStore s, List<Color> cs) =>
    s.setPref(markColorsPref, jsonEncode([for (final c in cs) c.toARGB32()]));

String colorName(Color c) => switch (c.toARGB32()) {
  0xFFFF4D5E => 'red',
  0xFFFF9A3C => 'orange',
  0xFFFFD166 => 'yellow',
  0xFF39E58C => 'green',
  0xFF7FE3FF => 'blue',
  0xFFB98CFF => 'purple',
  0xFFFF7EC8 => 'pink',
  0xFF2ED8C3 => 'teal',
  0xFFB07A4F => 'brown',
  _ => 'white',
};

/// Colors and font for the board (the bug page's own, or a Vibe look).
class MarkupPalette {
  const MarkupPalette({
    required this.bg,
    required this.panel,
    required this.sub,
    required this.text,
    required this.hot,
    required this.hot2,
    required this.chip,
    required this.sheet,
    this.onHot = Colors.white,
    this.outline,
    this.font,
    this.radius = 14,
    this.section,
    this.glow = true,
  });

  /// Soft glows behind swatches (Vibe looks); off in the light look.
  final bool glow;
  final Color bg, panel, sub, text, hot, hot2, chip, sheet, onHot;

  /// Thin glowing borders (Vibe looks).
  final Color? outline;
  final String? font;
  final double radius;

  /// Section titles ("// what the colors mean" in Terminal).
  final String Function(String)? section;

  String label(String t) => section?.call(t) ?? t.toUpperCase();

  /// Build 334: the bug report's clean light look (white, one blue
  /// accent, thin borders), no more dark arcade colors.
  static const bug = MarkupPalette(
    bg: Color(0xFFF7F8FC),
    panel: Colors.white,
    sub: Color(0xFF5F6577),
    text: Color(0xFF1D2433),
    hot: Color(0xFF2F6BFF),
    hot2: Color(0xFF5B8CFF),
    chip: Color(0xFFEEF2FF),
    sheet: Colors.white,
    outline: Color(0xFFDFE3EC),
    glow: false,
  );
}

/// The picture and its marks.
class MarkupController extends ChangeNotifier {
  ui.Image? image;
  final marks = <Mark>[];
  var tool = MarkTool.pen;
  var color = markColors.first;
  final tick = ValueNotifier(0);
  final asked = <int>{};

  void notify() => notifyListeners();

  Future<bool> load(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final f = await codec.getNextFrame();
      image = f.image;
      notifyListeners();
      return true;
    } on Object {
      return false;
    }
  }

  /// Colors used, in the order you first drew with them.
  List<Color> get used {
    final out = <Color>[];
    for (final m in marks) {
      if (m.tool == MarkTool.blur) continue;
      if (!out.contains(m.color)) out.add(m.color);
    }
    return out;
  }

  Map<int, int> get labels => {
    for (final (i, c) in used.indexed) c.toARGB32(): i + 1,
  };

  List<MarkGroup> groups(Map<int, String> meanings) => [
    for (final (i, c) in used.indexed)
      (
        number: i + 1,
        name: colorName(c),
        meaning: meanings[c.toARGB32()] ?? '',
        count: marks.where((k) => k.color == c).length,
      ),
  ];

  /// The picture with the marks (and their numbers) as a PNG file in
  /// [folder]; null with no marks.
  Future<String?> save(String folder, String name) async {
    final img = image;
    if (img == null || marks.isEmpty) return null;
    final size = Size(img.width.toDouble(), img.height.toDouble());
    final rec = ui.PictureRecorder();
    MarkupPainter(img, marks, labels: labels).paint(Canvas(rec), size);
    final out = await rec.endRecording().toImage(img.width, img.height);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    return FileVault().storeBytes(folder, name, png!.buffer.asUint8List());
  }

  @override
  void dispose() {
    tick.dispose();
    super.dispose();
  }
}

/// Canvas, tools, pen colors and "what the colors mean".
class MarkupBoard extends StatefulWidget {
  const MarkupBoard({
    super.key,
    required this.controller,
    this.palette = MarkupPalette.bug,
    this.maxHeight = 420,
    this.editing = true,
  });
  final MarkupController controller;
  final MarkupPalette palette;
  final double maxHeight;

  /// False: the marked picture and the meanings only (no tools).
  final bool editing;

  @override
  State<MarkupBoard> createState() => _MarkupBoardState();
}

class _MarkupBoardState extends State<MarkupBoard> {
  MarkupController get _c => widget.controller;
  TaskStore get _store => StoreScope.read(context);
  Map<int, String> get _meanings => markMeanings(_store);

  Future<void> _setMeaning(Color c, String m) async {
    final all = _meanings;
    if (m.trim().isEmpty) {
      all.remove(c.toARGB32());
    } else {
      all[c.toARGB32()] = m.trim();
    }
    await _store.setPref(markMeaningsPref, encodeMeanings(all));
    if (mounted) setState(() {});
  }

  /// First time a color is used (and it means nothing yet): ask.
  Future<void> _maybeAsk(Color c) async {
    final k = c.toARGB32();
    if (_meanings.containsKey(k) || !_c.asked.add(k)) return;
    await _askMeaning(c);
  }

  Future<void> _askMeaning(Color c) async {
    final p = widget.palette;
    final had = _meanings[c.toARGB32()] ?? '';
    final text = TextEditingController(
      text: meaningPicks.contains(had) ? '' : had,
    );
    var pick = meaningPicks.contains(had) ? had : '';
    final out = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.sheet,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            16,
            18,
            18 + MediaQuery.viewInsetsOf(s).bottom,
          ),
          child: Column(
            key: const ValueKey('bug-meaning-sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(radius: 11, backgroundColor: c),
                  const SizedBox(width: 10),
                  Text(
                    '${_cap(colorName(c))} means…',
                    style: TextStyle(
                      color: p.text,
                      fontFamily: p.font,
                      fontWeight: FontWeight.w800,
                      fontSize: 19,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Tap one, or write your own. It\'s remembered for next time.',
                style: TextStyle(color: p.sub, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final x in meaningPicks)
                    ChoiceChip(
                      key: ValueKey('bug-meaning-$x'),
                      label: Text(x),
                      selected: pick == x,
                      showCheckmark: false,
                      selectedColor: p.hot,
                      backgroundColor: p.chip,
                      labelStyle: TextStyle(
                        color: pick == x ? p.bg : p.text,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide.none,
                      onSelected: (_) => set(() {
                        pick = x;
                        text.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('bug-meaning-text'),
                controller: text,
                style: TextStyle(color: p.text, fontFamily: p.font),
                onChanged: (_) => set(() => pick = ''),
                decoration: InputDecoration(
                  hintText: 'Something else…',
                  hintStyle: TextStyle(color: p.sub),
                  filled: true,
                  fillColor: p.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(s),
                    child: Text('Skip', style: TextStyle(color: p.sub)),
                  ),
                  if (extraMarkColors.contains(c))
                    TextButton(
                      key: const ValueKey('pen-key-remove'),
                      onPressed: () => Navigator.pop(s, '\u0000remove'),
                      child: Text('Remove pen', style: TextStyle(color: p.sub)),
                    ),
                  const Spacer(),
                  FilledButton(
                    key: const ValueKey('bug-meaning-done'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.hot,
                      foregroundColor: p.bg,
                    ),
                    onPressed: () => Navigator.pop(
                      s,
                      text.text.trim().isNotEmpty ? text.text.trim() : pick,
                    ),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    text.dispose();
    if (out == '\u0000remove') {
      await setAddedMarkColors(_store, [
        for (final x in addedMarkColors(_store))
          if (x != c) x,
      ]);
      await _setMeaning(c, '');
      if (_c.color == c) _c.color = markColors.first;
    } else if (out != null) {
      await _setMeaning(c, out);
    }
    widget.controller.notify();
  }

  /// ＋ color: the next pen you haven't added, then what it means.
  Future<void> _addPen() async {
    final had = addedMarkColors(_store);
    final next = [
      for (final c in extraMarkColors)
        if (!had.contains(c)) c,
    ].firstOrNull;
    if (next == null) return;
    await setAddedMarkColors(_store, [...had, next]);
    setState(() => _c.color = next);
    await _askMeaning(next);
  }

  /// Build 349: every pen with what it means. Tap a meaning to rename
  /// it (and pick that pen); ＋ color adds a pen.
  Widget _penKey(MarkupPalette p, Map<int, String> meanings) {
    final all = allMarkColors(_store);
    return Column(
      key: const ValueKey('pen-key'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
          child: Text(
            p.label('Pen key · tap to rename'),
            style: TextStyle(
              color: p.sub,
              fontFamily: p.font,
              fontSize: 12,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in all)
              _keyChip(
                p,
                c,
                meanings[c.toARGB32()] ?? '',
                _c.labels[c.toARGB32()],
              ),
            if (all.length < markColors.length + extraMarkColors.length)
              ActionChip(
                key: const ValueKey('pen-key-add'),
                label: const Text('＋ color'),
                backgroundColor: p.chip,
                labelStyle: TextStyle(
                  color: p.hot,
                  fontFamily: p.font,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
                side: BorderSide(color: p.outline ?? p.chip),
                onPressed: _addPen,
              ),
          ],
        ),
      ],
    );
  }

  Widget _keyChip(MarkupPalette p, Color c, String meaning, int? number) {
    final on = _c.color == c;
    return GestureDetector(
      key: ValueKey('pen-key-${c.toARGB32()}'),
      onTap: () {
        setState(() => _c.color = c);
        _askMeaning(c);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
        decoration: BoxDecoration(
          color: p.panel,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: on ? c : (p.outline ?? p.sub.withValues(alpha: 0.3)),
            width: on ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 8,
              backgroundColor: c,
              child: number == null
                  ? null
                  : Text(
                      '$number',
                      style: TextStyle(
                        color: c.computeLuminance() > 0.5
                            ? const Color(0xFF1D2433)
                            : Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Text(
                meaning.isEmpty ? 'Tap to name' : meaning,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: meaning.isEmpty ? p.sub : p.text,
                  fontFamily: p.font,
                  fontSize: 12.5,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final img = _c.image;
    final used = _c.used;
    final meanings = markMeanings(StoreScope.of(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (img != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(p.radius + 2),
                child: FittedBox(
                  child: SizedBox(
                    width: img.width.toDouble(),
                    height: img.height.toDouble(),
                    child: widget.editing
                        ? _canvas(img)
                        : CustomPaint(
                            painter: MarkupPainter(
                              img,
                              _c.marks,
                              repaint: _c.tick,
                              labels: _c.labels,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        if (widget.editing) ...[
          const SizedBox(height: 10),
          _tools(),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (final c in allMarkColors(_store))
                GestureDetector(
                  key: ValueKey('color-${c.toARGB32()}'),
                  onTap: () => setState(() => _c.color = c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: _c.color == c ? 30 : 24,
                    height: _c.color == c ? 30 : 24,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _c.color == c
                            ? p.text
                            : p.sub.withValues(alpha: 0.35),
                        width: 2.5,
                      ),
                      boxShadow: p.outline == null || !p.glow
                          ? null
                          : [
                              BoxShadow(
                                color: c.withValues(alpha: 0.6),
                                blurRadius: 8,
                              ),
                            ],
                    ),
                  ),
                ),
            ],
          ),
          _penKey(p, meanings),
        ],
        // Drawing: the pen key says it all; done: what each number means.
        if (used.isNotEmpty && !widget.editing) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 0, 6),
            child: Text(
              p.label('What the colors mean'),
              style: TextStyle(
                color: p.sub,
                fontFamily: p.font,
                fontSize: 12,
                letterSpacing: 0.7,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final g in _c.groups(meanings))
            _meaningRow(p, used[g.number - 1], g, meanings),
        ],
      ],
    );
  }

  Widget _meaningRow(
    MarkupPalette p,
    Color c,
    MarkGroup g,
    Map<int, String> meanings,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: p.panel,
      borderRadius: BorderRadius.circular(p.radius - 2),
      child: InkWell(
        key: ValueKey('bug-meaning-row-${g.number}'),
        borderRadius: BorderRadius.circular(p.radius - 2),
        onTap: () => _askMeaning(c),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              CircleAvatar(
                radius: 10,
                backgroundColor: c,
                child: Text(
                  '${g.number}',
                  style: TextStyle(
                    color: c.computeLuminance() > 0.5
                        ? const Color(0xFF1D2433)
                        : Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  g.meaning.isEmpty ? 'Tap to say what it means' : g.meaning,
                  style: TextStyle(
                    color: g.meaning.isEmpty ? p.sub : p.text,
                    fontFamily: p.font,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                '${g.count} mark${g.count == 1 ? '' : 's'}',
                style: TextStyle(color: p.sub, fontSize: 12),
              ),
              const SizedBox(width: 8),
              Text('edit', style: TextStyle(color: p.hot, fontSize: 12)),
            ],
          ),
        ),
      ),
    ),
  );

  /// Drawing wins over scrolling the page: the pan claims the touch as
  /// soon as a finger lands on the picture (sticky notes use a tap).
  Widget _canvas(ui.Image img) {
    final paint = CustomPaint(
      painter: MarkupPainter(
        img,
        _c.marks,
        repaint: _c.tick,
        labels: _c.labels,
      ),
    );
    if (_c.tool == MarkTool.text) {
      return GestureDetector(
        key: const ValueKey('markup-canvas'),
        onTapUp: (d) => _addText(d.localPosition),
        child: paint,
      );
    }
    return RawGestureDetector(
      key: const ValueKey('markup-canvas'),
      gestures: {
        _DrawPan: GestureRecognizerFactoryWithHandlers<_DrawPan>(
          _DrawPan.new,
          (r) => r
            ..onStart = (d) {
              _c.marks.add(Mark(_c.tool, _c.color, 4, [d.localPosition]));
              setState(() {});
            }
            ..onUpdate = (d) {
              if (_c.marks.isEmpty) return;
              final m = _c.marks.last;
              if (m.tool == MarkTool.pen || m.tool == MarkTool.highlight) {
                m.points.add(d.localPosition);
              } else {
                if (m.points.length > 1) m.points.removeLast();
                m.points.add(d.localPosition);
              }
              _c.tick.value++;
            }
            ..onEnd = (_) {
              setState(() {});
              widget.controller.notify();
              if (_c.marks.isNotEmpty && _c.marks.last.tool != MarkTool.blur) {
                _maybeAsk(_c.marks.last.color);
              }
            },
        ),
      },
      child: paint,
    );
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
          maxLines: 3,
          minLines: 1,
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
    c.dispose();
    if (t == null || t.trim().isEmpty) return;
    setState(() => _c.marks.add(Mark(MarkTool.text, _c.color, 0, [at], t)));
    widget.controller.notify();
    await _maybeAsk(_c.color);
  }

  Widget _tools() {
    final p = widget.palette;
    Widget tool(MarkTool t, IconData icon, String label) {
      final on = _c.tool == t;
      return Tooltip(
        message: label,
        child: GestureDetector(
          key: ValueKey('tool-${t.name}'),
          onTap: () => setState(() => _c.tool = t),
          child: AnimatedScale(
            scale: on ? 1.12 : 1,
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: on ? LinearGradient(colors: [p.hot2, p.hot]) : null,
                color: on ? null : p.text.withValues(alpha: 0.08),
                border: p.outline == null
                    ? null
                    : Border.all(color: on ? p.hot : p.outline!, width: 1.5),
              ),
              child: Icon(icon, color: on ? p.onHot : p.text, size: 20),
            ),
          ),
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        tool(MarkTool.pen, Icons.edit_rounded, 'Pen'),
        tool(MarkTool.highlight, Icons.highlight_rounded, 'Highlighter'),
        tool(MarkTool.arrow, Icons.north_east_rounded, 'Arrow'),
        tool(MarkTool.circle, Icons.circle_outlined, 'Circle'),
        tool(MarkTool.text, Icons.sticky_note_2_outlined, 'Sticky note'),
        tool(MarkTool.blur, Icons.blur_on_rounded, 'Blur'),
        Tooltip(
          message: 'Undo',
          child: GestureDetector(
            key: const ValueKey('tool-undo'),
            onTap: _c.marks.isEmpty
                ? null
                : () {
                    setState(() => _c.marks.removeLast());
                    widget.controller.notify();
                  },
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: p.text.withValues(alpha: 0.08),
              ),
              child: Icon(
                Icons.undo_rounded,
                color: p.text.withValues(alpha: _c.marks.isEmpty ? 0.3 : 1),
                size: 20,
              ),
            ),
          ),
        ),
      ],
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

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
