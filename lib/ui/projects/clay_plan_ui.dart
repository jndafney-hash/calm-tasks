import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../core/clay_ai.dart';
import '../../data/clay_ai_store.dart';
import '../../platform/ai_key.dart';
import '../../platform/links.dart';
import '../store_scope.dart';
import 'clay_board.dart';
import 'clay_drawing.dart';
import 'clay_ui.dart';
import 'hint_chat_screen.dart' show showAiKeySheet;

/// Build 359: ✨ "How to make this" on a piece's parts tab. Without a key
/// it shows the built-in basics for the kind of piece; "✨ Plan it with
/// Claude" fills in the parts (with shape drawings in your stash colors),
/// steps with tips and before/after drawings, tools and techniques.
class ClayPlanCard extends StatefulWidget {
  const ClayPlanCard({
    super.key,
    required this.listId,
    required this.piece,
    this.autoPlan = false,
  });
  final int listId;
  final ClayPiece piece;

  /// Start planning right away (a piece started from a picture).
  final bool autoPlan;

  @override
  State<ClayPlanCard> createState() => _ClayPlanCardState();
}

class _ClayPlanCardState extends State<ClayPlanCard> {
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.autoPlan && !widget.piece.planned) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && AiKey.has(StoreScope.read(context))) _plan(ask: false);
      });
    }
  }

  Future<void> _plan({bool ask = true}) async {
    final store = StoreScope.read(context);
    if (!AiKey.has(store)) {
      await showAiKeySheet(context);
      if (!mounted || !AiKey.has(store)) return;
    }
    if (ask) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('✨ Plan it with Claude?'),
          content: const Text(
            'Claude plans the parts, steps, tools and shapes from this '
            'piece\'s details and up to 3 inspo pictures, using your own '
            'key. Your photos and ticked steps stay.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('clay-plan-ok'),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Plan it'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final id = widget.piece.id;
    final d = clayOf(store, widget.listId);
    final p = d.pieces.where((x) => x.id == id).firstOrNull ?? widget.piece;
    final (planned, problem) = await ClayAi.plan(store, d, p);
    if (planned != null) {
      await saveClay(
        store,
        widget.listId,
        updatePiece(clayOf(store, widget.listId), id, (_) => planned),
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.piece;
    final kind = pieceKindLabel(p.kind).toLowerCase();
    return Container(
      key: const ValueKey('clay-plan-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F1FF),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0x667B5CFA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.planned ? '✨ How to make this $kind' : 'How to make this $kind',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: Color(0xFF4B32C3),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  p.blurb.isNotEmpty
                      ? p.blurb
                      : 'Built-in basics below. ✨ Claude can plan the parts, '
                            'steps and shapes to roll from your inspo pictures.',
                  key: const ValueKey('clay-plan-blurb'),
                  style: const TextStyle(fontSize: 12, height: 1.4),
                ),
              ),
              if (p.finishedLook.isNotEmpty) ...[
                const SizedBox(width: 8),
                Column(
                  children: [
                    ClayDrawing(
                      key: const ValueKey('clay-plan-finished'),
                      shapes: p.finishedLook,
                      size: 76,
                    ),
                    Text('finished look', style: clayMono(size: 8.5)),
                  ],
                ),
              ],
            ],
          ),
          if (_busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(
              key: ValueKey('clay-plan-busy'),
              color: Color(0xFF7B5CFA),
            ),
            const SizedBox(height: 4),
            Text('✨ Claude is planning… about a minute', style: clayMono()),
          ],
          if (_error case final e?) ...[
            const SizedBox(height: 6),
            Text(
              e,
              key: const ValueKey('clay-plan-error'),
              style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
            ),
          ],
          const SizedBox(height: 6),
          FilledButton.tonal(
            key: const ValueKey('clay-plan'),
            onPressed: _busy ? null : _plan,
            child: Text(p.planned ? '↻ Plan again' : '✨ Plan it with Claude'),
          ),
        ],
      ),
    );
  }
}

