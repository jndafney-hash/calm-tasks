import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../data/task_store.dart';
import '../store_scope.dart';
import 'clay_library.dart';
import 'clay_drawing.dart';
import 'clay_piece_parts.dart';
import 'clay_ui.dart';

/// The Clay page's Craft mat look (build 353, render r-clay-redesign,
/// pick 2B "Mat board"): the page sits on a green cutting mat, cards are
/// paper, and pieces are paper cutouts in stage columns that slide along
/// when they move on. Tap a cutout for its piece page.
const clayMat = Color(0xFF1F6B57);
const clayMatInk = Color(0xFFD9F5EA);
const clayPaper = Color(0xFFFBF8F0);
const claySub = Color(0xFF6A7A72);
const clayInk = Color(0xFF1C2A24);
const _tape = Color(0xFFFFD36B);

/// The app's theme with the mat's green and dark ink on paper.
ThemeData clayTheme(BuildContext context) {
  final base = Theme.of(context);
  return base.copyWith(
    colorScheme: ColorScheme.fromSeed(seedColor: clayMat),
    textTheme: base.textTheme.apply(bodyColor: clayInk, displayColor: clayInk),
    iconTheme: const IconThemeData(color: clayMat),
  );
}

/// Paper on the mat: off-white, square-ish corners, a soft shadow, and
/// optionally a strip of washi tape.
BoxDecoration clayPaperBox() => BoxDecoration(
  color: clayPaper,
  borderRadius: BorderRadius.circular(4),
  boxShadow: const [
    BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 5)),
  ],
);

class ClayTape extends StatelessWidget {
  const ClayTape({super.key, this.blue = false, this.width = 64});
  final bool blue;
  final double width;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: blue ? 0.06 : -0.05,
    child: Container(
      width: width,
      height: 16,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: blue
              ? const [Color(0xCC9FD8FF), Color(0xCCFBF8F0)]
              : const [Color(0xCCFF9FBE), Color(0xCCFFD36B)],
          stops: const [0.5, 0.5],
          tileMode: TileMode.repeated,
          begin: const Alignment(-0.1, -0.1),
          end: const Alignment(0.1, 0.1),
        ),
      ),
    ),
  );
}

/// The cutting mat: fine and coarse grid lines and ruler numbers. Still
/// (no motion), so it costs nothing while the page is open.
class ClayMatPainter extends CustomPainter {
  const ClayMatPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final fine = Paint()..color = const Color(0x12FFFFFF);
    final coarse = Paint()..color = const Color(0x26FFFFFF);
    for (var x = 0.0; x < size.width; x += 12) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        x % 60 == 0 ? coarse : fine,
      );
    }
    for (var y = 0.0; y < size.height; y += 12) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        y % 60 == 0 ? coarse : fine,
      );
    }
    for (var i = 0; i * 60.0 < size.width && i < 12; i++) {
      (TextPainter(
        text: TextSpan(
          text: '$i',
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 8,
            color: Color(0x88FFFFFF),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout()).paint(canvas, Offset(i * 60.0 + 3, 2));
    }
  }

  @override
  bool shouldRepaint(ClayMatPainter o) => false;
}

TextStyle clayMono({double size = 10.5, Color color = claySub}) =>
    TextStyle(fontFamily: 'JetBrainsMono', fontSize: size, color: color);

const _pieceEmoji = ['🧩', '🐸', '🍄', '🌸', '☕', '🥣', '🏺', '💍', '🐱'];

/// Asks for a name and adds a new piece in [pottery] mode.
Future<void> addClayPiece(
  BuildContext context,
  TaskStore store,
  int listId, {
  required bool pottery,
}) async {
  final name = await clayAsk(
    context,
    pottery ? 'New pottery piece' : 'New piece',
    hint: pottery ? 'Speckled mug' : 'Frog earrings',
  );
  if (name == null) return;
  // Build 355: what kind of piece (fills in starter steps, parts, tools).
  final kind = pottery || !context.mounted
      ? null
      : await pickPieceKind(context);
  final emoji = _pieceEmoji[name.length % _pieceEmoji.length];
  final d = clayOf(store, listId);
  final now = store.now;
  await saveClay(
    store,
    listId,
    d.copyWith(
      pieces: [
        ...d.pieces,
        withTemplate(
          ClayPiece(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            name: name,
            emoji: pottery && emoji == '🧩' ? '🏺' : emoji,
            pottery: pottery,
            started: now,
            log: [ClayLogEntry(now, 'Started')],
          ),
          kind ?? PieceKind.other,
        ),
      ],
    ),
  );
}

