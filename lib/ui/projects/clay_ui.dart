import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../../platform/notifications.dart';
import '../store_scope.dart';
import 'clay_board.dart';
import 'clay_buddy.dart';
import 'clay_library.dart';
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

Future<void> saveClay(TaskStore store, int listId, ClayData d) async {
  final before = clayOf(store, listId).bake;
  await store.setPref('clay.$listId', jsonEncode(d.toJson()));
  final b = d.bake;
  // Build 328: the bake timer also counts down in the notification shade
  // and rings when it's done, even with the app closed.
  if (b?.endsAt != before?.endsAt ||
      b?.left != before?.left ||
      b?.label != before?.label) {
    final now = store.now;
    unawaited(
      Notifications.bake(
        title: b == null ? '' : '🔥 ${b.label}',
        endAt: b?.endsAt,
        paused: b == null || b.running
            ? null
            : 'Paused · ${b.remaining(now).inMinutes} min left',
        doneTitle: '🔔 Out of the oven',
        doneText: b == null ? '' : '${b.label} is done baking.',
      ),
    );
  }
}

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
    // Build 353: the whole page sits on the cutting mat (Craft mat, 2B).
    return Theme(
      data: clayTheme(context),
      child: Container(
        key: ValueKey('clay-$listId'),
        margin: const EdgeInsets.fromLTRB(10, 4, 10, 6),
        decoration: BoxDecoration(
          color: clayMat,
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: const ClayMatPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Build 328: the clay buddies take turns on the page too.
                const SizedBox(
                  key: ValueKey('clay-page-mat'),
                  child: ClayBuddyStage(height: 62),
                ),
                Row(
                  key: const ValueKey('clay-mode'),
                  children: [
                    for (final (on, label) in const [
                      (false, '🧸 Molding'),
                      (true, '🏺 Pottery'),
                    ]) ...[
                      if (on) const SizedBox(width: 6),
                      Expanded(
                        child: Material(
                          color: on == pottery
                              ? const Color(0xFFFFD36B)
                              : clayPaper,
                          borderRadius: BorderRadius.circular(3),
                          shadowColor: Colors.transparent,
                          child: InkWell(
                            onTap: () => setPotteryMode(store, listId, on),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: clayMat,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                ClayMatBoard(listId: listId, data: d, pottery: pottery),
                const SizedBox(height: 14),
                if (!pottery) ...[
                  _Bake(data: d, save: save),
                  _Library(data: d, listId: listId),
                  _Recipes(data: d, save: save),
                  _Molds(data: d, save: save),
                ] else ...[
                  _Skills(data: d, save: save),
                  _Classes(data: d, save: save),
                  _Glazes(data: d, save: save),
                ],
              ],
            ),
          ),
        ),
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
    return Container(
      key: ValueKey('clay-card-$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      // Build 353: paper on the cutting mat.
      decoration: clayPaperBox(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: 'ChakraPetch',
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    letterSpacing: 0.6,
                    color: clayMat,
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

Future<String?> clayAsk(
  BuildContext context,
  String title, {
  String hint = '',
}) => _ask(context, title, hint: hint);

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

Future<(String, int)?> pickClayColor(BuildContext c, String title) =>
    _pickColor(c, title);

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

/// The Clay Stash on the Clay page: what you have, by brand.
/// The Clay Stash card (build 355, render r-clay-today-stash 2): your
/// clay as named clay balls (finishes drawn, low ones ringed), tabs to
/// see one brand at a time, and your saved mixes.
class _Library extends StatefulWidget {
  const _Library({required this.data, required this.listId});
  final ClayData data;
  final int listId;

  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  String? _brand;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final all = [
      for (final s in data.library)
        if (s.count > 0 || s.low) s,
    ];
    // Brands you have clay of; ★ your main one first.
    final brands = <String>[];
    for (final s in all) {
      if (!brands.contains(s.brand)) brands.add(s.brand);
    }
    brands.sort(
      (a, b) => a == data.primary
          ? -1
          : b == data.primary
          ? 1
          : a.compareTo(b),
    );
    final brand = brands.contains(_brand) ? _brand : null;
    final have = [
      for (final s in all)
        if (brand == null || s.brand == brand) s,
    ];
    final sum = librarySummary(data, brand: brand);
    final lines = {for (final s in have) s.line};
    void open() =>
        Navigator.of(context).push(ClayLibraryPage.route(widget.listId));
    Widget tab(String key, String label, int n, bool on, VoidCallback tap) =>
        Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Material(
            color: on ? clayMat : const Color(0xFFEFEADC),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: ValueKey('clay-stash-brand-$key'),
              borderRadius: BorderRadius.circular(14),
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Text(
                  '$label $n',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : clayMat,
                  ),
                ),
              ),
            ),
          ),
        );
    return InkWell(
      key: const ValueKey('clay-library-card'),
      borderRadius: BorderRadius.circular(18),
      onTap: open,
      child: _ClayCard(
        id: 'library',
        title: '🎨 Clay Stash',
        trailing: TextButton(
          key: const ValueKey('clay-open-library'),
          onPressed: open,
          child: const Text('Open ›'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (all.isEmpty)
              const Text(
                'Your clay by brand and line, every color as a clay ball. '
                'Open it and tap what you have.',
                style: TextStyle(fontSize: 13),
              )
            else ...[
              if (brands.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      tab(
                        'all',
                        'All',
                        librarySummary(data).blocks,
                        brand == null,
                        () => setState(() => _brand = null),
                      ),
                      for (final b in brands)
                        tab(
                          b,
                          b == data.primary ? '★ $b' : b,
                          librarySummary(data, brand: b).blocks,
                          brand == b,
                          () => setState(() => _brand = b),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                child: Wrap(
                  key: ValueKey('clay-stash-balls-${brand ?? 'all'}'),
                  spacing: 2,
                  runSpacing: 6,
                  children: [
                    for (final c in have.take(brand == null ? 15 : 30))
                      SizedBox(
                        width: 54,
                        child: Column(
                          children: [
                            ClayBall(
                              color: Color(c.color),
                              finish: c.finish,
                              size: 30,
                              count: c.count > 1 ? c.count : 0,
                              status: c.status == ColorStatus.have
                                  ? null
                                  : c.status,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: c.status == ColorStatus.have
                                    ? clayInk
                                    : const Color(0xFFB4442C),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${sum.blocks} ${sum.blocks == 1 ? 'block' : 'blocks'} · '
                '${sum.colors} ${sum.colors == 1 ? 'color' : 'colors'}'
                '${sum.low > 0 ? ' · ${sum.low} running low' : ''}'
                '${brand == null ? ' · ★ ${data.primary}' : ' · ${lines.join(', ')}'}',
                style: const TextStyle(fontSize: 11.5),
              ),
              if (data.recipes.isNotEmpty)
                Text(
                  '🎨 ${data.recipes.length} saved '
                  '${data.recipes.length == 1 ? 'mix' : 'mixes'}',
                  style: const TextStyle(fontSize: 11.5),
                ),
            ],
          ],
        ),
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
