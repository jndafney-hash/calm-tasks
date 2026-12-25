import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/clay.dart';
import '../../core/models.dart';
import '../projects/clay_board.dart';
import '../projects/clay_buddy.dart';
import '../projects/clay_library.dart';
import '../projects/clay_piece_parts.dart';
import '../projects/clay_ui.dart';
import '../projects/page_theme_ui.dart' show potteryMode;
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';

/// The Clay hobby's Today card in the Craft mat look (build 328): a green
/// cutting mat with a ruler and a light that sweeps across, a paper card
/// taped on, clay buddies taking turns on top, the Clay Stash as hopping
/// clay balls (low ones pulse), and Molding / Pottery on one card.
class ClayTodayCard extends StatefulWidget {
  const ClayTodayCard({super.key, required this.area, this.projects});
  final TaskList area;
  final Widget? projects;

  @override
  State<ClayTodayCard> createState() => _ClayTodayCardState();
}

const _mat = Color(0xFF1F6B57);
const _matInk = Color(0xFFD9F5EA);
const _paper = Color(0xFFFBF8F0);
const _sub = Color(0xFF6A7A72);

class _ClayTodayCardState extends State<ClayTodayCard>
    with SingleTickerProviderStateMixin {
  /// The ring tapped last (build 353); the oven's piece, else the first.
  String? _picked;

  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.3;
      _c.stop();
    } else if (!_c.isAnimating) {
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        unawaited(_c.forward(from: 0.3));
      } else {
        unawaited(_c.repeat());
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = widget.area.id;
    final d = clayOf(store, id);
    final pottery = potteryMode(store, id);
    final now = store.now;
    final going = [
      for (final p in d.pieces)
        if (p.pottery == pottery && !p.finished) p,
    ];
    final other = [
      for (final p in d.pieces)
        if (p.pottery != pottery && !p.finished) p,
    ];
    final next = ([
      for (final c in d.classes)
        if (c.when.isAfter(now)) c,
    ]..sort((a, b) => a.when.compareTo(b.when))).firstOrNull;
    final bake = d.bake;
    final sum = librarySummary(d);
    final balls = pottery
        ? <(Color, ClayFinish, bool)>[
            for (final g in d.glazes) (Color(g.color), ClayFinish.solid, g.low),
          ]
        : <(Color, ClayFinish, bool)>[
            for (final s in d.library)
              if (s.count > 0 || s.low)
                (Color(s.color), s.finish, s.status == ColorStatus.low),
          ];
    final lowCount = pottery ? d.glazes.where((g) => g.low).length : sum.low;
    final picked =
        going.where((p) => p.id == _picked).firstOrNull ??
        going
            .where((p) => !pottery && bake != null && bake.label == p.name)
            .firstOrNull ??
        going.firstOrNull;

    final paper = Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Color(0xFF1C2A24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.area.name.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'ChakraPetch',
                fontWeight: FontWeight.w700,
                fontSize: 21,
                letterSpacing: 0.8,
                color: _mat,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (on, label) in [
                  (false, '🧸 Molding'),
                  (true, '🏺 Pottery'),
                ]) ...[
                  if (on) const SizedBox(width: 6),
                  Expanded(
                    child: _Tap(
                      key: ValueKey(
                        'clay-today-mode-${on ? 'pottery' : 'molding'}',
                      ),
                      onTap: () => setPotteryMode(store, id, on),
                      color: on == pottery
                          ? const Color(0xFFFFD36B)
                          : Colors.white,
                      child: Center(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: _mat,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '// ${going.length} going'
              '${!pottery && bake != null
                  ? ' · 1 in the oven'
                  : next != null
                  ? ' · ${next.title} ${_when(next.when, now)}'
                  : ''}'
              '${lowCount > 0 ? ' · $lowCount low' : ''}',
              key: const ValueKey('clay-today-status'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10.5,
                color: _sub,
              ),
            ),
            const SizedBox(height: 8),
            // Build 353: one ring per piece (its stage color, filled as it
            // moves along); tap one for its panel.
            Row(
              children: [
                for (final p in going.take(4))
                  Expanded(
                    child: _PieceRing(
                      key: ValueKey('hobby-piece-${p.id}'),
                      piece: p,
                      picked: p.id == picked?.id,
                      sub: !pottery && bake != null && bake.label == p.name
                          ? 'bake ${_mmss(bake.remaining(now))}'
                          : p.currentStep != null
                          ? 'step ${p.currentStep! + 1}/${p.steps.length}'
                          : p.stageLabel.toLowerCase(),
                      onTap: () => setState(() => _picked = p.id),
                    ),
                  ),
                Expanded(
                  child: _AddRing(
                    key: const ValueKey('clay-today-add'),
                    label: going.length > 4 ? '+${going.length - 4}' : 'new',
                    onTap: going.length > 4
                        ? () =>
                              Navigator.of(context)
                                  .push(ProjectScreen.route(id))
                        : () => addClayPiece(
                            context,
                            store,
                            id,
                            pottery: pottery,
                          ),
                    onLongPress: going.length > 4 || pottery
                        ? null
                        : () => addClayPieceFromPicture(context, store, id),
                  ),
                ),
                for (var i = going.take(4).length; i < 3; i++)
                  const Expanded(child: SizedBox()),
              ],
            ),
            if (picked != null)
              _PiecePanel(
                key: ValueKey('clay-today-panel-${picked.id}'),
                piece: picked,
                bake: !pottery && bake != null && bake.label == picked.name
                    ? bake
                    : null,
                now: now,
                onNext: picked.finished
                    ? null
                    : () => saveClay(
                        store,
                        id,
                        movePiece(d, picked.id, picked.stage + 1, now),
                      ),
                onOpen: () =>
                    Navigator.of(context)
                        .push(ClayPiecePage.route(id, picked.id)),
                onPhoto: picked.currentStep == null
                    ? null
                    : () async {
                        final path = await ClayPhotos.pick(context);
                        if (path == null) return;
                        await saveClay(
                          store,
                          id,
                          addStepPhoto(
                            clayOf(store, id),
                            picked.id,
                            picked.currentStep!,
                            path,
                            store.now,
                          ),
                        );
                      },
              ),
            _label(pottery ? 'GLAZES' : 'CLAY STASH'),
            _Tap(
              key: const ValueKey('clay-today-stash'),
              onTap: pottery
                  ? null
                  : () => Navigator.of(context).push(ClayLibraryPage.route(id)),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: balls.isEmpty
                        ? Text(
                            pottery
                                ? 'Add glazes on the page.'
                                : 'Tap to fill in the clay you have.',
                            style: const TextStyle(fontSize: 12, color: _sub),
                          )
                        : AnimatedBuilder(
                            animation: _c,
                            builder: (_, _) => Wrap(
                              spacing: 2,
                              children: [
                                for (final (i, (color, finish, low))
                                    in balls.take(7).indexed)
                                  Transform.translate(
                                    offset: Offset(0, -_hop(_c.value, i)),
                                    child: Transform.scale(
                                      scale: low ? _pulse(_c.value) : 1,
                                      child: ClayBall(
                                        color: color,
                                        finish: finish,
                                        size: 24,
                                        status: low ? ColorStatus.low : null,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
                  if (!pottery && sum.blocks > 0)
                    Text(
                      '${sum.blocks} blocks${sum.low > 0 ? ' · ${sum.low} low' : ''}',
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10,
                        color: _sub,
                      ),
                    ),
                ],
              ),
            ),
            if (other.isNotEmpty)
              _Tap(
                key: const ValueKey('clay-today-other'),
                onTap: () => setPotteryMode(store, id, !pottery),
                color: const Color(0xFFF1F5F2),
                child: Text(
                  '${pottery ? '🧸 Molding' : '🏺 Pottery'} · '
                  '${other.length} going · tap to switch',
                  style: const TextStyle(fontSize: 12, color: _sub),
                ),
              ),
          ],
        ),
      ),
    );

    return Material(
      key: ValueKey('clay-today-${widget.area.id}'),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      color: _mat,
      child: CustomPaint(
        painter: _MatPainter(_c),
        child: InkWell(
          key: ValueKey('hobby-card-$id'),
          onTap: () => Navigator.of(context).push(ProjectScreen.route(id)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ClayBuddyStage(height: 62),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Transform.rotate(angle: -0.006, child: paper),
                    // Washi tape holding the paper down.
                    Positioned(
                      right: 30,
                      top: -9,
                      child: Transform.rotate(
                        angle: -0.05,
                        child: Container(
                          width: 70,
                          height: 18,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xCCFF9FBE), Color(0xCCFFD36B)],
                              stops: [0.5, 0.5],
                              tileMode: TileMode.repeated,
                              begin: Alignment(-0.1, -0.1),
                              end: Alignment(0.1, 0.1),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                DefaultTextStyle.merge(
                  style: const TextStyle(color: _matInk),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _label('📱 APPS', color: _matInk),
                      ShortcutDock(store: store, listId: id, onCard: true),
                      if (widget.projects != null) ...[
                        _label('PROJECTS', color: _matInk),
                        widget.projects!,
                      ],
                    ],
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

Widget _label(String text, {Color color = _sub}) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
  child: Text(
    text,
    style: TextStyle(
      fontFamily: 'JetBrainsMono',
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.8,
      color: color,
    ),
  ),
);

/// A clay ball's hop, in stop-motion steps, each ball a beat later.
double _hop(double v, int i) {
  final t = ((v * 6 * 8).floor() / 8 + i * 0.2) % 1.6 / 1.6;
  if (t < 0.2) return 9 * math.sin(t / 0.2 * math.pi / 2);
  if (t < 0.35) return 9 * math.cos((t - 0.2) / 0.15 * math.pi / 2);
  return 0;
}

double _pulse(double v) => 1 + 0.08 * math.sin(v * 6 * math.pi);

class _Tap extends StatelessWidget {
  const _Tap({super.key, required this.child, this.onTap, this.color});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(4),
    child: InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: child,
      ),
    ),
  );
}

/// The cutting mat: a fine and a coarse grid, ruler numbers, and a soft
/// light that sweeps across once per loop.
class _MatPainter extends CustomPainter {
  _MatPainter(this.a) : super(repaint: a);
  final Animation<double> a;

  late final _numbers = [
    for (var i = 0; i < 12; i++)
      TextPainter(
        text: TextSpan(
          text: '$i',
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 8,
            color: Color(0x88FFFFFF),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final fine = Paint()
      ..color = const Color(0x12FFFFFF)
      ..strokeWidth = 1;
    final coarse = Paint()
      ..color = const Color(0x26FFFFFF)
      ..strokeWidth = 1;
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
    for (var i = 0; i * 60.0 < size.width && i < _numbers.length; i++) {
      _numbers[i].paint(canvas, Offset(i * 60.0 + 3, 2));
    }
    final x = -20 + (size.width + 40) * a.value;
    canvas.drawRect(
      Rect.fromLTWH(x - 18, 0, 36, size.height),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFD36B), Color(0x33FFD36B), Color(0x00FFD36B)],
        ).createShader(Rect.fromLTWH(x - 18, 0, 36, size.height)),
    );
  }

  @override
  bool shouldRepaint(_MatPainter o) => false;
}

String _mmss(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String _when(DateTime t, DateTime now) {
  final days = DateTime(
    t.year,
    t.month,
    t.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tmrw';
  if (days < 7) {
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday -
        1];
  }
  return '${t.month}/${t.day}';
}

/// A piece's ring on the Today card: its stage color, filled as far as
/// it has come, the piece in the middle.
class _PieceRing extends StatelessWidget {
  const _PieceRing({
    super.key,
    required this.piece,
    required this.picked,
    required this.sub,
    required this.onTap,
  });
  final ClayPiece piece;
  final bool picked;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Color(stageColorOf(piece));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: picked ? _mat : Colors.transparent,
                  width: 2,
                ),
              ),
              child: SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          end: math.max(
                            0.12,
                            piece.steps.isEmpty
                                ? piece.progress
                                : piece.stepsDone / piece.steps.length,
                          ),
                        ),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, _) => CircularProgressIndicator(
                          value: v,
                          strokeWidth: 5,
                          color: c,
                          backgroundColor: const Color(0xFFE6F2EC),
                        ),
                      ),
                    ),
                    ClipOval(
                      child: ClayPieceImage(piece: piece, size: 32, radius: 16),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              piece.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: _mat,
              ),
            ),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 8.5,
                color: _sub,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddRing extends StatelessWidget {
  const _AddRing({
    super.key,
    required this.label,
    required this.onTap,
    this.onLongPress,
  });
  final String label;
  final VoidCallback onTap;

  /// Build 359: hold for a new piece from a picture.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    onLongPress: onLongPress,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFE6F2EC),
              border: Border.all(color: _mat.withValues(alpha: 0.6)),
            ),
            child: Text(
              label.startsWith('+') ? label : '＋',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _mat,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label.startsWith('+') ? 'more' : 'new',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: _mat,
            ),
          ),
          if (onLongPress != null)
            const Text(
              'hold · 📷',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 8,
                color: Color(0xFF6A7A72),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The tapped piece's panel: stage, how far along, the oven if it's in,
/// what's next, and a way into its page.
class _PiecePanel extends StatelessWidget {
  const _PiecePanel({
    super.key,
    required this.piece,
    required this.now,
    required this.onOpen,
    this.bake,
    this.onNext,
    this.onPhoto,
  });
  final ClayPiece piece;
  final BakeTimer? bake;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback? onNext;

  /// A photo of the step you're on (it becomes the piece's picture).
  final VoidCallback? onPhoto;

  @override
  Widget build(BuildContext context) {
    final p = piece;
    final next = p.finished ? null : p.stages[p.stage + 1];
    final todo = [
      for (final s in p.steps)
        if (!s.done) s.text,
    ];
    final b = bake;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _mat.withValues(alpha: 0.33), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${p.emoji} ${p.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Color(stageColorOf(p)),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  p.stageLabel.toLowerCase(),
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2A2410),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: b == null
                  ? p.progress
                  : b.total.inSeconds == 0
                  ? 1
                  : 1 - b.remaining(now).inSeconds / b.total.inSeconds,
              minHeight: 7,
              color: b == null ? _mat : const Color(0xFFFFB347),
              backgroundColor: const Color(0xFFE6F2EC),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            b != null
                ? '${_mmss(b.remaining(now))} left in the oven'
                : p.currentStep != null
                ? 'step ${p.currentStep! + 1} of ${p.steps.length} · '
                      '${p.steps[p.currentStep!].text}'
                : 'stage ${p.stage + 1} of ${p.stages.length}',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              color: _sub,
            ),
          ),
          if (todo.length > 1 || next != null)
            Text(
              'next › ${todo.length > 1 ? todo.skip(1).take(2).join(', ') : next ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 10,
                color: _mat,
              ),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (onPhoto != null) ...[
                _Tap(
                  key: const ValueKey('clay-today-photo'),
                  onTap: onPhoto,
                  color: const Color(0xFFE6F2EC),
                  child: const Text('📷', style: TextStyle(fontSize: 14)),
                ),
                const SizedBox(width: 6),
              ],
              if (onNext != null) ...[
                Expanded(
                  child: _Tap(
                    key: const ValueKey('clay-today-next'),
                    onTap: onNext,
                    color: const Color(0xFFE6F2EC),
                    child: Text(
                      'Next: $next',
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: _mat,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: _Tap(
                  key: const ValueKey('clay-today-open'),
                  onTap: onOpen,
                  color: const Color(0xFFFFD36B),
                  child: const Text(
                    'Open ›',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: Color(0xFF3A2400),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
