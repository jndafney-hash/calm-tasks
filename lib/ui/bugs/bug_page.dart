import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/bug_shortcuts.dart';
import '../../core/testrun.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/file_vault.dart';
import '../app_nav.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import 'markup.dart';

/// Build 320: the bug button opens this page: mark up the screenshot
/// (each pen color has a meaning), write a note with #shortcuts, Send.
/// Every report is saved under Bug reports; Send also copies it for
/// Claude and opens the chat, as before.

const _meaningsPref = 'bug.meanings';
const _shortcutsPref = 'bug.shortcuts';

List<BugShortcut> bugShortcuts(TaskStore s) =>
    decodeShortcuts(s.pref(_shortcutsPref));

Future<void> saveBugShortcuts(TaskStore s, List<BugShortcut> l) =>
    s.setPref(_shortcutsPref, encodeShortcuts(l));

String colorName(Color c) => switch (c.toARGB32()) {
  0xFFFF4D5E => 'red',
  0xFFFF9A3C => 'orange',
  0xFFFFD166 => 'yellow',
  0xFF39E58C => 'green',
  0xFF7FE3FF => 'blue',
  _ => 'white',
};

class BugReportPage extends StatefulWidget {
  const BugReportPage({
    super.key,
    required this.files,
    this.projectId,
    this.screen,
    this.asFeature,
  });
  final List<String> files;
  final int? projectId;
  final String? screen;
  final VoidCallback? asFeature;

  @override
  State<BugReportPage> createState() => _BugReportPageState();
}

class _BugReportPageState extends State<BugReportPage> {
  static const bg = Color(0xFF15132B);
  static const panel = Color(0xFF201D38);
  static const sub = Color(0xFFA9A4CF);
  static const hot = Color(0xFFFF9A5A);

