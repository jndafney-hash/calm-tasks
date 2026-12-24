import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../core/page_theme.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'page_theme_ui.dart';
import 'panel_home.dart';

/// Whether [listId]'s page gets the Clay panel: it wears the clay or
/// pottery-wheel theme (its own, its name's or its hobby's).
bool showsClay(TaskStore store, int listId) {
  final m = pageThemeOf(store, listId)?.motif;
  return m == PageMotif.clay || m == PageMotif.wheel;
}

ClayData clayOf(TaskStore store, int listId) =>
    ClayData.fromJson(panelJson(store, 'clay', listId));

Future<void> saveClay(TaskStore store, int listId, ClayData d) =>
    store.setPref('clay.$listId', jsonEncode(d.toJson()));

Future<void> setPotteryMode(TaskStore store, int listId, bool on) =>
    store.setPref('clay.mode.$listId', on ? 'pottery' : 'molding');

/// The Clay page's own sections (build 251), above the usual tasks,
/// notes and files: a Molding / Pottery switch, then that mode's cards.
class ClayPanel extends StatelessWidget {
  const ClayPanel({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pottery = potteryMode(store, listId);
    final d = clayOf(store, listId);
    Future<void> save(ClayData n) => saveClay(store, listId, n);
    return Padding(
      key: ValueKey('clay-$listId'),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            key: const ValueKey('clay-mode'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('🧸 Molding')),
              ButtonSegment(value: true, label: Text('🏺 Pottery')),
            ],
            selected: {pottery},
            onSelectionChanged: (s) => setPotteryMode(store, listId, s.first),
          ),
          const SizedBox(height: 10),
          _Pieces(data: d, pottery: pottery, save: save),
          if (!pottery) ...[
            _Bake(data: d, save: save),
            _Stash(data: d, save: save),
            _Recipes(data: d, save: save),
            _Molds(data: d, save: save),
          ] else ...[
            _Skills(data: d, save: save),
            _Classes(data: d, save: save),
            _Glazes(data: d, save: save),
          ],
        ],
      ),
    );
  }
}

typedef _Save = Future<void> Function(ClayData);

/// One see-through card with a title row.
class _ClayCard extends StatelessWidget {
  const _ClayCard({
    required this.id,
    required this.title,
    required this.child,
    this.trailing,
  });
  final String id;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey('clay-card-$id'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

Widget _addButton(String id, String label, VoidCallback onTap) => TextButton(
  key: ValueKey('clay-add-$id'),
  onPressed: onTap,
  child: Text('+ $label'),
);

Future<String?> _ask(
  BuildContext context,
  String title, {
  String hint = '',
  String initial = '',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const ValueKey('clay-ask'),
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('clay-ask-ok'),
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  ).then((v) => v?.trim().isEmpty ?? true ? null : v!.trim());
}

/// A small sheet of choices; returns the index picked.
Future<int?> _choose(BuildContext context, String title, List<String> opts) =>
    showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(s).textTheme.titleMedium),
            for (final (i, o) in opts.indexed)
              ListTile(
                key: ValueKey('clay-choice-$i'),
                title: Text(o),
                onTap: () => Navigator.pop(s, i),
              ),
          ],
        ),
      ),
    );

// ── Pieces ────────────────────────────────────────────────────────────

const _pieceEmoji = ['🧩', '🐸', '🍄', '🌸', '☕', '🥣', '🏺', '💍', '🐱'];

class _Pieces extends StatelessWidget {
  const _Pieces({
    required this.data,
    required this.pottery,
    required this.save,
  });
  final ClayData data;
  final bool pottery;
  final _Save save;

