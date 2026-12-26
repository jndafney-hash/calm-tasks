import 'package:material_ui/material_ui.dart';

import '../../core/bug_shortcuts.dart';
import '../store_scope.dart';
import 'markup.dart';
import 'markup_board.dart';

/// Build 378: every pen and what it means, on one page. Tap Edit, then a
/// shortcut or your own words; it's saved as you go.
Future<void> openPenKey(
  BuildContext context,
  MarkupController c,
  MarkupPalette p,
) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PenKeyPage(controller: c, palette: p),
    ),
  );
  c.notify();
}

class PenKeyPage extends StatefulWidget {
  const PenKeyPage({
    super.key,
    required this.controller,
    required this.palette,
  });
  final MarkupController controller;
  final MarkupPalette palette;

  @override
  State<PenKeyPage> createState() => _PenKeyPageState();
}

class _PenKeyPageState extends State<PenKeyPage> {
  final _own = TextEditingController();
  Color get _pen => widget.controller.color;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  Future<void> _mean(String m) async {
    if (m.trim().isEmpty) return;
    await setMarkMeaning(StoreScope.read(context), _pen, m);
    if (mounted) setState(() {});
  }

  void _pick(Color c) => setState(() {
    widget.controller.color = c;
    _own.clear();
  });

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final store = StoreScope.of(context);
    final meanings = markMeanings(store);
    final pens = allMarkColors(store);
    final mine = meanings[_pen.toARGB32()] ?? '';
    TextStyle style(double size, [FontWeight w = FontWeight.w500, Color? c]) =>
        TextStyle(
          color: c ?? p.text,
          fontFamily: p.font,
          fontSize: size,
          fontWeight: w,
        );
    BoxDecoration card() => BoxDecoration(
      color: p.panel,
      borderRadius: BorderRadius.circular(p.radius + 2),
      border: Border.all(color: p.outline ?? p.sub),
    );
    final next = [
      for (final c in extraMarkColors)
        if (!pens.contains(c)) c,
    ].firstOrNull;
    return Scaffold(
      key: const ValueKey('pen-key-page'),
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.text,
        surfaceTintColor: Colors.transparent,
        title: Text('Pen key', style: style(22, FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          children: [
            Text(
              'Each color has a meaning, and the meaning is sent with your '
              'report.',
              style: style(15, FontWeight.w500, p.sub),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: card(),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  for (final c in pens)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.outline ?? p.sub),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meanings[c.toARGB32()] ?? 'No meaning yet',
                                  style: style(15, FontWeight.w700),
                                ),
                                Text(
                                  capFirst(colorName(c)),
                                  style: style(13, FontWeight.w500, p.sub),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            key: ValueKey('pen-edit-${c.toARGB32()}'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c == _pen ? p.onHot : p.text,
                              backgroundColor: c == _pen ? p.hot : p.panel,
                              side: BorderSide(color: p.outline ?? p.sub),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => _pick(c),
                            child: Text(c == _pen ? 'Editing' : 'Edit'),
                          ),
                        ],
                      ),
                    ),
                  if (next != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('pen-page-add'),
                        onPressed: () async {
                          await setAddedMarkColors(store, [
                            ...addedMarkColors(store),
                            next,
                          ]);
                          _pick(next);
                        },
                        child: Text(
                          '＋ Add a color',
                          style: style(14, FontWeight.w700, p.hot),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '${capFirst(colorName(_pen))} means…',
              style: style(16, FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in meaningPicks)
                  ChoiceChip(
                    key: ValueKey('pen-means-$m'),
                    label: Text(m),
                    selected: mine == m,
                    showCheckmark: false,
                    color: WidgetStatePropertyAll(mine == m ? p.hot : p.chip),
                    labelStyle: TextStyle(
                      color: mine == m ? p.onHot : p.text,
                      fontFamily: p.font,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    onSelected: (_) => _mean(m),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('pen-own'),
              controller: _own,
              style: style(15),
              onSubmitted: _mean,
              decoration: InputDecoration(
                hintText: 'Or write your own',
                hintStyle: TextStyle(color: p.sub),
                filled: true,
                fillColor: p.panel,
                suffixIcon: IconButton(
                  key: const ValueKey('pen-own-add'),
                  tooltip: 'Use it',
                  icon: Icon(Icons.check_rounded, color: p.hot),
                  onPressed: () => _mean(_own.text),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(p.radius),
                  borderSide: BorderSide(color: p.outline ?? p.sub),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(p.radius),
                  borderSide: BorderSide(color: p.hot, width: 1.5),
                ),
              ),
            ),
            if (extraMarkColors.contains(_pen))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const ValueKey('pen-page-remove'),
                  onPressed: () async {
                    await removeMarkPen(store, _pen);
                    _pick(markColors.first);
                  },
                  child: Text(
                    'Remove this pen',
                    style: style(14, FontWeight.w600, p.sub),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Container(
              decoration: card(),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'How chat will read it',
                    style: style(15, FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    mine.isEmpty
                        ? '${capFirst(colorName(_pen))} ink (no meaning yet)'
                        : '${capFirst(colorName(_pen))} ink = $mine',
                    key: const ValueKey('pen-reads'),
                    style: style(15),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('pen-key-save'),
              style: FilledButton.styleFrom(
                backgroundColor: p.hot,
                foregroundColor: p.onHot,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () async {
                await _mean(_own.text);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save pen key'),
            ),
          ],
        ),
      ),
    );
  }
}