/// Build 359: a new piece from a picture. The picture becomes its front
/// inspo; with a ✨ key, Claude plans it right away on its parts tab.
Future<void> addClayPieceFromPicture(
  BuildContext context,
  TaskStore store,
  int listId,
) async {
  final path = await ClayPhotos.pick(context, paste: true);
  if (path == null || !context.mounted) return;
  final name = await clayAsk(context, 'What is it?', hint: 'Bob the tomato');
  if (name == null || !context.mounted) return;
  final kind = await pickPieceKind(context);
  final d = clayOf(store, listId);
  final now = store.now;
  final id = DateTime.now().microsecondsSinceEpoch.toString();
  await saveClay(
    store,
    listId,
    d.copyWith(
      pieces: [
        ...d.pieces,
        withTemplate(
          ClayPiece(
            id: id,
            name: name,
            emoji: _pieceEmoji[name.length % _pieceEmoji.length],
            started: now,
            basedOn: name,
            inspo: {'front': path},
            log: [ClayLogEntry(now, 'Started from a picture', photo: path)],
          ),
          kind ?? PieceKind.other,
        ),
      ],
    ),
  );
  if (!context.mounted) return;
  await Navigator.of(context)
      .push(ClayPiecePage.route(listId, id, tab: 2, autoPlan: true));
}

/// The Mat board: a paper header (name, counts, the oven), then one
/// column per stage group with the pieces as cutouts. Long-press and drag
/// a cutout to another column, or tap › to move it one stage along.
class ClayMatBoard extends StatelessWidget {
  const ClayMatBoard({
    super.key,
    required this.listId,
    required this.data,
    required this.pottery,
  });
  final int listId;
  final ClayData data;
  final bool pottery;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = store.now;
    final list = data.piecesFor(pottery: pottery);
    final going = list.where((p) => !p.finished).length;
    final done = list.length - going;
    final cols = boardColumns(pottery: pottery);
    final bake = pottery ? null : data.bake;
    final name = store.index.list(listId)?.name ?? 'Clay';
    final low = pottery
        ? [
            for (final g in data.glazes)
              if (g.low) g.name,
          ]
        : [
            for (final s in data.library)
              if (s.status == ColorStatus.low) s.name,
          ];
    // Build 355: pieces with a color to mix, or a tool you don't have.
    final needs = <Widget>[
      for (final p in list)
        if (!p.finished && partsToMix(data, p).isNotEmpty)
          _NeedRow(
            key: ValueKey('clay-needs-mix-${p.id}'),
            icon: '🎨',
            title:
                '${p.name} needs '
                '${partsToMix(data, p).map((x) => clayColor(data, x.color)?.name ?? x.name).toSet().take(2).join(' + ')}',
            sub: 'mix it from clay you have',
            action: 'mix ›',
            onTap: () =>
                Navigator.of(context)
                    .push(ClayPiecePage.route(listId, p.id, tab: 2)),
          ),
      for (final p in list)
        if (!p.finished && missingTools(data, p).isNotEmpty)
          _NeedRow(
            key: ValueKey('clay-needs-tool-${p.id}'),
            icon: '🛠',
            title:
                '${missingTools(data, p).map((t) => t.name).take(2).join(' + ')} for ${p.name}',
            sub: 'not in your tools yet',
            action: 'tools ›',
            onTap: () =>
                Navigator.of(context)
                    .push(ClayPiecePage.route(listId, p.id, tab: 2)),
          ),
    ];
    Future<void> move(ClayPiece p, int stage) =>
        saveClay(store, listId, movePiece(data, p.id, stage, now));

