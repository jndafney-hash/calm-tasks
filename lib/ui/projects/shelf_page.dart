import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../../core/game_media.dart';
import '../../core/gaming.dart';
import '../store_scope.dart';
import 'device_sections.dart';
import 'game_media.dart';
import 'game_shelf.dart';
import 'gaming_game_page.dart';
import 'gaming_look.dart';
import 'gaming_widgets.dart';

/// Opens a shelf game: its page if you have it, else it's added first
/// (as it sits on the shelf: case = Modern, cart/disc = Retro).
Future<void> openShelfEntry(
  BuildContext context,
  int listId,
  LibraryEntry e,
  MediaInfo info, {
  String? deviceId,
}) async {
  final store = StoreScope.read(context);
  final data = gamingOf(store, listId);
  final hit = data.games
      .where((g) => g.title.toLowerCase() == e.title.toLowerCase())
      .firstOrNull;
  var id = hit?.id;
  if (id == null) {
    final g = Game(
      id: newGamingId(),
      title: e.title,
      emulated: info.media != GameMedia.gameCase,
      system: e.system,
      steamId: e.source == 'steam' ? e.id : '',
      art: e.art,
      installedOn: {?deviceId},
      addedAt: DateTime.now(),
    );
    await saveGaming(store, listId, data.withGame(g));
    id = g.id;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => GamePage(listId: listId, gameId: id!),
    ),
  );
}

void openShelfPage(BuildContext context, int listId, {String? deviceId}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameShelfPage(listId: listId, deviceId: deviceId),
      ),
    );

/// Build 298: every game and ROM you have, from every device and store.
class GameShelfPage extends StatelessWidget {
  const GameShelfPage({super.key, required this.listId, this.deviceId});
  final int listId;

  /// Build 308: just this device's games ("See all here").
  final String? deviceId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = gamingOf(store, listId);
    final look = GamingLook.forList(store, listId, const SizedBox());
    final dev = deviceId == null ? null : data.device(deviceId!);
    return Scaffold(
      key: const ValueKey('shelf-page'),
      extendBodyBehindAppBar: true,
      backgroundColor: look.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: Colors.white,
        title: const SizedBox.shrink(),
      ),
      body: GamingLook(
        retro: look.retro,
        hud: look.hud,
        pattern: look.pattern,
        child: Theme(
          data: look.theme(Theme.of(context)),
          child: GamingBackdrop(
            part: BackdropPart.screen,
            // Build 302: the header stays; the bookcase scrolls below it.
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                MediaQuery.paddingOf(context).top + kToolbarHeight - 8,
                8,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            dev == null
                                ? '📚 Game shelf'
                                : '📚 On ${dev.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Manrope',
                              fontWeight: FontWeight.w800,
                              fontSize: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GameShelf(
                      listId: listId,
                      device: dev,
                      marked: dev == null
                          ? data.games
                          : [
                              for (final g in data.games)
                                if (g.installedOn.contains(dev.id)) g,
                            ],
                      fill: true,
                      onOpen: (e, i) => openShelfEntry(context, listId, e, i),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Build 298: the bottom of the Gaming page: your games drifting by.
/// Tap it for the Game shelf.
class ShelfStrip extends StatefulWidget {
  const ShelfStrip({super.key, required this.listId});
  final int listId;

  @override
  State<ShelfStrip> createState() => _ShelfStripState();
}

class _ShelfStripState extends State<ShelfStrip>
    with SingleTickerProviderStateMixin {
  static const _w = 58.0, _gap = 10.0;
  late final AnimationController _drift = AnimationController(vsync: this);

  static bool get _test => Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  void _run(int n, bool still) {
    if (n == 0 || still || _test) {
      if (_drift.isAnimating) _drift.stop();
      return;
    }
    // About 30 px a second: slow and calm.
    final d = Duration(milliseconds: (n * (_w + _gap) / 30 * 1000).round());
    if (_drift.duration != d || !_drift.isAnimating) {
      _drift.duration = d;
      _drift.repeat();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = GameShelf.everything(store, widget.listId);
    // Cover art first, so the strip looks full.
    final items = [
      ...all.where((x) => x.$2.art.isNotEmpty),
      ...all.where((x) => x.$2.art.isEmpty),
    ].take(40).toList();
    final still = MediaQuery.of(context).disableAnimations;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(items.length, still);
    });
    final span = items.length * (_w + _gap);
    Widget row() => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final x in items)
          Padding(
            padding: const EdgeInsets.only(right: _gap),
            child: GameMediaPiece(info: x.$2, width: _w),
          ),
      ],
    );
    return GamingCard(
      id: 'shelf',
      title: '📚 Game shelf',
      trailing: Text(
        '${all.length} ${all.length == 1 ? 'game' : 'games'} ›  ',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      child: GestureDetector(
        key: const ValueKey('shelf-strip'),
        behavior: HitTestBehavior.opaque,
        onTap: () => openShelfPage(context, widget.listId),
        child: items.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  'Games from your devices, stores and ROMs gather here. '
                  'Tap to open the shelf.',
                ),
              )
            : SizedBox(
                height: 118,
                child: ShaderMask(
                  // Soft edges, so games drift in and out.
                  shaderCallback: (r) => const LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: [0, 0.07, 0.93, 1],
                  ).createShader(r),
                  blendMode: BlendMode.dstIn,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: _drift,
                      builder: (_, child) => Stack(
                        clipBehavior: Clip.hardEdge,
                        children: [
                          Positioned(
                            left: -_drift.value * span,
                            top: 0,
                            bottom: 4,
                            child: child!,
                          ),
                        ],
                      ),
                      child: RepaintBoundary(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [row(), row()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
