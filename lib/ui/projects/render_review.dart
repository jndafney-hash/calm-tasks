import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/vibe.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'question_box.dart';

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

Future<void> openRenders(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const RendersPage()));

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
  bool _started = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  VibeRender? _render(VibeSync sync) => sync
      .rendersOf(widget.listId)
      .where((r) => r.id == widget.renderId)
      .firstOrNull;

  Future<void> _send(VibeSync sync, VibeRender r) async {
    final text = r.answerText(pick: _pick, notes: _notes.text);
    // Saved first: the answer is kept even if copying fails.
    await sync.answerRender(
      widget.listId,
      r.id,
      pick: _pick,
      notes: _notes.text,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final session = sync.sessionOf(widget.listId);
    // Back soon: check this project often for a few minutes.
    watchForAnswer(sync, widget.listId, untilChange: false);
    Navigator.of(context).maybePop();
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          duration: Duration(seconds: 4),
          content: Text('Answer copied: paste it in the chat and send'),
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

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final r = _render(sync);
    final scheme = Theme.of(context).colorScheme;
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
    }
    _started = true;
    final project = store.index.list(widget.listId)?.name ?? '';
    return Scaffold(
      key: const ValueKey('render-review'),
      appBar: AppBar(
        title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (project.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: Text(project),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            GestureDetector(
              key: const ValueKey('render-picture'),
              onTap: () => _full(r),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                    minHeight: 160,
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(color: scheme.surfaceContainerHigh),
                      ),
                      Center(
                        child: RenderPicture(
                          listId: widget.listId,
                          render: r,
                          fit: BoxFit.contain,
                        ),
                      ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            '⤢ Full screen',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (r.about.isNotEmpty) _chip(context, 'From: ${r.about}'),
                if (r.build > 0) _chip(context, 'Build ${r.build}'),
                if (r.added != null) _chip(context, _ago(r.added, store.now)),
                if (r.answered != null)
                  _chip(context, '✓ Answered ${_ago(r.answered, store.now)}'),
              ],
            ),
            if (r.options.length > 1) ...[
              const SizedBox(height: 16),
              const Text(
                'Pick one',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(height: 8),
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
                          width: w,
                          letter: VibeRender.letter(i),
                          label: o,
                          on: _pick == i,
                          onTap: () =>
                              setState(() => _pick = _pick == i ? -1 : i),
                        ),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Notes',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('render-notes'),
              controller: _notes,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: r.options.length > 1
                    ? 'Anything to change? (optional)'
                    : 'What do you think?',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const ValueKey('render-send'),
              style: FilledButton.styleFrom(
                backgroundColor: renderColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              onPressed: () => _send(sync, r),
              icon: const Icon(Icons.send_rounded),
              label: Text(r.answered == null ? 'Send to Claude' : 'Send again'),
            ),
            const SizedBox(height: 6),
            Text(
              'Copies your answer and opens the chat: paste and send.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(t, style: const TextStyle(fontSize: 11.5)),
  );
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.width,
    required this.letter,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final double width;
  final String letter;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
            color: on ? renderColor.withValues(alpha: 0.14) : scheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: on ? renderColor : scheme.outlineVariant,
              width: 2,
            ),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: renderColor.withValues(alpha: 0.25),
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
                  color: on ? renderColor : null,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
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
  const RendersPage({super.key});

  @override
  State<RendersPage> createState() => _RendersPageState();
}

class _RendersPageState extends State<RendersPage> {
  bool _answered = false;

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
    return Scaffold(
      key: const ValueKey('renders-page'),
      appBar: AppBar(title: const Text('Renders')),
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
                label: Text('Answered · ${done.length}'),
              ),
            ],
            selected: {_answered},
            onSelectionChanged: (s) => setState(() => _answered = s.first),
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                _answered
                    ? 'Renders you answer show here.'
                    : 'Nothing to review. When Claude makes a render for you, '
                          'it shows here with a blue hand.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final (id, r) in shown) _row(context, store.now, id, r),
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
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