    return Column(
      key: const ValueKey('clay-board'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Transform.rotate(
              angle: -0.006,
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 12),
                decoration: clayPaperBox(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'ChakraPetch',
                              fontWeight: FontWeight.w700,
                              fontSize: 21,
                              letterSpacing: 0.8,
                              color: clayMat,
                            ),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('clay-add-piece'),
                          onPressed: () => addClayPiece(
                            context,
                            store,
                            listId,
                            pottery: pottery,
                          ),
                          child: const Text('+ Piece'),
                        ),
                        if (!pottery)
                          IconButton(
                            key: const ValueKey('clay-add-pic'),
                            tooltip: 'Start from a picture',
                            onPressed: () =>
                                addClayPieceFromPicture(context, store, listId),
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                              color: clayMat,
                            ),
                          ),
                      ],
                    ),
                    Text('// $going going · $done finished', style: clayMono()),
                    if (bake != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        key: const ValueKey('clay-board-oven'),
                        children: [
                          ClayOvenDial(bake: bake, size: 46),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Oven${bake.label.isEmpty ? '' : ' · ${bake.label}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  bake.remaining(now) == Duration.zero
                                      ? 'done · let it cool'
                                      : bake.running
                                      ? 'dings when done'
                                      : 'paused',
                                  style: clayMono(),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Positioned(right: 70, top: -8, child: ClayTape()),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (ci, (label, stages)) in cols.indexed) ...[
              if (ci > 0) const SizedBox(width: 5),
              Expanded(
                child: DragTarget<ClayPiece>(
                  key: ValueKey('clay-col-$ci'),
                  onWillAcceptWithDetails: (e) => boardColumnOf(e.data) != ci,
                  onAcceptWithDetails: (e) => move(e.data, stages.first),
                  builder: (context, hover, _) => AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: const BoxConstraints(minHeight: 150),
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                    decoration: BoxDecoration(
                      color: hover.isEmpty
                          ? const Color(0x0FFFFFFF)
                          : const Color(0x33FFD36B),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: hover.isEmpty ? const Color(0x55FFFFFF) : _tape,
                        width: 1.3,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5, top: 1),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            style: clayMono(size: 9, color: clayMatInk)
                                .copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                          ),
                        ),
                        for (final p in list)
                          if (boardColumnOf(p) == ci)
                            _Cutout(
                              // A new key per column, so a piece that moves
                              // slides in where it lands.
                              key: ValueKey('clay-cut-${p.id}-$ci'),
                              piece: p,
                              listId: listId,
                              baking:
                                  bake != null &&
                                  bake.label == p.name &&
                                  !p.pottery,
                              onNext: p.finished
                                  ? null
                                  : () => move(p, p.stage + 1),
                            ),
                        if (ci == 0 && list.isEmpty)
                          Text(
                            pottery
                                ? 'Add a piece: it moves from the wheel to the kiln.'
                                : 'Add a piece: it moves from idea to glaze.',
                            style: clayMono(size: 9, color: clayMatInk),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 6, 2, 0),
            child: Text(
              'Tap a piece to open it · hold and drag it to move it',
              style: clayMono(size: 9.5, color: clayMatInk),
            ),
          ),
        if (low.isEmpty && needs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
            child: Text(
              '// NEEDS YOU',
              style: clayMono(color: clayMatInk)
                  .copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8),
            ),
          ),
        for (final w in needs)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: w),
        if (low.isNotEmpty) ...[
          if (needs.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
              child: Text(
                '// NEEDS YOU',
                style: clayMono(color: clayMatInk)
                    .copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8),
              ),
            ),
          Material(
            color: clayPaper,
            borderRadius: BorderRadius.circular(4),
            child: InkWell(
              key: const ValueKey('clay-needs-low'),
              borderRadius: BorderRadius.circular(4),
              onTap: pottery
                  ? null
                  : () =>
                        Navigator.of(context)
                            .push(ClayLibraryPage.route(listId)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
                child: Row(
                  children: [
                    const Text('🛒', style: TextStyle(fontSize: 17)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${low.take(3).join(' + ')} running low',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            '${low.length} ${pottery ? 'glazes' : 'colors'} to buy',
                            style: clayMono(size: 9.5),
                          ),
                        ],
                      ),
                    ),
                    if (!pottery)
                      Text(
                        'stash ›',
                        style: clayMono(color: clayMat)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _NeedRow extends StatelessWidget {
  const _NeedRow({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.action,
    required this.onTap,
  });
  final String icon;
  final String title;
  final String sub;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: clayPaper,
    borderRadius: BorderRadius.circular(4),
    child: InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Row(
          children: [
            Text(icon, style: const TextStyle(fontSize: 17)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                  Text(sub, style: clayMono(size: 9.5)),
                ],
              ),
            ),
            Text(
              action,
              style: clayMono(color: clayMat)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A piece as a paper cutout. Slides in from the left when it lands in a
/// column (one short move, then still).
class _Cutout extends StatelessWidget {
  const _Cutout({
    super.key,
    required this.piece,
    required this.listId,
    required this.baking,
    this.onNext,
  });
  final ClayPiece piece;
  final int listId;
  final bool baking;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final p = piece;
    final card = Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: p.finished ? const Color(0xFFEDEBE3) : clayPaper,
        borderRadius: BorderRadius.circular(4),
        border: baking ? Border.all(color: _tape, width: 2) : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 7,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('clay-piece-${p.id}'),
          borderRadius: BorderRadius.circular(4),
          onTap: () =>
              Navigator.of(context).push(ClayPiecePage.route(listId, p.id)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
            child: Column(
              children: [
                ClayPieceImage(piece: p, size: 36),
                const SizedBox(height: 3),
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 10.5,
                    height: 1.15,
                  ),
                ),
                Text(
                  p.steps.isEmpty || p.finished
                      ? p.stageLabel.toLowerCase()
                      : 'step ${(p.currentStep ?? p.steps.length - 1) + 1}/${p.steps.length}',
                  maxLines: 1,
                  style: clayMono(size: 8.5),
                ),
                if (onNext != null)
                  InkWell(
                    key: ValueKey('clay-next-${p.id}'),
                    onTap: onNext,
                    borderRadius: BorderRadius.circular(3),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Text(
                        'next ›',
                        style: clayMono(
                          size: 9,
                          color: clayMat,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 6),
              ],
            ),
          ),
        ),
      ),
    );
    final slid = TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Transform.translate(
        offset: Offset(-36 * t, 0),
        child: Opacity(opacity: (1 - t).clamp(0, 1), child: child),
      ),
      child: card,
    );
    return LongPressDraggable<ClayPiece>(
      data: p,
      feedback: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: 76,
          child: Transform.rotate(angle: 0.06, child: card),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: card),
      child: slid,
    );
  }
}

