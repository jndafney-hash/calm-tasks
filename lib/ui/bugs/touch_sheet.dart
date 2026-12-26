import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/bug_marks.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'markup.dart';
import 'markup_board.dart';

const _gesturesPref = 'bug.gestures';

/// The built-in gestures, then the ones you added.
List<String> touchGesturesOf(TaskStore s) {
  try {
    final l = jsonDecode(s.pref(_gesturesPref) ?? '[]');
    return [
      ...touchGestures,
      if (l is List)
        for (final x in l)
          if (x is String && !touchGestures.contains(x)) x,
    ];
  } on Object {
    return touchGestures;
  }
}

/// What happened at touch point [mark]: what you did, what you wanted,
/// what it did. Saves as you type; Delete takes the point away.
Future<void> editTouchPoint(
  BuildContext context,
  MarkupController c,
  Mark mark,
  MarkupPalette p,
) async {
  final delete = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: p.sheet,
    builder: (_) => _TouchSheet(controller: c, mark: mark, palette: p),
  );
  if (delete == true && c.marks.contains(mark)) {
    c.checkpoint();
    c.marks.remove(mark);
  }
  c.notify();
}

class _TouchSheet extends StatefulWidget {
  const _TouchSheet({
    required this.controller,
    required this.mark,
    required this.palette,
  });
  final MarkupController controller;
  final Mark mark;
  final MarkupPalette palette;

  @override
  State<_TouchSheet> createState() => _TouchSheetState();
}

class _TouchSheetState extends State<_TouchSheet> {
  TouchPoint get _t => widget.mark.touch ?? const TouchPoint();
  late final _want = TextEditingController(text: _t.want);
  late final _got = TextEditingController(text: _t.got);

  @override
  void dispose() {
    _want.dispose();
    _got.dispose();
    super.dispose();
  }

  void _set(TouchPoint t) {
    widget.mark.touch = t;
    widget.controller.tick.value++;
  }

  Future<void> _addGesture() async {
    final store = StoreScope.read(context);
    final name = TextEditingController();
    final out = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add your own'),
        content: TextField(
          key: const ValueKey('touch-own-name'),
          controller: name,
          maxLength: 24,
          decoration: const InputDecoration(hintText: 'Pinch, shake…'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('touch-own-add'),
            onPressed: () => Navigator.pop(d, name.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    name.dispose();
    if (out == null || out.isEmpty) return;
    final mine = [
      for (final g in touchGesturesOf(store))
        if (!touchGestures.contains(g)) g,
    ];
    if (!touchGestures.contains(out) && !mine.contains(out)) {
      await store.setPref(_gesturesPref, jsonEncode([...mine, out]));
    }
    _set(_t.copyWith(gesture: out));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final store = StoreScope.of(context);
    final n = widget.controller.touchMarks.indexOf(widget.mark) + 1;
    TextStyle style(double size, [FontWeight w = FontWeight.w500]) =>
        TextStyle(
          color: p.text,
          fontFamily: p.font,
          fontSize: size,
          fontWeight: w,
        );
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(t, style: style(16, FontWeight.w700)),
    );
    Widget box(
      String key,
      TextEditingController c,
      String hint,
      ValueChanged<String> onChanged,
    ) => TextField(
      key: ValueKey(key),
      controller: c,
      minLines: 2,
      maxLines: 5,
      textCapitalization: TextCapitalization.sentences,
      style: style(15),
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: p.sub),
        filled: true,
        fillColor: p.panel,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(p.radius),
          borderSide: BorderSide(color: p.outline ?? p.sub),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(p.radius),
          borderSide: BorderSide(color: p.hot, width: 1.5),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        key: const ValueKey('touch-sheet'),
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Touch point $n', style: style(21, FontWeight.w800)),
            label('What did you do?'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in touchGesturesOf(store))
                  ChoiceChip(
                    key: ValueKey('touch-$g'),
                    label: Text(g),
                    selected: _t.gesture == g,
                    showCheckmark: false,
                    color: WidgetStatePropertyAll(
                      _t.gesture == g ? p.hot : p.chip,
                    ),
                    labelStyle: TextStyle(
                      color: _t.gesture == g ? p.onHot : p.text,
                      fontFamily: p.font,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onSelected: (_) =>
                        setState(() => _set(_t.copyWith(gesture: g))),
                  ),
                ActionChip(
                  key: const ValueKey('touch-own'),
                  label: const Text('＋ Add my own'),
                  color: WidgetStatePropertyAll(p.sheet),
                  labelStyle: TextStyle(
                    color: p.hot,
                    fontFamily: p.font,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(color: p.outline ?? p.sub),
                  shape: const StadiumBorder(),
                  onPressed: _addGesture,
                ),
              ],
            ),
            label('What did you expect or want?'),
            box(
              'touch-want',
              _want,
              _t.animate ? 'How should it move?' : 'It should…',
              (v) => _set(_t.copyWith(want: v)),
            ),
            label('What actually happened?'),
            box(
              'touch-got',
              _got,
              'Instead it…',
              (v) => _set(_t.copyWith(got: v)),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('touch-delete'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.text,
                      minimumSize: const Size.fromHeight(50),
                      side: BorderSide(color: p.outline ?? p.sub),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Delete'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('touch-save'),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.hot,
                      foregroundColor: p.onHot,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
