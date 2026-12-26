import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import '../../core/bug_shortcuts.dart';
import '../../data/task_store.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import 'markup.dart';
import 'markup_canvas.dart';
import 'pen_key.dart';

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

/// Build 378: the purple pen means Redesign until you take it away.
const redesignPen = Color(0xFFB98CFF);
const _redesignPref = 'bug.redesign';
bool _hasRedesign(TaskStore s) => s.pref(_redesignPref) != 'off';

/// Never set = the defaults; once you edit, your list is kept as is.
Map<int, String> markMeanings(TaskStore s) {
  final raw = s.pref(markMeaningsPref);
  final m = raw == null || raw.isEmpty
      ? Map.of(defaultMeanings)
      : decodeMeanings(raw);
  if (_hasRedesign(s)) {
    m.putIfAbsent(redesignPen.toARGB32(), () => 'Redesign');
  }
  return m;
}

/// Saves what pen [c] means ('' = nothing yet).
Future<void> setMarkMeaning(TaskStore s, Color c, String m) async {
  final all = markMeanings(s);
  if (m.trim().isEmpty) {
    all.remove(c.toARGB32());
  } else {
    all[c.toARGB32()] = m.trim();
  }
  await s.setPref(markMeaningsPref, encodeMeanings(all));
}

/// Takes an added pen away, with its meaning.
Future<void> removeMarkPen(TaskStore s, Color c) async {
  if (c == redesignPen) await s.setPref(_redesignPref, 'off');
  await setAddedMarkColors(s, [
    for (final x in addedMarkColors(s))
      if (x != c) x,
  ]);
  await setMarkMeaning(s, c, '');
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
        if ((l is List && l.contains(c.toARGB32())) ||
            (c == redesignPen && _hasRedesign(s)))
          c,
    ];
  } on Object {
    return [if (_hasRedesign(s)) redesignPen];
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

  /// Build 378: the shape the Shapes button draws.
  var shape = MarkTool.rect;

  final _undo = <List<Mark>>[];
  final _redo = <List<Mark>>[];
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void notify() => notifyListeners();

  /// Call before changing [marks]: Undo comes back to here.
  void checkpoint() {
    _undo.add([...marks]);
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
  }

  void _show(List<Mark> l) {
    marks
      ..clear()
      ..addAll(l);
    tick.value++;
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add([...marks]);
    _show(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add([...marks]);
    _show(_redo.removeLast());
  }

  /// Drops the mark being drawn (a second finger landed: it's a pinch).
  void cancelLast() {
    if (_undo.isNotEmpty) _show(_undo.removeLast());
  }

  /// Marks kept with a draft.
  void restore(List<Mark> l) => _show(l);

  /// The touch points, in number order.
  List<Mark> get touchMarks => [
    for (final m in marks)
      if (m.tool == MarkTool.touch) m,
  ];
  List<TouchPoint> get touches => [
    for (final m in touchMarks) m.touch ?? const TouchPoint(),
  ];

  /// The scale marks are drawn at (the painter's `k`).
  double get unit => (image?.width ?? 400) / 400;

  /// The touch point under [p] (its place in [marks]), or -1.
  int touchAt(Offset p) => marks.lastIndexWhere(
    (m) =>
        m.tool == MarkTool.touch &&
        (m.points.first - p).distance <= 30 * unit,
  );

  /// The top mark under [p] (its place in [marks]), or -1.
  int markAt(Offset p) => marks.lastIndexWhere((m) => _hits(m, p));

  bool _hits(Mark m, Offset p) {
    if (m.points.isEmpty) return false;
    final r = 14 * unit;
    final line = [for (final q in m.points) (q.dx, q.dy)];
    bool edge(List<Offset> corners) => nearLine(
      [for (final q in corners) (q.dx, q.dy), (corners.first.dx, corners.first.dy)],
      p.dx,
      p.dy,
      r,
    );
    return switch (m.tool) {
      MarkTool.touch => (m.points.first - p).distance <= 28 * unit,
      MarkTool.blur => m.box.inflate(r).contains(p),
      MarkTool.text => Rect.fromLTWH(
        m.points.first.dx,
        m.points.first.dy,
        ((m.text?.length ?? 0) * 8.5 + 16).clamp(30, 240) * unit,
        36 * unit,
      ).inflate(r / 2).contains(p),
      MarkTool.rect => edge([
        m.box.topLeft,
        m.box.topRight,
        m.box.bottomRight,
        m.box.bottomLeft,
      ]),
      MarkTool.circle || MarkTool.star => edge([
        for (var i = 0; i < 20; i++)
          Offset(
            m.box.center.dx + m.box.width / 2 * math.cos(i * math.pi / 10),
            m.box.center.dy + m.box.height / 2 * math.sin(i * math.pi / 10),
          ),
      ]),
      _ => nearLine(line, p.dx, p.dy, r + m.width * unit),
    };
  }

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
      if (m.tool == MarkTool.blur || m.tool == MarkTool.touch) continue;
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
        count: marks
            .where((k) => k.color == c && k.tool != MarkTool.touch)
            .length,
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
    this.full = false,
  });

  /// Build 378: fills the space it's given (the full screen page).
  final bool full;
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

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  @override
  void didUpdateWidget(MarkupBoard old) {
    super.didUpdateWidget(old);
    if (old.controller == widget.controller) return;
    old.controller.removeListener(_changed);
    _c.addListener(_changed);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  Future<void> _setMeaning(Color c, String m) async {
    await setMarkMeaning(_store, c, m);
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
                    '${capFirst(colorName(c))} means…',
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
      await removeMarkPen(_store, c);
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
          child: Row(
            children: [
              Expanded(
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
              // Build 378: every pen on one page.
              GestureDetector(
                key: const ValueKey('pen-key-edit'),
                behavior: HitTestBehavior.opaque,
                onTap: () => openPenKey(context, _c, p),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 2, 6),
                  child: Text(
                    'Edit all ›',
                    style: TextStyle(
                      color: p.hot,
                      fontFamily: p.font,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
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
        if (img != null && widget.editing)
          if (widget.full)
            Expanded(child: _canvas(p))
          else
            _canvas(p)
        else if (img != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(p.radius + 2),
                child: FittedBox(
                  child: SizedBox(
                    width: img.width.toDouble(),
                    height: img.height.toDouble(),
                    child: CustomPaint(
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
          MarkupTools(controller: _c, palette: p),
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
          if (!widget.full) _penKey(p, meanings),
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

  Widget _canvas(MarkupPalette p) => MarkupCanvas(
    key: const ValueKey('markup-view'),
    controller: _c,
    palette: p,
    maxHeight: widget.full ? null : widget.maxHeight,
    onText: _addText,
    onDrawn: _maybeAsk,
    onFull: widget.full ? null : () => openFullMarkup(context, _c, p),
  );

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
    _c.checkpoint();
    _c.marks.add(Mark(MarkTool.text, _c.color, 0, [at], t));
    widget.controller.notify();
    await _maybeAsk(_c.color);
  }
}

String capFirst(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