/// The oven's countdown ring. Ticks once a second only while a bake runs.
class ClayOvenDial extends StatefulWidget {
  const ClayOvenDial({super.key, required this.bake, this.size = 62});
  final BakeTimer bake;
  final double size;

  @override
  State<ClayOvenDial> createState() => _ClayOvenDialState();
}

class _ClayOvenDialState extends State<ClayOvenDial> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(ClayOvenDial old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run =
        widget.bake.running &&
        widget.bake.remaining(DateTime.now()) > Duration.zero;
    if (run && _t == null) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (!widget.bake.running ||
            widget.bake.remaining(DateTime.now()) == Duration.zero) {
          _t?.cancel();
          _t = null;
        }
        setState(() {});
      });
    } else if (!run) {
      _t?.cancel();
      _t = null;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.bake;
    final left = b.remaining(DateTime.now());
    final total = b.total.inSeconds;
    final v = total == 0 ? 1.0 : 1 - left.inSeconds / total;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: v.clamp(0, 1),
              strokeWidth: widget.size / 9,
              color: const Color(0xFFFFB347),
              backgroundColor: const Color(0xFFE6F2EC),
            ),
          ),
          Text(
            '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
            key: const ValueKey('clay-oven-left'),
            style: TextStyle(
              fontFamily: 'ChakraPetch',
              fontWeight: FontWeight.w700,
              fontSize: widget.size / 4.2,
              color: clayMat,
            ),
          ),
        ],
      ),
    );
  }
}

/// One piece's own page: its stage track along the ruler, and tabs for
/// Now · Colors · Steps · Log.
class ClayPiecePage extends StatefulWidget {
  const ClayPiecePage({
    super.key,
    required this.listId,
    required this.pieceId,
    this.tab = 0,
    this.autoPlan = false,
  });
  final int listId;
  final String pieceId;

  /// The tab it opens on: 0 steps, 1 inspo, 2 parts, 3 clay, 4 log.
  final int tab;

