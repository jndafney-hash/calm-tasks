import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/bug_shortcuts.dart';
import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../bugs/bug_page.dart';
import '../bugs/markup_board.dart';
import '../store_scope.dart';
import '../widgets/keep_place.dart' show Draft;
import 'idea_flow.dart' show logRenderDecision;
import 'question_box.dart';
import 'vibe_look.dart';

/// Build 318: renders (mockups) Claude posts for you to look at, pick
/// from and answer, listed in the repo's `.calm/status.json`. Blue hand =
/// a render waits; orange hand = a question.

/// Renders waiting in [listId].
List<VibeRender> rendersWaiting(BuildContext context, int listId) =>
    VibeSync.of(StoreScope.of(context)).waitingRenders(listId);

/// The hand to show on a project: orange for a question, blue for a
/// render, null for neither.
Color? handColor(BuildContext context, int listId) {
  final k = VibeSync.of(StoreScope.of(context)).stateOf(listId)?.kind;
  return switch (k) {
    VibeKind.question => askColor,
    VibeKind.render => renderColor,
    _ => null,
  };
}

/// Tapping the hand: answer the question, or review the newest render.
Future<void> tapHand(BuildContext context, int listId) async {
  final sync = VibeSync.of(StoreScope.read(context));
  if (sync.stateOf(listId)?.kind == VibeKind.render) {
    final w = sync.waitingRenders(listId);
    if (w.isEmpty) return;
    await openRender(context, listId, w.first.id);
    return;
  }
  await answerQuestion(context, listId);
}

/// The hand badge for a project's logo (nothing if no hand).
class ProjectHand extends StatelessWidget {
  const ProjectHand({super.key, required this.listId, this.size = 24});
  final int listId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = handColor(context, listId);
    if (c == null) return const SizedBox.shrink();
    return GestureDetector(
      key: ValueKey('hand-$listId'),
      onTap: () => tapHand(context, listId),
      child: HandBadge(size: size, color: c),
    );
  }
}

Future<void> openRender(BuildContext context, int listId, String id) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RenderReviewPage(listId: listId, renderId: id),
      ),
    );

/// [decisions]: open on Decisions (answered renders + questions).
Future<void> openRenders(BuildContext context, {bool decisions = false}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RendersPage(decisions: decisions),
      ),
    );