/// Techniques to try (✨ plan, else built in), each one a tap from being
/// a step.
class ClayTechniques extends StatelessWidget {
  const ClayTechniques({super.key, required this.listId, required this.piece});
  final int listId;
  final ClayPiece piece;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = piece;
    final list = p.techniques.isNotEmpty
        ? p.techniques
        : basicTechniques(p.kind);
    bool added(ClayTechnique t) =>
        p.steps.any((s) => s.text.toLowerCase() == t.name.toLowerCase());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 5),
          child: Text(
            p.techniques.isNotEmpty
                ? '// ✨ TECHNIQUES TO TRY'
                : '// ${pieceKindLabel(p.kind).toUpperCase()} BASICS',
            style: clayMono().copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
        ),
        for (final (i, t) in list.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                          color: clayInk,
                        ),
                      ),
                      Text(t.how, style: clayMono(size: 9.5)),
                    ],
                  ),
                ),
                added(t)
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'added ✓',
                          key: ValueKey('clay-tech-added-$i'),
                          style: clayMono(color: clayMat),
                        ),
                      )
                    : TextButton(
                        key: ValueKey('clay-tech-step-$i'),
                        onPressed: () => saveClay(
                          store,
                          listId,
                          updatePiece(
                            clayOf(store, listId),
                            p.id,
                            (x) => x.copyWith(steps: withTechnique(x.steps, t)),
                          ),
                        ),
                        child: const Text('+ step'),
                      ),
              ],
            ),
          ),
      ],
    );
  }
}

/// [steps] with [t] as a step before the first bake step still to do.
List<ClayStep> withTechnique(List<ClayStep> steps, ClayTechnique t) {
  final step = ClayStep(t.name, tip: t.how);
  final at = steps.indexWhere(
    (s) => !s.done && s.text.toLowerCase().contains('bake'),
  );
  return at < 0 ? [...steps, step] : [...steps]
    ..insert(at, step);
}

/// The inspo tab's ✨ finder: pages with pictures for each angle, found
/// by Claude with web search. Links only: they open in the browser.
class ClayFindPictures extends StatefulWidget {
  const ClayFindPictures({
    super.key,
    required this.listId,
    required this.piece,
    required this.angles,
  });
  final int listId;
  final ClayPiece piece;
  final List<String> angles;

  @override
  State<ClayFindPictures> createState() => _ClayFindPicturesState();
}

class _ClayFindPicturesState extends State<ClayFindPictures> {
  bool _busy = false;
  String? _error;

  Future<void> _find() async {
    final store = StoreScope.read(context);
    if (!AiKey.has(store)) {
      await showAiKeySheet(context);
      if (!mounted || !AiKey.has(store)) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final p = widget.piece;
    final empty = [
      for (final a in widget.angles)
        if (p.inspo[a] == null) a,
    ];
    final (found, problem) = await ClayAi.find(
      store,
      p,
      empty.isEmpty ? widget.angles : empty,
    );
    if (found != null) {
      await saveClay(
        store,
        widget.listId,
        updatePiece(
          clayOf(store, widget.listId),
          p.id,
          (x) => x.copyWith(found: {...x.found, ...found}),
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.piece;
    final angles = [
      for (final a in widget.angles)
        if (p.found[a]?.isNotEmpty == true) a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          key: const ValueKey('clay-inspo-find'),
          onPressed: _busy ? null : _find,
          icon: const Text('✨'),
          label: Text(p.found.isEmpty ? 'Find for each angle' : 'Find more'),
        ),
        if (_busy) ...[
          const SizedBox(height: 6),
          const LinearProgressIndicator(color: Color(0xFF7B5CFA)),
          Text('✨ Claude is looking…', style: clayMono()),
        ],
        if (_error case final e?)
          Text(
            e,
            key: const ValueKey('clay-find-error'),
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        if (angles.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '// ✨ FOUND PICTURES',
            style: clayMono().copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          for (final a in angles) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                a,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            for (final (i, l) in p.found[a]!.indexed)
              InkWell(
                key: ValueKey('clay-found-$a-$i'),
                onTap: () => Links.open(Uri.parse(l.url)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.open_in_new_rounded, size: 15),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${l.title} · ${Uri.parse(l.url).host}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          Text(
            'Opens in your browser. Copy the picture there, then tap the '
            'slot › Paste.',
            style: clayMono(size: 9.5),
          ),
        ],
      ],
    );
  }
}