  ui.Image? _image;
  final _marks = <Mark>[];
  var _tool = MarkTool.pen;
  var _color = markColors.first;
  final _tick = ValueNotifier(0);
  final _note = TextEditingController();
  late int? _project = widget.projectId;
  var _busy = false;
  final _asked = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.files.first).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final f = await codec.getNextFrame();
      if (mounted) setState(() => _image = f.image);
    } on Object {
      // No picture: the note still works.
    }
  }

  @override
  void dispose() {
    _tick.dispose();
    _note.dispose();
    super.dispose();
  }

  TaskStore get _store => StoreScope.read(context);

  Map<int, String> get _meanings => decodeMeanings(_store.pref(_meaningsPref));

  Future<void> _setMeaning(Color c, String m) async {
    final all = _meanings;
    if (m.trim().isEmpty) {
      all.remove(c.toARGB32());
    } else {
      all[c.toARGB32()] = m.trim();
    }
    await _store.setPref(_meaningsPref, encodeMeanings(all));
    if (mounted) setState(() {});
  }

  /// Colors used, in the order you first drew with them.
  List<Color> get _used {
    final out = <Color>[];
    for (final m in _marks) {
      if (m.tool == MarkTool.blur) continue;
      if (!out.contains(m.color)) out.add(m.color);
    }
    return out;
  }

  Map<int, int> get _labels => {
    for (final (i, c) in _used.indexed) c.toARGB32(): i + 1,
  };

  List<MarkGroup> get _groups {
    final m = _meanings;
    return [
      for (final (i, c) in _used.indexed)
        (
          number: i + 1,
          name: colorName(c),
          meaning: m[c.toARGB32()] ?? '',
          count: _marks.where((k) => k.color == c).length,
        ),
    ];
  }

  TestRun _run() => _project == null
      ? TestRun.of(_store)
      : TestRun.forProject(_store, _project!);

  List<(int?, String)> _apps() {
    final sync = VibeSync.of(_store);
    return [
      (null, 'Calm Tasks'),
      for (final e in sync.links.entries)
        if (e.key != ownRepo)
          if (_store.index.list(e.value) case final l? when !l.archived)
            (l.id, l.name),
    ];
  }

  /// First time a color is used (and it means nothing yet): ask.
  Future<void> _maybeAsk(Color c) async {
    final k = c.toARGB32();
    if (_meanings.containsKey(k) || !_asked.add(k)) return;
    await _askMeaning(c);
  }

  Future<void> _askMeaning(Color c) async {
    final had = _meanings[c.toARGB32()] ?? '';
    final text = TextEditingController(
      text: meaningPicks.contains(had) ? '' : had,
    );
    var pick = meaningPicks.contains(had) ? had : '';
    final out = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1D1A35),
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
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 19,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tap one, or write your own. It\'s remembered for next time.',
                style: TextStyle(color: sub, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in meaningPicks)
                    ChoiceChip(
                      key: ValueKey('bug-meaning-$p'),
                      label: Text(p),
                      selected: pick == p,
                      showCheckmark: false,
                      selectedColor: hot,
                      backgroundColor: const Color(0xFF2B2750),
                      labelStyle: TextStyle(
                        color: pick == p ? bg : Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      side: BorderSide.none,
                      onSelected: (_) => set(() {
                        pick = p;
                        text.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('bug-meaning-text'),
                controller: text,
                style: const TextStyle(color: Colors.white),
                onChanged: (_) => set(() => pick = ''),
                decoration: InputDecoration(
                  hintText: 'Something else…',
                  hintStyle: const TextStyle(color: sub),
                  filled: true,
                  fillColor: bg,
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
                    child: const Text('Skip', style: TextStyle(color: sub)),
                  ),
                  const Spacer(),
                  FilledButton(
                    key: const ValueKey('bug-meaning-done'),
                    style: FilledButton.styleFrom(
                      backgroundColor: hot,
                      foregroundColor: bg,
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
    if (out != null) await _setMeaning(c, out);
  }

  void _insertTag(String tag) {
    final t = _note.text;
    final add = '${t.isEmpty || t.endsWith(' ') ? '' : ' '}#$tag ';
    _note.text = t + add;
    _note.selection = TextSelection.collapsed(offset: _note.text.length);
    setState(() {});
  }

  /// The picture with your marks (and their numbers), as a new file.
  Future<List<String>> _pictures() async {
    final img = _image;
    if (img == null || _marks.isEmpty) return widget.files;
    final size = Size(img.width.toDouble(), img.height.toDouble());
    final rec = ui.PictureRecorder();
    MarkupPainter(img, _marks, labels: _labels).paint(Canvas(rec), size);
    final out = await rec.endRecording().toImage(img.width, img.height);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    final path = await FileVault().storeBytes(
      'testrun_files',
      'marked.png',
      png!.buffer.asUint8List(),
    );
    return [path, ...widget.files.skip(1)];
  }

  Future<void> _finish({required bool send}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final run = _run();
    final files = await _pictures();
    final note = _note.text.trim();
    final screen = widget.screen?.trim() ?? '';
    final full = bugReportText(
      note: note,
      marks: _groups,
      shortcuts: bugShortcuts(_store),
    );
    final key = await run.addIdea(
      note.isEmpty ? (screen.isEmpty ? 'Bug report' : 'Bug on $screen') : note,
      bug: true,
      page: screen.isEmpty ? null : screen,
      brief: IdeaBrief(
        files: files,
        now: full,
        areas: [if (screen.isNotEmpty) screen],
      ),
    );
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final store = _store;
    nav.pop();
    final idea = key == null ? null : run.ideaByKey(key);
    if (send && idea != null) {
      final ctx = appNavigator.currentContext ?? nav.context;
      if (ctx.mounted) await sendIdeas(ctx, run, [idea]);
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Saved in ${run.appName} › Test Run › Bug reports'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () async {
            await TestRun.setActive(store, run.projectId);
            await run.setKind('bugs');
            appNavigator.currentState?.push(TestRunScreen.route(tab: 1));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    final run = _run();
    final apps = _apps();
    final app = apps
        .firstWhere((a) => a.$1 == _project, orElse: () => apps.first)
        .$2;
    final shortcuts = bugShortcuts(StoreScope.of(context));
    final meanings = _meanings;
    final used = _used;
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      key: const ValueKey('bug-page'),
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: Colors.white,
        title: const Text(
          'Report a bug',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFF6F91), hot],
                ),
                borderRadius: BorderRadius.circular(99),
              ),
              child: TextButton(
                key: const ValueKey('bug-send'),
                onPressed: _busy ? null : () => _finish(send: true),
                style: TextButton.styleFrom(foregroundColor: bg),
                child: const Text(
                  'Send ›',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                PopupMenuButton<int>(
                  key: const ValueKey('bug-app'),
                  tooltip: 'Which app',
                  onSelected: (i) => setState(() => _project = apps[i].$1),
                  itemBuilder: (_) => [
                    for (final (i, a) in apps.indexed)
                      PopupMenuItem(value: i, child: Text(a.$2)),
                  ],
                  child: _chip(Text('$app ▾')),
                ),
                if (run.currentBuild > 0)
                  _chip(Text('Build ${run.currentBuild}')),
                if ((widget.screen ?? '').isNotEmpty)
                  _chip(Text(widget.screen!)),
                if (widget.files.length > 1)
                  _chip(Text('+${widget.files.length - 1} more pictures')),
              ],
            ),
            const SizedBox(height: 10),
            if (img != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: h * 0.46),
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: FittedBox(
                      child: SizedBox(
                        width: img.width.toDouble(),
                        height: img.height.toDouble(),
                        child: _canvas(img),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            _tools(),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final c in markColors)
                  GestureDetector(
                    key: ValueKey('color-${c.toARGB32()}'),
                    onTap: () => setState(() => _color = c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      width: _color == c ? 30 : 24,
                      height: _color == c ? 30 : 24,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _color == c ? Colors.white : Colors.white24,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (used.isNotEmpty) ...[
              _label('WHAT THE COLORS MEAN'),
              for (final g in _groups)
                _meaningRow(used[g.number - 1], g, meanings),
            ],
            _label('NOTE'),
            TextField(
              key: const ValueKey('bug-note'),
              controller: _note,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(color: Colors.white, height: 1.4),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'What\'s wrong? Add a #shortcut if it fits.',
                hintStyle: const TextStyle(color: sub),
                filled: true,
                fillColor: panel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final s in shortcuts)
                  _tagChip(s, on: usedShortcuts(_note.text, [s]).isNotEmpty),
                ActionChip(
                  key: const ValueKey('bug-shortcuts-edit'),
                  label: const Text('＋ shortcut'),
                  labelStyle: const TextStyle(color: Color(0xFFC9C3FF)),
                  backgroundColor: Colors.transparent,
                  side: const BorderSide(color: Color(0xFF6D67A8)),
                  shape: const StadiumBorder(),
                  onPressed: () async {
                    await openBugShortcuts(context);
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  key: const ValueKey('bug-save'),
                  onPressed: _busy ? null : () => _finish(send: false),
                  child: const Text(
                    'Save without sending',
                    style: TextStyle(color: sub),
                  ),
                ),
                const Spacer(),
                if (widget.asFeature != null)
                  TextButton(
                    key: const ValueKey('bug-as-feature'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.asFeature!();
                    },
                    child: const Text(
                      'It\'s a feature idea',
                      style: TextStyle(color: sub),
                    ),
                  ),
              ],
            ),
            const Text(
              'Saved in Bug reports · Send copies it and opens the chat',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF8F8AB8), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(99),
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontSize: 12.5,
      ),
      child: child,
    ),
  );

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 16, 0, 6),
    child: Text(
      t,
      style: const TextStyle(
        color: sub,
        fontSize: 12,
        letterSpacing: 0.7,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _meaningRow(
    Color c,
    MarkGroup g,
    Map<int, String> meanings,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: ValueKey('bug-meaning-row-${g.number}'),
        borderRadius: BorderRadius.circular(12),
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
                  style: const TextStyle(
                    color: bg,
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
                    color: g.meaning.isEmpty ? sub : Colors.white,
                    fontSize: 14,
                  ),
                ),
              ),
              Text(
                '${g.count} mark${g.count == 1 ? '' : 's'}',
                style: const TextStyle(color: sub, fontSize: 12),
              ),
              const SizedBox(width: 8),
              const Text('edit', style: TextStyle(color: hot, fontSize: 12)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tagChip(BugShortcut s, {required bool on}) => Tooltip(
    message: s.means,
    child: ActionChip(
      key: ValueKey('bug-tag-${s.tag}'),
      label: Text('#${s.tag}'),
      labelStyle: TextStyle(
        color: on ? Colors.white : const Color(0xFFC9C3FF),
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: on ? const Color(0xFF4A8FE7) : const Color(0xFF2B2750),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      onPressed: on ? null : () => _insertTag(s.tag),
    ),
  );

  /// Drawing wins over scrolling the page: the pan claims the touch as
  /// soon as a finger lands on the picture (sticky notes use a tap).
  Widget _canvas(ui.Image img) {
    final paint = CustomPaint(
      painter: MarkupPainter(img, _marks, repaint: _tick, labels: _labels),
    );
    if (_tool == MarkTool.text) {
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
              _marks.add(Mark(_tool, _color, 4, [d.localPosition]));
              setState(() {});
            }
            ..onUpdate = (d) {
              if (_marks.isEmpty) return;
              final m = _marks.last;
              if (m.tool == MarkTool.pen || m.tool == MarkTool.highlight) {
                m.points.add(d.localPosition);
              } else {
                if (m.points.length > 1) m.points.removeLast();
                m.points.add(d.localPosition);
              }
              _tick.value++;
            }
            ..onEnd = (_) {
              setState(() {});
              if (_marks.isNotEmpty && _marks.last.tool != MarkTool.blur) {
                _maybeAsk(_marks.last.color);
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
    setState(() => _marks.add(Mark(MarkTool.text, _color, 0, [at], t)));
    await _maybeAsk(_color);
  }

  Widget _tools() {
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
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: on
                    ? const LinearGradient(colors: [Color(0xFFFF6F91), hot])
                    : null,
                color: on ? null : Colors.white.withValues(alpha: 0.08),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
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
            onTap: _marks.isEmpty
                ? null
                : () => setState(() => _marks.removeLast()),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Colors.white.withValues(alpha: 0.08),
              ),
              child: Icon(
                Icons.undo_rounded,
                color: Colors.white.withValues(alpha: _marks.isEmpty ? 0.3 : 1),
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

/// Your # shortcuts: add, change, remove.
Future<void> openBugShortcuts(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const BugShortcutsPage()));

class BugShortcutsPage extends StatefulWidget {
  const BugShortcutsPage({super.key});

  @override
  State<BugShortcutsPage> createState() => _BugShortcutsPageState();
}

class _BugShortcutsPageState extends State<BugShortcutsPage> {
  Future<void> _edit([BugShortcut? s]) async {
    final store = StoreScope.read(context);
    final tag = TextEditingController(text: s?.tag ?? '');
    final means = TextEditingController(text: s?.means ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s == null ? 'New shortcut' : 'Change #${s.tag}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('shortcut-tag'),
              controller: tag,
              decoration: const InputDecoration(
                labelText: 'Shortcut',
                prefixText: '#',
              ),
            ),
            TextField(
              key: const ValueKey('shortcut-means'),
              controller: means,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'What it means'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('shortcut-save'),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final t = cleanTag(tag.text), m = means.text.trim();
    tag.dispose();
    means.dispose();
    if (ok != true || t.isEmpty || m.isEmpty) return;
    final all = bugShortcuts(store)
      ..removeWhere((x) => x.tag == t || x.tag == s?.tag);
    final at = s == null
        ? -1
        : bugShortcuts(store).indexWhere((x) => x.tag == s.tag);
    all.insert(at < 0 || at > all.length ? all.length : at, BugShortcut(t, m));
    await saveBugShortcuts(store, all);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = bugShortcuts(store);
    return Scaffold(
      key: const ValueKey('bug-shortcuts'),
      appBar: AppBar(title: const Text('# Shortcuts')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('shortcut-add'),
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add a shortcut'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(6, 0, 6, 10),
            child: Text(
              'Use these in bug report notes. Send spells out what each one '
              'means, so Claude always knows.',
            ),
          ),
          for (final s in all)
            Card(
              child: ListTile(
                key: ValueKey('shortcut-${s.tag}'),
                title: Text(
                  '#${s.tag}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(s.means),
                onTap: () => _edit(s),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () async {
                    await saveBugShortcuts(store, [
                      for (final x in all)
                        if (x.tag != s.tag) x,
                    ]);
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