String _ago(DateTime? t, DateTime now) {
  if (t == null) return '';
  final d = now.difference(t.toLocal());
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// The render's picture: the saved file, fetched once if needed.
class RenderPicture extends StatefulWidget {
  const RenderPicture({
    super.key,
    required this.listId,
    required this.render,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });
  final int listId;
  final VibeRender render;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  State<RenderPicture> createState() => _RenderPictureState();
}

class _RenderPictureState extends State<RenderPicture> {
  String? _path;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RenderPicture old) {
    super.didUpdateWidget(old);
    if (old.render.id != widget.render.id ||
        old.render.file != widget.render.file) {
      _load();
    }
  }

  Future<void> _load() async {
    final f = widget.render.file;
    if (f.isNotEmpty && File(f).existsSync()) {
      setState(() => _path = f);
      return;
    }
    final sync = VibeSync.of(StoreScope.read(context));
    final p = await sync.renderFile(widget.listId, widget.render.id);
    if (!mounted) return;
    setState(() {
      _path = p;
      _failed = p == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _path;
    if (p != null) {
      return Image.file(
        File(p),
        fit: widget.fit,
        cacheWidth: widget.cacheWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _blank(true),
      );
    }
    return _blank(_failed);
  }

  Widget _blank(bool failed) => ColoredBox(
    color: renderColor.withValues(alpha: 0.12),
    child: Center(
      child: failed
          ? GestureDetector(
              onTap: () {
                setState(() => _failed = false);
                _load();
              },
              child: const Text(
                'Couldn\'t load · tap to retry',
                style: TextStyle(fontSize: 12),
              ),
            )
          : const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
    ),
  );
}

/// The newest waiting render as a peek (project page, Today card).
class RenderPeek extends StatelessWidget {
  const RenderPeek({super.key, required this.listId, this.dense = false});
  final int listId;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final w = rendersWaiting(context, listId);
    if (w.isEmpty) return const SizedBox.shrink();
    final r = w.first;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFA9C8F3) : const Color(0xFF2B62B5);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final h = dense ? 52.0 : 66.0;
    return Material(
      key: ValueKey('render-box-$listId'),
      color: renderColor.withValues(alpha: dark ? 0.16 : 0.09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: renderColor.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openRender(context, listId, r.id),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: h * 1.7,
                  height: h,
                  child: RenderPicture(
                    listId: listId,
                    render: r,
                    cacheWidth: (h * 1.7 * dpr).round(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        WavingHand(size: dense ? 14 : 16, color: renderColor),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            w.length == 1
                                ? 'Render to review'
                                : renderCountText(w.length),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      r.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      [
                        if (r.options.length > 1) '${r.options.length} options',
                        _ago(r.added, store.now),
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!dense)
                FilledButton(
                  key: ValueKey('render-review-$listId'),
                  style: FilledButton.styleFrom(
                    backgroundColor: renderColor,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => openRender(context, listId, r.id),
                  child: const Text('Review'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Today: renders waiting in any project, one strip that leads to them.
class RendersStrip extends StatelessWidget {
  const RendersStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final waiting = <(int, VibeRender)>[
      for (final id in sync.links.values)
        if (store.index.list(id) case final l? when !l.archived)
          for (final r in sync.waitingRenders(id)) (id, r),
    ];
    if (waiting.isEmpty) return const SizedBox.shrink();
    final names = {
      for (final (id, _) in waiting) store.index.list(id)?.name ?? '',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Material(
        key: const ValueKey('renders-strip'),
        color: renderColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => openRenders(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                const WavingHand(size: 22, color: renderColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        renderCountText(waiting.length),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        waiting.length == 1
                            ? '${waiting.first.$2.title} · ${names.first}'
                            : names.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'Review ›',
                  style: TextStyle(
                    color: Color(0xFF2B62B5),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One render: the picture (tap for full screen, pinch to zoom), the
/// options to pick from, notes, and Send to Claude.
class RenderReviewPage extends StatefulWidget {
  const RenderReviewPage({
    super.key,
    required this.listId,
    required this.renderId,
  });
  final int listId;
  final String renderId;

  @override
  State<RenderReviewPage> createState() => _RenderReviewPageState();
}

class _RenderReviewPageState extends State<RenderReviewPage> {
  int _pick = -1;
  final _notes = TextEditingController();

  /// Build 351: mix several options, or none of these.
  bool _mixing = false;
  final _mix = <int>[];
  bool _none = false;

  /// Build 349: 👍 what's good, 👎 what to change.
  final _good = TextEditingController();
  final _bad = TextEditingController();
  Draft? _goodDraft, _badDraft;
  final _mk = MarkupController();
  bool _marking = false;
  bool _started = false;

  /// Build 330: what you typed stays with this render until you send it.
  Draft? _draft;
  String get _key => 'render.${widget.listId}.${widget.renderId}';

  @override
  void dispose() {
    _draft?.dispose();
    _goodDraft?.dispose();
    _badDraft?.dispose();
    _good.dispose();
    _bad.dispose();
    _notes.dispose();
    _mk.dispose();
    super.dispose();
  }

  VibeRender? _render(VibeSync sync) => sync
      .rendersOf(widget.listId)
      .where((r) => r.id == widget.renderId)
      .firstOrNull;

  Future<void> _send(VibeSync sync, VibeRender r) async {
    final store = sync.store;
    final text = r.answerText(
      pick: _pick,
      notes: _notes.text,
      good: _good.text,
      bad: _bad.text,
      mix: _mixing ? _mix : const [],
      none: _none,
      extra: markLines(
        note: _notes.text,
        marks: _mk.groups(markMeanings(store)),
        shortcuts: bugShortcuts(store),
        touches: _mk.touches,
      ),
    );
    final picture = await _mk.save('renders', 'marked-${r.id}.png');
    // Saved first: the answer is kept even if copying fails.
    await sync.answerRender(
      widget.listId,
      r.id,
      pick: _pick,
      notes: _notes.text,
      good: _good.text,
      bad: _bad.text,
      mix: _mixing ? [..._mix] : const [],
      none: _none,
    );
    _draft?.sent();
    _goodDraft?.sent();
    _badDraft?.sent();
    await logRenderDecision(store, widget.listId, r.id);
    unawaited(store.setQuietPref('draft.$_key.pick', ''));
    await Clipboard.setData(ClipboardData(text: text));
    // A chat link can't carry files: the marked picture goes to the top
    // of your photos, ready to attach.
    if (picture != null) await Links.toPhotos([picture]);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final session = sync.sessionOf(widget.listId);
    // Back soon: check this project often for a few minutes.
    watchForAnswer(sync, widget.listId, untilChange: false);
    Navigator.of(context).maybePop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text(
            picture == null
                ? 'Answer copied: paste it in the chat and send'
                : 'Answer copied: paste it, attach the marked picture '
                      '(first in your photos) and send',
          ),
        ),
      );
    await Links.open(
      Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
    );
  }

  void _full(VibeRender r) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (c) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(r.title),
        ),
        body: InteractiveViewer(
          maxScale: 6,
          child: Center(
            child: RenderPicture(
              key: const ValueKey('render-full'),
              listId: widget.listId,
              render: r,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    ),
  );

  /// Build 323: the page wears the Vibe look of the app's hobby.
  VibeLook _look(TaskStore store) {
    final parent = store.index.list(widget.listId)?.parentId;
    return VibeLook(
      parent == null ? VibeStyle.terminal : vibeStyleOf(store, parent),
    );
  }

  MarkupPalette _palette(VibeLook l) => MarkupPalette(
    bg: l.bottom,
    panel: l.panel,
    sub: l.sub,
    text: l.text,
    hot: l.ink,
    hot2: l.ink2,
    onHot: l.bottom,
    chip: l.panel,
    sheet: l.top,
    outline: l.classic ? null : l.border,
    font: l.readFont,
    radius: l.radius,
    section: l.classic ? null : l.section,
  );

  Future<void> _startMarking(VibeSync sync, VibeRender r) async {
    if (_mk.image == null) {
      var f = r.file;
      if (f.isEmpty || !File(f).existsSync()) {
        f = await sync.renderFile(widget.listId, r.id) ?? '';
      }
      if (f.isEmpty || !await _mk.load(f)) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('The picture isn\'t loaded yet')),
        );
        return;
      }
    }
    if (mounted) setState(() => _marking = true);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final r = _render(sync);
    final l = _look(store);
    final p = _palette(l);
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This render is gone')),
      );
    }
    if (!_started && r.answered != null) {
      _started = true;
      _pick = r.pick;
      _notes.text = r.notes;
      _good.text = r.good;
      _bad.text = r.bad;
    }
    if (_draft == null) {
      _draft = Draft(store, _key, _notes);
      _goodDraft = Draft(store, '$_key.good', _good);
      _badDraft = Draft(store, '$_key.bad', _bad);
      final p = int.tryParse(store.pref('draft.$_key.pick') ?? '');
      if (p != null) _pick = p;
    }
    _started = true;
    final project = store.index.list(widget.listId)?.name ?? '';
    final glow = [
      if (!l.classic)
        Shadow(color: l.ink.withValues(alpha: 0.7), blurRadius: 12),
    ];
    final h = MediaQuery.sizeOf(context).height;
    final marked = _mk.marks.isNotEmpty;
    TextStyle body([double size = 14]) =>
        TextStyle(color: l.text, fontFamily: l.readFont, fontSize: size);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 0, 8),
      child: Text(
        l.section(t),
        style: TextStyle(
          color: l.sub,
          fontFamily: l.statusFont ?? l.bodyFont,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
          letterSpacing: 0.4,
        ),
      ),
    );
    Widget pill(String t, {bool on = false, VoidCallback? onTap, Key? key}) =>
        GestureDetector(
          key: key,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: on ? l.ink : Colors.black.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: l.ink, width: 1.5),
              boxShadow: [
                if (!l.classic)
                  BoxShadow(
                    color: l.ink.withValues(alpha: 0.4),
                    blurRadius: 10,
                  ),
              ],
            ),
            child: Text(
              t,
              style: TextStyle(
                color: on ? l.bottom : l.ink,
                fontFamily: l.readFont,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
        );
    return VibeLookScope(
      look: l,
      child: Scaffold(
        key: const ValueKey('render-review'),
        backgroundColor: l.bottom,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: l.text,
          title: Text(
            l.title(r.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: l.ink,
              fontFamily: l.headFont,
              fontWeight: FontWeight.w800,
              fontSize: 18,
              shadows: glow,
            ),
          ),
          actions: const [
            Padding(
              padding: EdgeInsets.only(right: 14),
              child: HandBadge(size: 28, color: renderColor),
            ),
          ],
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [l.top, l.bottom],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(child: VibeMotion(look: l)),
              SafeArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Text(
                      [
                        l.section('render'),
                        if (project.isNotEmpty) l.appName(project),
                        if (r.build > 0) 'build ${r.build}',
                        if (r.added != null) _ago(r.added, store.now),
                        if (r.answered != null)
                          '✓ answered ${_ago(r.answered, store.now)}',
                      ].join(' · '),
                      style: TextStyle(
                        color: l.sub,
                        fontFamily: l.statusFont ?? l.bodyFont,
                        fontSize: 12,
                      ),
                    ),
                    if (r.about.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(r.about, style: body(13).copyWith(color: l.sub)),
                    ],
                    const SizedBox(height: 10),
                    if (_marking || marked)
                      Stack(
                        children: [
                          MarkupBoard(
                            key: const ValueKey('render-markup-board'),
                            controller: _mk,
                            palette: p,
                            editing: _marking,
                            maxHeight: h * 0.5,
                          ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: pill(
                              _marking
                                  ? (l.terminal ? '✓ done' : '✓ Done')
                                  : (l.terminal ? '✎ mark up' : '✎ Mark up'),
                              on: _marking,
                              key: const ValueKey('render-markup'),
                              onTap: () => setState(() => _marking = !_marking),
                            ),
                          ),
                        ],
                      )
                    else
                      GestureDetector(
                        key: const ValueKey('render-picture'),
                        onTap: () => _full(r),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(l.radius + 2),
                            border: Border.all(color: l.border, width: 1.5),
                            boxShadow: [
                              if (!l.classic)
                                BoxShadow(
                                  color: l.ink.withValues(alpha: 0.18),
                                  blurRadius: 18,
                                ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(l.radius),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: h * 0.5,
                                minHeight: 160,
                              ),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ColoredBox(
                                      color: Colors.black.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                  Center(
                                    child: RenderPicture(
                                      listId: widget.listId,
                                      render: r,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  Positioned(
                                    left: 8,
                                    bottom: 8,
                                    child: pill(
                                      l.terminal ? '⤢ full' : '⤢ Full screen',
                                      onTap: () => _full(r),
                                    ),
                                  ),
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: pill(
                                      l.terminal ? '✎ mark up' : '✎ Mark up',
                                      key: const ValueKey('render-markup'),
                                      onTap: () => _startMarking(sync, r),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (r.options.length > 1) ...[
                      label('Pick one'),
                      LayoutBuilder(
                        builder: (context, c) {
                          final n = r.options.length;
                          final per = n <= 4 ? n : (n <= 6 ? 3 : 4);
                          final w = (c.maxWidth - (per - 1) * 8) / per;
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final (i, o) in r.options.indexed)
                                _Option(
                                  key: ValueKey('render-option-$i'),
                                  look: l,
                                  width: w,
                                  letter: VibeRender.letter(i),
                                  label: o,
                                  on: _mixing ? _mix.contains(i) : _pick == i,
                                  onTap: () => setState(() {
                                    _none = false;
                                    if (_mixing) {
                                      _mix.contains(i)
                                          ? _mix.remove(i)
                                          : _mix.add(i);
                                      return;
                                    }
                                    _pick = _pick == i ? -1 : i;
                                    unawaited(
                                      store.setQuietPref(
                                        'draft.$_key.pick',
                                        '$_pick',
                                      ),
                                    );
                                  }),
                                ),
                            ],
                          );
                        },
                      ),
                    ],
                    if (r.options.length > 1) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          pill(
                            _mixing
                                ? (l.terminal ? '✓ mixing' : '✓ Mixing')
                                : (l.terminal
                                      ? '+ mix several'
                                      : '＋ Mix several'),
                            on: _mixing,
                            key: const ValueKey('render-mix'),
                            onTap: () => setState(() {
                              _mixing = !_mixing;
                              _none = false;
                              _mix
                                ..clear()
                                ..addAll([if (_pick >= 0) _pick]);
                            }),
                          ),
                          pill(
                            l.terminal ? 'none-of-these' : 'None of these',
                            on: _none,
                            key: const ValueKey('render-none'),
                            onTap: () => setState(() {
                              _none = !_none;
                              if (_none) {
                                _pick = -1;
                                _mix.clear();
                              }
                            }),
                          ),
                        ],
                      ),
                    ],
                    label('What works · what to change'),
                    _feedback(
                      l,
                      key: const ValueKey('render-good'),
                      icon: '👍',
                      tint: const Color(0xFF39E58C),
                      controller: _good,
                      hint: 'Good: what to keep',
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    _feedback(
                      l,
                      key: const ValueKey('render-bad'),
                      icon: '👎',
                      tint: const Color(0xFFFF4D5E),
                      controller: _bad,
                      hint: 'Change: what to fix or drop',
                      onChanged: () => setState(() {}),
                    ),
                    label('Notes'),
                    TextField(
                      key: const ValueKey('render-notes'),
                      controller: _notes,
                      minLines: 3,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      cursorColor: l.ink,
                      cursorWidth: l.terminal ? 8 : 2,
                      style: body().copyWith(height: 1.45),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixText: l.terminal ? '> ' : null,
                        prefixStyle: body().copyWith(color: l.ink),
                        hintText: r.options.length > 1
                            ? 'Anything to change? Add a #tag if it fits'
                            : 'What do you think? Add a #tag if it fits',
                        hintStyle: body(13).copyWith(color: l.sub),
                        filled: true,
                        fillColor: Colors.black.withValues(alpha: 0.3),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(l.radius),
                          borderSide: BorderSide(color: l.border, width: 1.5),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(l.radius),
                          borderSide: BorderSide(color: l.ink, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ShortcutChips(
                      note: _notes,
                      palette: p,
                      on: l.ink2,
                      ink: l.ink2,
                      onChanged: () => setState(() {}),
                    ),
                    const SizedBox(height: 20),
                    _SendButton(
                      look: l,
                      label: r.answered == null
                          ? (l.terminal
                                ? '\$ send-to-claude'
                                : 'Send to Claude')
                          : (l.terminal ? '\$ send-again' : 'Send again'),
                      onTap: () => _send(sync, r),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      marked
                          ? 'Copies your answer and opens the chat; the marked '
                                'picture goes to the top of your photos to attach.'
                          : 'Copies your answer and opens the chat: paste and send.',
                      textAlign: TextAlign.center,
                      style: body(12).copyWith(color: l.sub),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Build 349: one 👍 / 👎 box.
Widget _feedback(
  VibeLook l, {
  required Key key,
  required String icon,
  required Color tint,
  required TextEditingController controller,
  required String hint,
  required VoidCallback onChanged,
}) => TextField(
  key: key,
  controller: controller,
  minLines: 1,
  maxLines: 5,
  textCapitalization: TextCapitalization.sentences,
  cursorColor: l.ink,
  style: TextStyle(color: l.text, fontFamily: l.readFont, fontSize: 14),
  onChanged: (_) => onChanged(),
  decoration: InputDecoration(
    isDense: true,
    prefixIcon: Padding(
      padding: const EdgeInsets.only(left: 10, right: 6),
      child: Text(icon, style: const TextStyle(fontSize: 18)),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 0),
    hintText: hint,
    hintStyle: TextStyle(color: l.sub, fontFamily: l.readFont, fontSize: 13),
    filled: true,
    fillColor: tint.withValues(alpha: 0.08),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(l.radius),
      borderSide: BorderSide(color: tint.withValues(alpha: 0.45)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(l.radius),
      borderSide: BorderSide(color: tint, width: 1.5),
    ),
  ),
);

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.look,
    required this.label,
    required this.onTap,
  });
  final VibeLook look;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = look;
    final r = BorderRadius.circular(l.radius + 2);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: l.ide
              ? const LinearGradient(
                  colors: [Color(0xFFFF79C6), Color(0xFFBD93F9)],
                )
              : null,
          color: l.ide
              ? null
              : l.classic
              ? renderColor
              : l.ink.withValues(alpha: 0.12),
          border: l.terminal ? Border.all(color: l.ink, width: 1.5) : null,
          boxShadow: [
            if (!l.classic)
              BoxShadow(color: l.ink.withValues(alpha: 0.4), blurRadius: 16),
          ],
        ),
        child: InkWell(
          key: const ValueKey('render-send'),
          borderRadius: r,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: l.terminal ? l.ink : (l.ide ? l.bottom : Colors.white),
                fontFamily: l.headFont,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.look,
    required this.width,
    required this.letter,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final VibeLook look;
  final double width;
  final String letter;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = look;
    return AnimatedScale(
      scale: on ? 1.04 : 1,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            color: on ? l.ink.withValues(alpha: 0.14) : l.panel,
            borderRadius: BorderRadius.circular(l.radius),
            border: Border.all(color: on ? l.ink : l.border, width: 1.5),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: l.ink.withValues(alpha: 0.35),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Text(
                letter,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                  fontFamily: l.headFont,
                  color: on ? l.ink : l.text,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: l.readFont,
                  color: on ? l.text : l.sub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every render, every project: Waiting and Answered.
class RendersPage extends StatefulWidget {
  const RendersPage({super.key, this.decisions = false});

  /// Build 349: start on Decisions.
  final bool decisions;

  @override
  State<RendersPage> createState() => _RendersPageState();
}

class _RendersPageState extends State<RendersPage> {
  late bool _answered = widget.decisions;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final all = <(int, VibeRender)>[
      for (final id in sync.links.values)
        if (store.index.list(id) case final l? when !l.archived)
          for (final r in sync.rendersOf(id)) (id, r),
    ];
    DateTime at(VibeRender r) => r.answered ?? r.added ?? DateTime(0);
    final waiting = [
      for (final x in all)
        if (x.$2.waiting) x,
    ]..sort((a, b) => at(b.$2).compareTo(at(a.$2)));
    final done = [
      for (final x in all)
        if (!x.$2.waiting) x,
    ]..sort((a, b) => at(b.$2).compareTo(at(a.$2)));
    final shown = _answered ? done : waiting;
    // Build 349: questions you went to answer are decisions too.
    final asked = [
      if (_answered)
        for (final d in sync.questionDecisions)
          if (store.index.list(d.listId) case final l? when !l.archived)
            (d, l.name),
    ];
    final rows = <(DateTime, Widget)>[
      for (final (id, r) in shown) (at(r), _row(context, store.now, id, r)),
      for (final (d, name) in asked)
        (
          d.at,
          Padding(
            key: ValueKey('decision-q-${d.at.millisecondsSinceEpoch}'),
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                leading: const Text('❓', style: TextStyle(fontSize: 22)),
                title: Text(d.question, maxLines: 3),
                subtitle: Text(
                  '$name · answered in the chat · '
                  '${_ago(d.at, store.now)}',
                ),
              ),
            ),
          ),
        ),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return Scaffold(
      key: const ValueKey('renders-page'),
      appBar: AppBar(
        title: Text(_answered ? 'Decisions · all apps' : 'Renders · all apps'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                label: Text('Waiting · ${waiting.length}'),
              ),
              ButtonSegment(
                value: true,
                label: Text(
                  'Decisions · ${done.length + sync.questionDecisions.length}',
                ),
              ),
            ],
            selected: {_answered},
            onSelectionChanged: (s) => setState(() => _answered = s.first),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                _answered
                    ? 'Renders and questions you answer show here.'
                    : 'Nothing to review. When Claude makes a render for you, '
                          'it shows here with a blue hand.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final (_, w) in rows) w,
        ],
      ),
    );
  }

  Widget _row(BuildContext context, DateTime now, int id, VibeRender r) {
    final store = StoreScope.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final picked = r.pick >= 0 && r.pick < r.options.length
        ? 'Picked ${VibeRender.letter(r.pick)} · ${r.options[r.pick]}'
        : '';
    final sub = r.waiting
        ? [
            store.index.list(id)?.name ?? '',
            if (r.options.length > 1) '${r.options.length} options',
            _ago(r.added, now),
          ]
        : [
            if (picked.isNotEmpty) picked,
            if (r.notes.isNotEmpty) '“${r.notes}”',
            if (picked.isEmpty && r.notes.isEmpty)
              r.closed && r.answered == null ? 'Closed in the chat' : 'Sent',
          ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('render-row-${r.id}'),
          onTap: () => openRender(context, id, r.id),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 74,
                    height: 54,
                    child: RenderPicture(
                      listId: id,
                      render: r,
                      cacheWidth: (74 * dpr).round(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        sub.where((s) => s.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (r.waiting)
                  const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: WavingHand(size: 18, color: renderColor),
                  )
                else
                  // Build 328: put an answered one back under Waiting.
                  TextButton.icon(
                    key: ValueKey('render-republish-${r.id}'),
                    style: TextButton.styleFrom(
                      foregroundColor: renderColor,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      await VibeSync.of(store).reopenRender(id, r.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text('“${r.title}” is back under Waiting'),
                          ),
                        );
                    },
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: const Text('Republish'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