  Future<void> _add(BuildContext context) async {
    final name = await _ask(
      context,
      pottery ? 'New pottery piece' : 'New piece',
      hint: pottery ? 'Speckled mug' : 'Frog earrings',
    );
    if (name == null) return;
    final emoji = _pieceEmoji[name.length % _pieceEmoji.length];
    await save(
      data.copyWith(
        pieces: [
          ...data.pieces,
          ClayPiece(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: name,
            emoji: pottery && emoji == '🧩' ? '🏺' : emoji,
            pottery: pottery,
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, ClayPiece p) async {
    final i = await _choose(context, p.name, [
      for (final s in p.stages) '${s == p.stageLabel ? '● ' : ''}$s',
      'Remove piece',
    ]);
    if (i == null) return;
    await save(
      data.copyWith(
        pieces: [
          for (final x in data.pieces)
            if (x.id != p.id)
              x
            else if (i < p.stages.length)
              x.copyWith(stage: i),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = data.piecesFor(pottery: pottery);
    final going = list.where((p) => !p.finished).length;
    final c =
        DefaultTextStyle.of(context).style.color ??
        Theme.of(context).colorScheme.onSurface;
    return _ClayCard(
      id: 'pieces',
      title: pottery ? '🏺 Pieces' : '🧩 Pieces',
      trailing: _addButton('piece', 'Piece', () => _add(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (list.isEmpty)
            Text(
              pottery
                  ? 'Track each piece from the wheel to the kiln.'
                  : 'Track each piece from idea to glaze.',
              style: const TextStyle(fontSize: 13),
            ),
          for (final p in list)
            InkWell(
              key: ValueKey('clay-piece-${p.id}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(context, p),
              // Tap the stage chip to move it one step along.
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Text(
                        p.emoji,
                        style: const TextStyle(fontSize: 17),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              for (var s = 0; s < p.stages.length; s++)
                                Container(
                                  width: 26,
                                  height: 6,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(9),
                                    color: s <= p.stage
                                        ? c.withValues(alpha: 0.7)
                                        : c.withValues(alpha: 0.12),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    ActionChip(
                      key: ValueKey('clay-next-${p.id}'),
                      label: Text(p.stageLabel),
                      visualDensity: VisualDensity.compact,
                      onPressed: p.finished
                          ? null
                          : () => save(
                              data.copyWith(
                                pieces: [
                                  for (final x in data.pieces)
                                    x.id == p.id
                                        ? x.copyWith(stage: x.stage + 1)
                                        : x,
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          if (list.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '$going going · ${(pottery ? potteryStages : moldingStages).join(' → ')}',
                style: TextStyle(fontSize: 11, color: c.withValues(alpha: 0.6)),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Bake timer ────────────────────────────────────────────────────────

class _Bake extends StatefulWidget {
  const _Bake({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  State<_Bake> createState() => _BakeState();
}

class _BakeState extends State<_Bake> {
  Timer? _tick;
  bool _rang = false;

  BakeTimer? get _t => widget.data.bake;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Bake old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Ticks once a second only while a bake runs (battery).
  void _sync() {
    final run = _t?.running ?? false;
    if (run && _tick == null) {
      _rang = false;
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final t = _t;
        if (t == null || !t.running) return _stop();
        if (t.remaining(DateTime.now()) == Duration.zero) {
          _stop();
          if (!_rang) {
            _rang = true;
            SystemSound.play(SystemSoundType.alert);
            HapticFeedback.heavyImpact();
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              SnackBar(
                content: Text(
                  '${t.label.isEmpty ? 'Bake' : t.label} is done! 🔔',
                ),
              ),
            );
          }
        }
        setState(() {});
      });
    } else if (!run) {
      _stop();
    }
  }

  void _stop() {
    _tick?.cancel();
    _tick = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _start() async {
    final d = widget.data;
    final going = [
      for (final p in d.piecesFor(pottery: false))
        if (!p.finished) p.name,
    ];
    final i = await _choose(context, 'How thick is it?', [
      '¼ inch · 15 min',
      '½ inch · 30 min',
      '¾ inch · 45 min',
      '1 inch · 60 min',
    ]);
    if (i == null) return;
    final label = going.isEmpty ? '' : going.first;
    await widget.save(
      d.copyWith(
        bake: () => BakeTimer(
          label: label,
          total: bakeTimeFor(i + 1.0),
          endsAt: DateTime.now().add(bakeTimeFor(i + 1.0)),
        ),
      ),
    );
  }

  String _fmt(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final t = _t;
    final now = DateTime.now();
    final d = widget.data;
    final accent = Theme.of(context).colorScheme.primary;
    return _ClayCard(
      id: 'bake',
      title: '⏲ Bake timer',
      trailing: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(d.brand, style: const TextStyle(fontSize: 12)),
      ),
      child: t == null
          ? Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                key: const ValueKey('clay-bake-start'),
                onPressed: _start,
                child: const Text('Start a bake'),
              ),
            )
          : Row(
              children: [
                SizedBox(
                  width: 70,
                  height: 70,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: t.total.inSeconds == 0
                              ? 0
                              : 1 -
                                    t.remaining(now).inSeconds /
                                        t.total.inSeconds,
                          strokeWidth: 7,
                          color: accent,
                          backgroundColor: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      Text(
                        _fmt(t.remaining(now)),
                        key: const ValueKey('clay-bake-left'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (t.label.isNotEmpty)
                        Text(
                          t.label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      Text(
                        t.remaining(now) == Duration.zero
                            ? 'Done! Let it cool.'
                            : '15 min per ¼ inch · dings when done',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (t.remaining(now) > Duration.zero)
                            FilledButton(
                              key: const ValueKey('clay-bake-pause'),
                              onPressed: () => widget.save(
                                d.copyWith(
                                  bake: () => t.running
                                      ? t.pause(DateTime.now())
                                      : t.resume(DateTime.now()),
                                ),
                              ),
                              child: Text(t.running ? 'Pause' : 'Resume'),
                            ),
                          OutlinedButton(
                            key: const ValueKey('clay-bake-plus'),
                            onPressed: () => widget.save(
                              d.copyWith(
                                bake: () => t.plus(
                                  const Duration(minutes: 5),
                                  DateTime.now(),
                                ),
                              ),
                            ),
                            child: const Text('+5 min'),
                          ),
                          TextButton(
                            key: const ValueKey('clay-bake-clear'),
                            onPressed: () =>
                                widget.save(d.copyWith(bake: () => null)),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ── Stash, glazes ─────────────────────────────────────────────────────

const _clayColors = <(String, int)>[
  ('Lavender', 0xFFB07CD6),
  ('Mustard', 0xFFF3B04F),
  ('Mint', 0xFF7CC4B8),
  ('Pink', 0xFFE98FB0),
  ('White', 0xFFFAFAFA),
  ('Black', 0xFF3B2A2A),
  ('Red', 0xFFD9534F),
  ('Blue', 0xFF5B8DD9),
  ('Green', 0xFF6BAA5C),
  ('Brown', 0xFF8B5A44),
  ('Oat', 0xFFD9C3A0),
  ('Gold', 0xFFD4AF37),
];

Future<(String, int)?> _pickColor(BuildContext context, String title) async {
  final i = await _choose(context, title, [
    for (final c in _clayColors) c.$1,
    'Other…',
  ]);
  if (i == null || !context.mounted) return null;
  if (i < _clayColors.length) return _clayColors[i];
  final name = await _ask(context, 'Color name');
  return name == null ? null : (name, 0xFFC9A0DC);
}

class _Dots extends StatelessWidget {
  const _Dots({required this.id, required this.items, required this.onTap});
  final String id;
  final List<ClayColor> items;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final (i, c) in items.indexed)
        InkWell(
          key: ValueKey('clay-$id-$i'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => onTap(i),
          child: SizedBox(
            width: 54,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(c.color),
                    border: c.low
                        ? Border.all(color: const Color(0xFFC0392B), width: 2.5)
                        : Border.all(color: Colors.black12),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5),
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _Stash extends StatelessWidget {
  const _Stash({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  Widget build(BuildContext context) {
    final low = data.stash.where((c) => c.low).length;
    return _ClayCard(
      id: 'stash',
      title: '🎨 Clay stash',
      trailing: _addButton('stash', 'Color', () async {
        final c = await _pickColor(context, 'Add a clay color');
        if (c != null) {
          await save(
            data.copyWith(stash: [...data.stash, ClayColor(c.$1, c.$2)]),
          );
        }
      }),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (data.stash.isEmpty)
            const Text('The colors you have.', style: TextStyle(fontSize: 13))
          else ...[
            _Dots(
              id: 'stash',
              items: data.stash,
              onTap: (i) async {
                final c = data.stash[i];
                final pick = await _choose(context, c.name, [
                  c.low ? 'I have plenty' : 'Running low',
                  'Add to Shopping',
                  'Remove',
                ]);
                if (pick == null || !context.mounted) return;
                final store = StoreScope.read(context);
                if (pick == 1) {
                  await ShoppingList.of(store).add('${c.name} clay');
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      SnackBar(
                        content: Text('${c.name} clay added to Shopping'),
                      ),
                    );
                  }
                }
                await save(
                  data.copyWith(
                    stash: [
                      for (final (j, x) in data.stash.indexed)
                        if (j != i)
                          x
                        else if (pick != 2)
                          x.copyWith(low: pick == 0 ? !x.low : x.low),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Text(
              '${data.stash.length} colors${low > 0 ? ' · $low low' : ''} · tap one for running low or Shopping',
              style: const TextStyle(fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _Glazes extends StatelessWidget {
  const _Glazes({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  Widget build(BuildContext context) => _ClayCard(
    id: 'glazes',
    title: '🧴 Glazes',
    trailing: _addButton('glaze', 'Glaze', () async {
      final name = await _ask(context, 'Glaze name', hint: 'Floating blue');
      if (name != null) {
        await save(
          data.copyWith(glazes: [...data.glazes, ClayColor(name, 0xFF8FA9C9)]),
        );
      }
    }),
    child: data.glazes.isEmpty
        ? const Text(
            'Glazes you use, with how they came out.',
            style: TextStyle(fontSize: 13),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, g) in data.glazes.indexed)
                InkWell(
                  key: ValueKey('clay-glaze-$i'),
                  onTap: () async {
                    final note = await _ask(
                      context,
                      'How did ${g.name} come out?',
                      initial: g.note,
                      hint: 'Runs on the rim, great over white',
                    );
                    if (note != null) {
                      await save(
                        data.copyWith(
                          glazes: [
                            for (final (j, x) in data.glazes.indexed)
                              j == i ? x.copyWith(note: note) : x,
                          ],
                        ),
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: g.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(
                            text: g.note.isEmpty
                                ? '  · tap to note results'
                                : '  · ${g.note}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
  );
}

// ── Recipes, molds ────────────────────────────────────────────────────

class _Recipes extends StatelessWidget {
  const _Recipes({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  Widget build(BuildContext context) => _ClayCard(
    id: 'recipes',
    title: '🧪 Color recipes',
    trailing: _addButton('recipe', 'Recipe', () async {
      final mix = await _ask(
        context,
        'What do you mix?',
        hint: '2 Mustard + 1 Mint',
      );
      if (mix == null || !context.mounted) return;
      final result = await _ask(
        context,
        'What color does it make?',
        hint: 'Sage',
      );
      if (result == null) return;
      await save(
        data.copyWith(recipes: [...data.recipes, ColorRecipe(mix, result)]),
      );
    }),
    child: data.recipes.isEmpty
        ? const Text('Mixes worth remembering.', style: TextStyle(fontSize: 13))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, r) in data.recipes.indexed)
                Padding(
                  key: ValueKey('clay-recipe-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: r.mix),
                        TextSpan(
                          text: '  =  ${r.result}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
  );
}

class _Molds extends StatelessWidget {
  const _Molds({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  Widget build(BuildContext context) => _ClayCard(
    id: 'molds',
    title: '🔷 Molds & cutters',
    trailing: _addButton('mold', 'Add', () async {
      final name = await _ask(context, 'Mold or cutter', hint: 'Daisy cutter');
      if (name != null) await save(data.copyWith(molds: [...data.molds, name]));
    }),
    child: data.molds.isEmpty
        ? const Text('What you can shape with.', style: TextStyle(fontSize: 13))
        : Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (i, m) in data.molds.indexed)
                InputChip(
                  key: ValueKey('clay-mold-$i'),
                  label: Text(m),
                  onDeleted: () => save(
                    data.copyWith(
                      molds: [
                        for (final (j, x) in data.molds.indexed)
                          if (j != i) x,
                      ],
                    ),
                  ),
                ),
            ],
          ),
  );
}

// ── Wheel skills, classes ─────────────────────────────────────────────

class _Skills extends StatelessWidget {
  const _Skills({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  @override
  Widget build(BuildContext context) {
    final bar = Theme.of(context).colorScheme.primary;
    return _ClayCard(
      id: 'skills',
      title: '🎯 Wheel skills',
      trailing: _addButton('skill', 'Skill', () async {
        final name = await _ask(context, 'New skill', hint: 'Lids');
        if (name != null && !data.skills.containsKey(name)) {
          await save(data.copyWith(skills: {...data.skills, name: 0}));
        }
      }),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in data.skillNames)
            InkWell(
              key: ValueKey('clay-skill-$s'),
              borderRadius: BorderRadius.circular(8),
              // Tap = one practice session.
              onTap: () {
                HapticFeedback.selectionClick();
                save(
                  data.copyWith(
                    skills: {...data.skills, s: (data.skills[s] ?? 0) + 1},
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(s)),
                        Text(
                          skillLabel(data.skills[s] ?? 0),
                          style: const TextStyle(fontSize: 12),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        end: ((data.skills[s] ?? 0) / skillFull).clamp(0, 1),
                      ),
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutBack,
                      builder: (_, v, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: LinearProgressIndicator(
                          value: v.clamp(0.02, 1),
                          minHeight: 7,
                          color: bar,
                          backgroundColor: bar.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Text(
            'Tap a skill after you practice it; it fills as you go.',
            style: TextStyle(fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

const _wd = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
const _mo = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

String _time(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute == 0 ? '' : ':${d.minute.toString().padLeft(2, '0')}';
  return '$h$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

class _Classes extends StatelessWidget {
  const _Classes({required this.data, required this.save});
  final ClayData data;
  final _Save save;

  Future<void> _add(BuildContext context) async {
    final title = await _ask(context, 'Class', hint: 'Wheel II · Studio 9');
    if (title == null || !context.mounted) return;
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: now,
    );
    if (day == null || !context.mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 18, minute: 30),
    );
    if (t == null || !context.mounted) return;
    final note =
        await _ask(
          context,
          'Anything to bring? (optional)',
          hint: 'Trimming tools',
        ) ??
        '';
    await save(
      data.copyWith(
        classes: [
          ...data.classes,
          ClayClass(
            title,
            DateTime(day.year, day.month, day.day, t.hour, t.minute),
            note: note,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = data.upcoming(StoreScope.read(context).now);
    return _ClayCard(
      id: 'classes',
      title: '📅 Classes',
      trailing: _addButton('class', 'Class', () => _add(context)),
      child: list.isEmpty
          ? const Text(
              'Your next classes and open studio.',
              style: TextStyle(fontSize: 13),
            )
          : Column(
              children: [
                for (final (i, c) in list.indexed)
                  Padding(
                    key: ValueKey('clay-class-$i'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                _wd[c.when.weekday - 1],
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                  color: Color(0xFF3B2219),
                                ),
                              ),
                              Text(
                                '${_mo[c.when.month - 1]} ${c.when.day}',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  color: Color(0xFF6B5244),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                [
                                  _time(c.when),
                                  if (c.note.isNotEmpty) c.note,
                                ].join(' · '),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => save(
                            data.copyWith(
                              classes: [
                                for (final x in data.classes)
                                  if (!identical(x, c)) x,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