  /// Build 359: start a ✨ plan right away (started from a picture).
  final bool autoPlan;

  static Route<void> route(
    int listId,
    String pieceId, {
    int tab = 0,
    bool autoPlan = false,
  }) => MaterialPageRoute(
    builder: (_) => ClayPiecePage(
      listId: listId,
      pieceId: pieceId,
      tab: tab,
      autoPlan: autoPlan,
    ),
  );

  @override
  State<ClayPiecePage> createState() => _ClayPiecePageState();
}

class _ClayPiecePageState extends State<ClayPiecePage> {
  late int _tab = widget.tab;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = clayOf(store, widget.listId);
    final p = d.pieces.where((x) => x.id == widget.pieceId).firstOrNull;
    final now = store.now;
    Future<void> save(ClayData n) => saveClay(store, widget.listId, n);

    return Theme(
      data: clayTheme(context),
      child: Scaffold(
        backgroundColor: clayMat,
        appBar: AppBar(
          backgroundColor: clayMat,
          foregroundColor: clayMatInk,
          surfaceTintColor: Colors.transparent,
          actions: [
            if (p != null)
              PopupMenuButton<String>(
                key: const ValueKey('clay-piece-menu'),
                onSelected: (v) async {
                  if (v == 'kind') {
                    final k = await pickPieceKind(context, current: p.kind);
                    if (k != null) {
                      await save(
                        updatePiece(
                          clayOf(store, widget.listId),
                          p.id,
                          (x) => withTemplate(x, k),
                        ),
                      );
                    }
                  } else if (v == 'rename') {
                    final n = await clayAsk(context, 'Rename', hint: p.name);
                    if (n != null) {
                      await save(
                        updatePiece(d, p.id, (x) => x.copyWith(name: n)),
                      );
                    }
                  } else if (v == 'remove') {
                    final nav = Navigator.of(context);
                    await save(
                      d.copyWith(
                        pieces: [
                          for (final x in d.pieces)
                            if (x.id != p.id) x,
                        ],
                      ),
                    );
                    nav.pop();
                  }
                },
                itemBuilder: (_) => [
                  if (!p.pottery)
                    const PopupMenuItem(
                      key: ValueKey('clay-piece-kind'),
                      value: 'kind',
                      child: Text('Kind of piece'),
                    ),
                  const PopupMenuItem(value: 'rename', child: Text('Rename')),
                  const PopupMenuItem(
                    key: ValueKey('clay-piece-remove'),
                    value: 'remove',
                    child: Text('Remove piece'),
                  ),
                ],
              ),
          ],
        ),
        body: CustomPaint(
          painter: const ClayMatPainter(),
          child: p == null
              ? Center(
                  child: Text(
                    'This piece was removed.',
                    style: clayMono(color: clayMatInk),
                  ),
                )
              : ListView(
                  key: const ValueKey('clay-piece-page'),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
                  children: [
                    _header(p, now, d, save),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final (i, t) in [
                          'steps',
                          if (!p.pottery) ...['inspo', 'parts'],
                          'clay',
                          'log',
                        ].indexed) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Expanded(
                            child: Material(
                              color: _tab == i
                                  ? clayPaper
                                  : const Color(0x22FFFFFF),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                              child: InkWell(
                                key: ValueKey('clay-tab-$t'),
                                onTap: () => setState(() => _tab = i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    t,
                                    textAlign: TextAlign.center,
                                    style: clayMono(
                                      size: 10.5,
                                      color: _tab == i ? clayMat : clayMatInk,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      decoration: clayPaperBox().copyWith(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(4),
                        ),
                      ),
                      child: switch (p.pottery && _tab > 0 ? _tab + 2 : _tab) {
                        0 => _now(p, d, now, save),
                        1 => ClayInspoTab(listId: widget.listId, piece: p),
                        2 => ClayPartsTab(
                          listId: widget.listId,
                          piece: p,
                          autoPlan: widget.autoPlan,
                        ),
                        3 => _colors(p, d),
                        _ => _log(p),
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _header(
    ClayPiece p,
    DateTime now,
    ClayData d,
    Future<void> Function(ClayData) save,
  ) {
    final days = p.started == null
        ? null
        : DateTime(now.year, now.month, now.day)
                  .difference(
                    DateTime(p.started!.year, p.started!.month, p.started!.day),
                  )
                  .inDays +
              1;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.rotate(
          angle: -0.006,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: clayPaperBox(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 72),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name.toUpperCase(),
                        key: const ValueKey('clay-piece-title'),
                        style: const TextStyle(
                          fontFamily: 'ChakraPetch',
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                          letterSpacing: 0.8,
                          color: clayMat,
                        ),
                      ),
                      Text(
                        '// ${p.pottery
                            ? 'pottery'
                            : p.kind == PieceKind.other
                            ? 'molding'
                            : pieceKindLabel(p.kind).toLowerCase()}'
                        '${days == null ? '' : ' · day $days'}',
                        style: clayMono(),
                      ),
                      if (p.started case final s?)
                        Text(
                          '// started ${_months[s.month - 1]} ${s.day}',
                          style: clayMono(),
                        ),
                      if (p.basedOn.isNotEmpty)
                        Text('// based on ${p.basedOn}', style: clayMono()),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _Track(
                  piece: p,
                  onTap: (i) =>
                      save(movePiece(d, p.id, i, StoreScope.of(context).now)),
                ),
              ],
            ),
          ),
        ),
        // The piece's polaroid.
        Positioned(
          right: 12,
          top: 10,
          child: Transform.rotate(
            angle: 0.09,
            child: Container(
              width: 62,
              height: 70,
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 8,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: ClayPieceImage(piece: p, size: 54, radius: 0),
            ),
          ),
        ),
        const Positioned(left: 110, top: -8, child: ClayTape()),
      ],
    );
  }

  Widget _now(
    ClayPiece p,
    ClayData d,
    DateTime now,
    Future<void> Function(ClayData) save,
  ) {
    final bake = d.bake;
    final inOven = !p.pottery && bake != null && bake.label == p.name;
    final next = p.finished ? null : p.stages[p.stage + 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (inOven)
          Row(
            children: [
              ClayOvenDial(bake: bake),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'In the oven',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      bake.running ? 'dings when done' : 'paused',
                      style: clayMono(),
                    ),
                  ],
                ),
              ),
            ],
          )
        else
          Text(
            p.finished ? '🎉 Finished' : 'Now: ${p.stageLabel}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (next != null)
              FilledButton(
                key: const ValueKey('clay-piece-next'),
                onPressed: () => save(movePiece(d, p.id, p.stage + 1, now)),
                child: Text('Next: $next'),
              ),
            if (!p.pottery && bake == null && p.stageLabel == 'Baking')
              OutlinedButton(
                key: const ValueKey('clay-piece-bake'),
                onPressed: () => save(
                  d.copyWith(
                    bake: () => BakeTimer(
                      label: p.name,
                      total: bakeTimeFor(2),
                      endsAt: DateTime.now().add(bakeTimeFor(2)),
                    ),
                  ),
                ),
                child: const Text('⏱ Bake 30 min'),
              ),
          ],
        ),
        if (p.currentStep case final c?) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('clay-step-now'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0x22000000)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'STEP ${c + 1} OF ${p.steps.length}',
                  style: clayMono(
                    color: clayMat,
                  ).copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.8),
                ),
                const SizedBox(height: 2),
                Text(
                  p.steps[c].text,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: clayInk,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: p.stepsDone / p.steps.length),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      color: clayMat,
                      backgroundColor: const Color(0x1A1F6B57),
                    ),
                  ),
                ),
                ..._stepPictures(p, d, c),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('clay-photo-next'),
                        onPressed: () async {
                          final path = await ClayPhotos.pick(context);
                          if (path == null || !mounted) return;
                          final store = StoreScope.of(context);
                          await save(
                            addStepPhoto(
                              clayOf(store, widget.listId),
                              p.id,
                              c,
                              path,
                              store.now,
                              next: true,
                            ),
                          );
                        },
                        icon: const Icon(Icons.photo_camera_rounded, size: 18),
                        label: const Text('Photo + next'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      key: const ValueKey('clay-step-done'),
                      onPressed: () => save(_toggle(d, p, c, now)),
                      child: const Text('Done ✓'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        _sec('STEPS'),
        if (p.steps.any((s) => s.after.isNotEmpty)) _buildUp(p),
        if (p.steps.isEmpty)
          Text('Steps to finish it, like "Sand the edges".', style: clayMono()),
        for (final (i, s) in p.steps.indexed) _stepRow(p, d, now, save, i, s),
        TextButton(
          key: const ValueKey('clay-step-add'),
          onPressed: () async {
            final store = StoreScope.of(context);
            final t = await clayAsk(
              context,
              'New step',
              hint: 'Sand the edges',
            );
            if (t == null) return;
            await save(
              updatePiece(
                clayOf(store, widget.listId),
                p.id,
                (x) => x.copyWith(steps: [...x.steps, ClayStep(t)]),
              ),
            );
          },
          child: const Text('+ Step'),
        ),
        if (p.steps.isNotEmpty)
          Text(
            'Tap a step to tick it · 📷 adds a photo · hold to remove',
            style: clayMono(size: 9.5),
          ),
      ],
    );
  }

  /// Build 359: the step's ✨ tip, the shapes to roll and before → after.
  List<Widget> _stepPictures(ClayPiece p, ClayData d, int c) {
    final s = p.steps[c];
    final before = c > 0 ? p.steps[c - 1].after : const <ClayShape>[];
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 4),
      child: Text(t, style: clayMono().copyWith(fontWeight: FontWeight.w700)),
    );
    Widget frame(Widget child, String caption) => Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF3EFE6),
            borderRadius: BorderRadius.circular(4),
          ),
          child: child,
        ),
        const SizedBox(height: 2),
        Text(caption, style: clayMono(size: 8.5)),
      ],
    );
    return [
      if (s.roll.isNotEmpty) ...[
        label('// ✨ ROLL THESE'),
        Wrap(
          key: const ValueKey('clay-step-roll'),
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final i in s.roll)
              if (i < p.parts.length)
                frame(
                  ClayDrawing(shapes: partShapes(d, p.parts[i]), size: 62),
                  [
                    p.parts[i].count > 1
                        ? '${p.parts[i].name} ×${p.parts[i].count}'
                        : p.parts[i].name,
                    if (p.parts[i].size.isNotEmpty) p.parts[i].size,
                  ].join(' · '),
                ),
          ],
        ),
      ],
      if (s.after.isNotEmpty) ...[
        label(before.isEmpty ? '// ✨ AFTER THIS STEP' : '// ✨ BEFORE → AFTER'),
        Row(
          key: const ValueKey('clay-step-after'),
          children: [
            if (before.isNotEmpty) ...[
              frame(ClayDrawing(shapes: before, size: 84), 'before'),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '→',
                  style: TextStyle(fontSize: 20, color: clayMat),
                ),
              ),
            ],
            frame(ClayDrawing(shapes: s.after, size: 84), 'after'),
          ],
        ),
      ],
      if (s.tip.isNotEmpty) ...[
        const SizedBox(height: 8),
        Container(
          key: const ValueKey('clay-step-tip'),
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6D9),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '💡 ${s.tip}',
            style: const TextStyle(fontSize: 12, height: 1.35),
          ),
        ),
      ],
    ];
  }

  /// Build 359: the whole piece after every step, done ones ticked.
  Widget _buildUp(ClayPiece p) => SingleChildScrollView(
    key: const ValueKey('clay-buildup'),
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (i, s) in p.steps.indexed)
          if (s.after.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 6),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: i == p.currentStep
                        ? const Color(0xFFFFB347)
                        : const Color(0x22000000),
                    width: i == p.currentStep ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    ClayDrawing(shapes: s.after, size: 46, pop: false),
                    Text(
                      '${s.done ? '✓ ' : ''}${i + 1}',
                      style: clayMono(size: 8.5),
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );

  ClayData _toggle(ClayData d, ClayPiece p, int i, DateTime now) => updatePiece(
    d,
    p.id,
    (x) {
      final s = x.steps[i];
      return x.copyWith(
        steps: [
          for (final (j, y) in x.steps.indexed)
            j == i ? y.copyWith(done: !y.done) : y,
        ],
        log: s.done ? x.log : [...x.log, ClayLogEntry(now, 'Done: ${s.text}')],
      );
    },
  );

  Widget _colors(ClayPiece p, ClayData d) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _sec('COLORS USED', top: 0),
      if (p.colors.isEmpty) Text('No colors picked yet.', style: clayMono()),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final k in p.colors)
            if (clayColor(d, k) case final c?)
              SizedBox(
                width: 54,
                child: Column(
                  children: [
                    ClayBall(
                      color: Color(c.color),
                      finish: c.finish,
                      size: 30,
                      status: c.status == ColorStatus.have ? null : c.status,
                    ),
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
      const SizedBox(height: 10),
      if (!p.pottery)
        OutlinedButton(
          key: const ValueKey('clay-piece-colors'),
          onPressed: () => openPieceColors(context, widget.listId, p.id),
          child: const Text('🎨 Pick colors'),
        )
      else
        Text('Glazes live on the Clay page.', style: clayMono()),
    ],
  );

  Widget _stepRow(
    ClayPiece p,
    ClayData d,
    DateTime now,
    Future<void> Function(ClayData) save,
    int i,
    ClayStep s,
  ) => InkWell(
    key: ValueKey('clay-step-$i'),
    onTap: () => save(_toggle(d, p, i, now)),
    onLongPress: () => save(
      updatePiece(
        d,
        p.id,
        (x) => x.copyWith(
          steps: [
            for (final (j, y) in x.steps.indexed)
              if (j != i) y,
          ],
        ),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: s.done ? clayMat : null,
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: clayMat, width: 1.5),
            ),
            child: s.done
                ? const Icon(Icons.check, size: 11, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${i + 1}. ${s.text}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: s.done ? claySub : clayInk,
                decoration: s.done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          for (final ph in s.photos.reversed.take(2))
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: ClayPhoto(
                path: ph,
                size: 30,
                fallback: const SizedBox(width: 30, height: 30),
              ),
            ),
          IconButton(
            key: ValueKey('clay-step-photo-$i'),
            visualDensity: VisualDensity.compact,
            tooltip: 'Add a photo',
            icon: const Icon(
              Icons.add_a_photo_outlined,
              size: 18,
              color: claySub,
            ),
            onPressed: () async {
              final path = await ClayPhotos.pick(context);
              if (path == null || !mounted) return;
              final store = StoreScope.of(context);
              await save(
                addStepPhoto(
                  clayOf(store, widget.listId),
                  p.id,
                  i,
                  path,
                  store.now,
                ),
              );
            },
          ),
        ],
      ),
    ),
  );

  Widget _log(ClayPiece p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (p.log.isEmpty) Text('Nothing logged yet.', style: clayMono()),
      for (final e in p.log.reversed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 52,
                child: Text(
                  '${_months[e.at.month - 1]} ${e.at.day}',
                  style: clayMono(size: 10),
                ),
              ),
              Expanded(
                child: Text(
                  e.text,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (e.photo.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: ClayPhoto(
                    path: e.photo,
                    size: 40,
                    fallback: const SizedBox(width: 40, height: 40),
                  ),
                ),
            ],
          ),
        ),
    ],
  );

  Widget _sec(String t, {double top = 12}) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 5),
    child: Text(
      '// $t',
      style: clayMono().copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    ),
  );
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The stage track along the ruler: done stages filled, the current one
/// glowing. Tap a stage to move the piece there.
class _Track extends StatelessWidget {
  const _Track({required this.piece, required this.onTap});
  final ClayPiece piece;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) {
    final p = piece;
    return Row(
      children: [
        for (final (i, s) in p.stages.indexed)
          Expanded(
            child: InkWell(
              key: ValueKey('clay-stage-$i'),
              onTap: () => onTap(i),
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < p.stage
                          ? clayMat
                          : i == p.stage
                          ? const Color(0xFFFFB347)
                          : const Color(0xFFE6F2EC),
                      border: Border.all(
                        color: i <= p.stage
                            ? Colors.transparent
                            : clayMat.withValues(alpha: 0.35),
                        width: 2,
                      ),
                      boxShadow: i == p.stage
                          ? const [
                              BoxShadow(
                                color: Color(0x55FFB347),
                                spreadRadius: 4,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.toLowerCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: clayMono(
                      size: 8.5,
                      color: i == p.stage ? clayMat : claySub,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
