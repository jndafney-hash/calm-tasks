import 'dart:math' as math;
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../store_scope.dart';
import 'gaming_device_page.dart';
import 'gaming_game_page.dart';
import 'gaming_look.dart';
import 'shelf_page.dart';
import 'glow_icons.dart';
import 'gaming_widgets.dart';
import '../../data/companion_sync.dart';
import 'stores_screen.dart';
import 'wishlist_ui.dart';

export 'gaming_widgets.dart' show showsGaming, gamingOf;

typedef GamingSave = Future<void> Function(GamingData);

/// The Gaming page's own sections (build 259), above the usual tasks,
/// notes and files: your devices (shared by both modes), an Emulation |
/// Modern switch, Playing now, then that mode's cards.
class GamingPanel extends StatelessWidget {
  const GamingPanel({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('gaming-$listId'),
    padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
    child: GamingLook.forList(
      StoreScope.of(context),
      listId,
      Column(
        children: [
          GamingBackdrop(
            part: BackdropPart.top,
            child: GamingTop(listId: listId),
          ),
          GamingBackdrop(
            part: BackdropPart.bottom,
            child: GamingRest(listId: listId),
          ),
        ],
      ),
    ),
  );
}

/// The Gaming page as slivers (build 282): Devices, Playing now and the
/// mode tabs stay pinned at the top while the mode's cards scroll under
/// them; once pinned they shrink to a compact strip.
List<Widget> gamingSlivers(BuildContext context, int listId) {
  final store = StoreScope.of(context);
  Widget wrap(Widget w) => GamingLook.forList(
    store,
    listId,
    Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: w),
  );
  // Build 288: one panel that scrolls with the page (the pinned top
  // from 282 made scrolling feel odd).
  return [
    SliverToBoxAdapter(
      key: ValueKey('gaming-$listId'),
      child: wrap(
        GamingBackdrop(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GamingTop(listId: listId),
              KeyedSubtree(
                key: ValueKey('gaming-rest-$listId'),
                child: GamingRest(listId: listId),
              ),
            ],
          ),
        ),
      ),
    ),
    const SliverToBoxAdapter(child: SizedBox(height: 6)),
  ];
}

/// Devices, Playing now, the mode tabs (and Modern's color button).
class GamingTop extends StatelessWidget {
  const GamingTop({super.key, required this.listId, this.compact = false});
  final int listId;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final modern = modernMode(store, listId);
    final d = gamingOf(store, listId);
    Future<void> save(GamingData n) => saveGaming(store, listId, n);
    final tabs = SegmentedButton<bool>(
      key: const ValueKey('gaming-mode'),
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: false,
          icon: GlowIcon(
            GlowGlyph.joystick,
            size: 18,
            color: Color(0xFFFF7A59),
          ),
          label: Text('Retro'),
        ),
        ButtonSegment(
          value: true,
          icon: GlowIcon(GlowGlyph.controller, size: 18),
          label: Text('Modern'),
        ),
      ],
      selected: {modern},
      onSelectionChanged: (s) => setModernMode(store, listId, s.first),
    );
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CompactStrip(listId: listId, data: d, modern: modern),
            const SizedBox(height: 6),
            tabs,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Build 284: Playing now leads the page (it replaced the
          // hobby's project chips), then devices, then the tabs.
          _PlayingNow(listId: listId, data: d, modern: modern, save: save),
          _Devices(listId: listId, data: d, modern: modern, save: save),
          const SizedBox(height: 8),
          tabs,
        ],
      ),
    );
  }
}

/// Pinned and scrolled: device icons and the first game playing, one row.
class _CompactStrip extends StatelessWidget {
  const _CompactStrip({
    required this.listId,
    required this.data,
    required this.modern,
  });
  final int listId;
  final GamingData data;
  final bool modern;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    final playing = data.playing(emulated: !modern);
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          for (final dev in data.devices.take(4))
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                key: ValueKey('mini-device-${dev.id}'),
                onTap: () => openDevice(context, listId, dev.id),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(child: DeviceIcon(dev, size: 34)),
                ),
              ),
            ),
          const SizedBox(width: 4),
          Expanded(
            child: playing.isEmpty
                ? const SizedBox.shrink()
                : InkWell(
                    key: const ValueKey('mini-playing'),
                    onTap: () => openGame(context, listId, playing.first.id),
                    child: Row(
                      children: [
                        Text('▶ ', style: TextStyle(color: look?.c)),
                        Expanded(
                          child: Text(
                            playing.length > 1
                                ? '${playing.first.title} +${playing.length - 1}'
                                : playing.first.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: look?.title(
                              size: look.retro ? 9 : 14,
                              color: look.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// This mode's cards, under the pinned top.
class GamingRest extends StatelessWidget {
  const GamingRest({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final modern = modernMode(store, listId);
    final d = gamingOf(store, listId);
    Future<void> save(GamingData n) => saveGaming(store, listId, n);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('gaming-hud-pick'),
              onPressed: () => showGamingLooks(context, store, retro: !modern),
              icon: const Icon(Icons.palette_rounded, size: 18),
              label: Text(paletteOf(store, retro: !modern).name),
            ),
          ),
          if (!modern) ...[
            _WantToEmulate(listId: listId, data: d, save: save),
            _Transfers(data: d, save: save),
            _Updates(listId: listId, data: d, modern: false),
            _WhatsOnWhat(listId: listId, data: d),
          ] else ...[
            _Backlog(listId: listId, data: d, save: save),
            WishlistCard(listId: listId),
            _Updates(listId: listId, data: d, modern: true),
          ],
          // Build 298: every game drifting by; tap for the Game shelf.
          ShelfStrip(listId: listId),
        ],
      ),
    );
  }
}

void openGame(BuildContext context, int listId, String gameId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GamePage(listId: listId, gameId: gameId),
      ),
    );

void openDevice(BuildContext context, int listId, String deviceId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DevicePage(listId: listId, deviceId: deviceId),
      ),
    );

// ── Devices ───────────────────────────────────────────────────────────

/// Lists refreshed from companions this app run.
final _refreshed = <int>{};

/// Orange bubble with how many apps on the device want an update; pops in.
class _UpdateDot extends StatelessWidget {
  const _UpdateDot({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 500),
    curve: Curves.elasticOut,
    builder: (_, v, child) => Transform.scale(scale: v, child: child),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xFFFF8A3D),
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [BoxShadow(color: Color(0x55FF8A3D), blurRadius: 6)],
      ),
      child: Text(
        '⬆$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class _Devices extends StatelessWidget {
  const _Devices({
    required this.listId,
    required this.data,
    required this.modern,
    required this.save,
  });
  final int listId;
  final GamingData data;
  final bool modern;
  final GamingSave save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mode = modern ? useModern : useEmulation;
    // Paired companions refresh quietly when the page opens (≤ every 30 min).
    if (data.devices.any((d) => d.companion != null) &&
        _refreshed.add(listId)) {
      final store = StoreScope.read(context);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => autoRefreshCompanions(
          store,
          listId,
          () => gamingOf(store, listId),
          (d) => saveGaming(store, listId, d),
        ),
      );
    }
    // This mode's devices first; the others stay, dimmed.
    final list = [
      ...data.devices.where((d) => d.uses.contains(mode)),
      ...data.devices.where((d) => !d.uses.contains(mode)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'MY DEVICES',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 11.5,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '· shared by both modes',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: scheme.outline),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 128,
          child: ListView(
            key: const ValueKey('gaming-devices'),
            scrollDirection: Axis.horizontal,
            children: [
              for (final d in list)
                _DeviceTile(
                  device: d,
                  dim: !d.uses.contains(mode),
                  onTap: () => openDevice(context, listId, d.id),
                ),
              _AddDeviceTile(
                onTap: () async {
                  final d = await addDeviceFlow(context);
                  if (d != null) await save(data.withDevice(d));
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.device,
    required this.dim,
    required this.onTap,
  });
  final Device device;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final look = GamingLook.of(context);
    return Opacity(
      opacity: dim ? 0.45 : 1,
      child: Container(
        width: 112,
        margin: const EdgeInsets.only(right: 8),
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: look == null ? BorderRadius.circular(16) : null,
          shape: look == null
              ? null
              : lookShape(
                  look,
                  side: look.retro ? look.ink : look.panel2,
                  width: look.retro ? 2 : 1.5,
                ),
          child: InkWell(
            key: ValueKey('device-${device.id}'),
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                  child: Column(
                    children: [
                      DeviceIcon(device, size: 46),
                      const SizedBox(height: 2),
                      Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                      VibePill(device, small: true),
                      const Spacer(),
                      if (device.emulation)
                        const GlowIcon(
                          GlowGlyph.joystick,
                          size: 14,
                          color: Color(0xFFFF7A59),
                        ),
                      if (device.emulation && device.modern)
                        const SizedBox(width: 4),
                      if (device.modern)
                        const GlowIcon(GlowGlyph.controller, size: 14),
                    ],
                  ),
                ),
                if (device.software.any((s) => s.update))
                  Positioned(
                    top: 4,
                    left: 6,
                    child: _UpdateDot(
                      key: ValueKey('device-updates-${device.id}'),
                      count: device.software.where((s) => s.update).length,
                    ),
                  ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: stateColor(device.state),
                      shape: BoxShape.circle,
                    ),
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

class _AddDeviceTile extends StatelessWidget {
  const _AddDeviceTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 86,
      child: InkWell(
        key: const ValueKey('gaming-add-device'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: scheme.outlineVariant, width: 1.5),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, color: scheme.outline),
              Text(
                'Device',
                style: TextStyle(color: scheme.outline, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a device name, fills in specs from the catalog, and asks
/// which modes it's for.
Future<Device?> addDeviceFlow(BuildContext context) async {
  final name = await askGaming(
    context,
    'Add a device',
    hint: 'Steam Deck, Legion Go 2, Trimui Brick…',
  );
  if (name == null || name.isEmpty || !context.mounted) return null;
  final spec = lookupDevice(name);
  final id = newGamingId();
  var d = spec?.toDevice(id, name: name) ?? Device(id: id, name: name);
  final uses = await chooseGaming(context, 'What is it for?', const [
    '🕹️ Retro and 🎮 Modern',
    '🕹️ Retro',
    '🎮 Modern',
  ]);
  if (uses != null) {
    d = d.copyWith(
      uses: switch (uses) {
        1 => const {useEmulation},
        2 => const {useModern},
        _ => const {useEmulation, useModern},
      },
    );
  }
  return d;
}

// ── Playing now ───────────────────────────────────────────────────────

class _PlayingNow extends StatelessWidget {
  const _PlayingNow({
    required this.listId,
    required this.data,
    required this.modern,
    required this.save,
  });
  final int listId;
  final GamingData data;
  final bool modern;
  final GamingSave save;

  @override
  Widget build(BuildContext context) {
    final playing = data.playing(emulated: !modern);
    final candidates = [
      for (final g in data.games)
        if (g.emulated == !modern && g.status != GameStatus.playing) g,
    ];
    return GamingCard(
      id: 'playing',
      title: '▶ Now Playing',
      highlight: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (playing.isNotEmpty) _StartBadge(retro: !modern),
          gamingAdd(
            'playing',
            'From ${modern ? 'backlog' : 'list'}',
            () => _pick(context, candidates),
          ),
        ],
      ),
      child: SizedBox(
        height: 172,
        child: ListView(
          key: const ValueKey('playing-row'),
          scrollDirection: Axis.horizontal,
          children: [
            for (final g in playing)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _Landing(
                  id: '$listId:${g.id}',
                  child: GestureDetector(
                    key: ValueKey('playing-${g.id}'),
                    onTap: () => openGame(context, listId, g.id),
                    child: SizedBox(
                      width: 114,
                      child: GameArt(
                        game: g,
                        height: 172,
                        subtitle: [
                          if (g.system.isNotEmpty) g.system,
                          if (g.hours > 0) '${_h(g.hours)} h',
                          if (g.progress > 0) '${g.progress}%',
                        ].join(' · '),
                        child: g.progress > 0
                            ? Align(
                                alignment: Alignment.topCenter,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: g.progress / 100,
                                    minHeight: 4,
                                    color: Colors.white,
                                    backgroundColor: Colors.white24,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
            _AddPlayingCard(
              empty: playing.isEmpty,
              onTap: () => _pick(context, candidates),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context, List<Game> candidates) async {
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            modern
                ? 'Add games to your backlog first'
                : 'Add games to Want to emulate first',
          ),
        ),
      );
      return;
    }
    final i = await chooseGaming(context, 'Now Playing', [
      for (final g in candidates)
        '${g.title}${g.system.isEmpty ? '' : ' · ${g.system}'}',
    ]);
    if (i == null) return;
    await save(
      data.withGame(candidates[i].copyWith(status: GameStatus.playing)),
    );
  }
}

/// A game card that just started playing drops in with a bounce; cards
/// already seen this run stay still.
class _Landing extends StatefulWidget {
  const _Landing({required this.id, required this.child});
  final String id;
  final Widget child;
  static final _seen = <String>{};
  static bool _first = true;

  @override
  State<_Landing> createState() => _LandingState();
}

class _LandingState extends State<_Landing>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    final fresh = _Landing._seen.add(widget.id);
    // The first page view of a run shows cards in place.
    if (fresh && !_Landing._first) {
      _c.forward();
    } else {
      _c.value = 1;
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _Landing._first = false,
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final retro = GamingLook.of(context)?.retro ?? false;
    final look = GamingLook.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final v = _c.value;
        if (v >= 1) return child!;
        // Build 288: Retro drops in frame by frame with a coin popping
        // up; Modern lands with a spring and a light shimmer.
        if (retro) {
          final t = const StepCurve(5).transform(v);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Transform.translate(
                offset: Offset(0, (1 - t) * -60),
                child: Opacity(opacity: t.clamp(0.2, 1), child: child),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 30 - 50 * const StepCurve(6).transform(v),
                child: Opacity(
                  opacity: v < 0.75 ? 1 : 0,
                  child: const Center(
                    key: ValueKey('coin-pop'),
                    child: Text('🪙', style: TextStyle(fontSize: 26)),
                  ),
                ),
              ),
            ],
          );
        }
        final t = Curves.elasticOut.transform(v);
        return Transform.translate(
          offset: Offset(0, (1 - t) * -60),
          child: Transform.rotate(
            angle: (1 - t) * -0.12,
            child: Opacity(
              opacity: v.clamp(0, 1),
              child: Stack(
                children: [
                  child!,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: FractionalTranslation(
                          translation: Offset(-1 + 2 * v, 0),
                          child: DecoratedBox(
                            key: const ValueKey('card-shimmer'),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  (look?.a ?? Colors.white).withValues(
                                    alpha: 0.28,
                                  ),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// "PRESS START" blinking in steps (Retro) or a softly pulsing "● LIVE"
/// (Modern) by Now Playing; ~30 s, then it rests lit.
class _StartBadge extends StatefulWidget {
  const _StartBadge({required this.retro});
  final bool retro;

  @override
  State<_StartBadge> createState() => _StartBadgeState();
}

class _StartBadgeState extends State<_StartBadge>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  Timer? _rest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0;
      return;
    }
    if (_rest == null) {
      _c.repeat();
      _rest = Timer(const Duration(seconds: 30), () {
        if (mounted) {
          _c.stop();
          _c.value = 0;
        }
      });
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    final c = look?.c ?? Theme.of(context).colorScheme.tertiary;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final v = _c.value;
        final o = widget.retro
            ? (v < 0.6 ? 1.0 : 0.15)
            : 0.55 + 0.45 * (0.5 + 0.5 * math.cos(v * 2 * math.pi));
        return Opacity(
          opacity: o,
          child: Container(
            key: const ValueKey('start-badge'),
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(widget.retro ? 3 : 99),
            ),
            child: Text(
              widget.retro ? 'PRESS START' : '● LIVE',
              style: TextStyle(
                color: c,
                fontSize: widget.retro ? 7 : 10,
                fontFamily: widget.retro ? 'PressStart2P' : null,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AddPlayingCard extends StatelessWidget {
  const _AddPlayingCard({required this.empty, required this.onTap});
  final bool empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    final c = look?.a ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: empty ? 220 : 114,
      child: Material(
        color: c.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(look?.retro == true ? 4 : 14),
          side: BorderSide(color: c.withValues(alpha: 0.55), width: 2),
        ),
        child: InkWell(
          key: const ValueKey('playing-add-card'),
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 30, color: c),
                  const SizedBox(height: 6),
                  Text(
                    empty ? 'Add what you\'re playing' : 'Add',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, color: c),
                  ),
                  if (empty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Its card lands here',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.outline,
                        ),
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

String _h(double h) =>
    h == h.roundToDouble() ? h.toInt().toString() : h.toStringAsFixed(1);

// ── Emulation: want to emulate ────────────────────────────────────────

class _WantToEmulate extends StatelessWidget {
  const _WantToEmulate({
    required this.listId,
    required this.data,
    required this.save,
  });
  final int listId;
  final GamingData data;
  final GamingSave save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final games = [
      for (final g in data.games)
        if (g.emulated && g.status == GameStatus.backlog) g,
    ];
    return GamingCard(
      id: 'want',
      title: 'Want to emulate',
      trailing: gamingAdd('want', 'Game', () async {
        final title = await askGaming(context, 'Game to emulate');
        if (title == null || title.isEmpty || !context.mounted) return;
        final sys = await askGaming(
          context,
          'Which system?',
          hint: 'SNES, PS2, GameCube, Switch…',
        );
        await save(
          data.withGame(
            Game(
              id: newGamingId(),
              title: title,
              emulated: true,
              system: sys ?? '',
              addedAt: DateTime.now(),
            ),
          ),
        );
      }),
      child: games.isEmpty
          ? Text(
              'Games you want to play: Find → Dumped → On PC → On device.',
              style: TextStyle(color: scheme.outline),
            )
          : Column(
              children: [
                for (final g in games)
                  InkWell(
                    key: ValueKey('want-${g.id}'),
                    onTap: () => openGame(context, listId, g.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (g.system.isNotEmpty)
                                  Text(
                                    g.system,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.outline,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _Stages(
                            key: ValueKey('stages-${g.id}'),
                            stage: g.emuStage,
                            onTap: () => save(
                              data.withGame(
                                g.copyWith(
                                  emuStage: (g.emuStage + 1) % emuStages.length,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Four little steps; tap to move it on.
class _Stages extends StatelessWidget {
  const _Stages({super.key, required this.stage, required this.onTap});
  final int stage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < emuStages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 16,
                    height: 6,
                    margin: const EdgeInsets.only(left: 3),
                    decoration: BoxDecoration(
                      color: i <= stage ? gamingPurple : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              emuStages[stage.clamp(0, emuStages.length - 1)],
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: gamingPurple,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Emulation: transfer queue ─────────────────────────────────────────

class _Transfers extends StatelessWidget {
  const _Transfers({required this.data, required this.save});
  final GamingData data;
  final GamingSave save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = data.transfers;
    return GamingCard(
      id: 'transfers',
      title: 'Transfer queue',
      trailing: gamingAdd('transfer', 'Copy', () async {
        final what = await askGaming(
          context,
          'What to copy',
          hint: 'A game, or a folder like "PS2 set"',
        );
        if (what == null || what.isEmpty || !context.mounted) return;
        final targets = [
          for (final d in data.devices) d.name,
          'SD card',
          'External drive',
        ];
        final i = await chooseGaming(context, 'Copy to', targets);
        if (i == null) return;
        await save(
          data.withTransfers([...t, Transfer(newGamingId(), what, targets[i])]),
        );
      }),
      child: t.isEmpty
          ? Text(
              'Games to copy to a device or drive.',
              style: TextStyle(color: scheme.outline),
            )
          : Column(
              children: [
                for (final x in t)
                  Row(
                    children: [
                      Checkbox(
                        key: ValueKey('transfer-${x.id}'),
                        value: x.done,
                        onChanged: (_) => save(
                          data.withTransfers([
                            for (final y in t) y.id == x.id ? y.toggled() : y,
                          ]),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '${x.what}  →  ${x.to}',
                          style: TextStyle(
                            decoration: x.done
                                ? TextDecoration.lineThrough
                                : null,
                            color: x.done ? scheme.outline : null,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => save(
                          data.withTransfers([
                            for (final y in t)
                              if (y.id != x.id) y,
                          ]),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}

// ── Updates (both modes) ──────────────────────────────────────────────

class _Updates extends StatelessWidget {
  const _Updates({
    required this.listId,
    required this.data,
    required this.modern,
  });
  final int listId;
  final GamingData data;
  final bool modern;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mode = modern ? useModern : useEmulation;
    final devices = [
      for (final d in data.devices)
        if (d.uses.contains(mode)) d,
    ];
    if (devices.isEmpty) return const SizedBox.shrink();
    return GamingCard(
      id: 'updates',
      title: 'Updates',
      child: Column(
        children: [
          for (final d in devices)
            InkWell(
              onTap: () => openDevice(context, listId, d.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: stateColor(d.state),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        d.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      d.stateNote.isNotEmpty
                          ? d.stateNote
                          : d.software.any((s) => s.update)
                          ? '${d.software.where((s) => s.update).length} app updates'
                          : stateLabel(d.state),
                      style: TextStyle(fontSize: 12, color: scheme.outline),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Emulation: what's on what ─────────────────────────────────────────

class _WhatsOnWhat extends StatelessWidget {
  const _WhatsOnWhat({required this.listId, required this.data});
  final int listId;
  final GamingData data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final devices = [
      for (final d in data.devices)
        if (d.emulation) d,
    ];
    final games = [
      for (final g in data.games)
        if (g.emulated) g,
    ];
    if (devices.isEmpty || games.isEmpty) return const SizedBox.shrink();
    return GamingCard(
      id: 'whats-on',
      title: "What's on what",
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                const SizedBox(),
                for (final d in devices)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      d.name,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.outline,
                      ),
                    ),
                  ),
              ],
            ),
            for (final g in games)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 5, 10, 5),
                    child: Text(g.title, style: const TextStyle(fontSize: 13)),
                  ),
                  for (final d in devices)
                    Center(
                      child: g.installedOn.contains(d.id)
                          ? const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: Color(0xFF2FAE64),
                            )
                          : Icon(
                              Icons.circle_outlined,
                              size: 14,
                              color: scheme.outlineVariant,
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

// ── Modern: backlog ───────────────────────────────────────────────────

class _Backlog extends StatefulWidget {
  const _Backlog({
    required this.listId,
    required this.data,
    required this.save,
  });
  final int listId;
  final GamingData data;
  final GamingSave save;

  @override
  State<_Backlog> createState() => _BacklogState();
}

class _BacklogState extends State<_Backlog> {
  String _q = '';
  String _store = '';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = widget.data;
    final all = [
      for (final g in data.games)
        if (!g.emulated && g.status == GameStatus.backlog) g,
    ];
    final stores = {
      for (final g in all)
        if (g.system.isNotEmpty) g.system,
    }.toList()..sort();
    final shown = [
      for (final g in all)
        if ((_store.isEmpty || g.system == _store) &&
            g.title.toLowerCase().contains(_q.toLowerCase()))
          g,
    ];
    return GamingCard(
      id: 'backlog',
      title: 'Backlog · ${all.length}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            key: const ValueKey('backlog-stores'),
            onPressed: () => openStores(context, widget.listId),
            child: const Text('🏪 Stores'),
          ),
          gamingAdd('backlog', 'Game', () async {
            final title = await askGaming(context, 'Add to backlog');
            if (title == null || title.isEmpty || !context.mounted) return;
            const owned = [
              'Steam',
              'Epic',
              'GOG',
              'Xbox',
              'PlayStation',
              'Nintendo',
              'EA',
              'Ubisoft',
              'Battle.net',
              'Other',
            ];
            final i = await chooseGaming(context, 'Where you own it', owned);
            await widget.save(
              data.withGame(
                Game(
                  id: newGamingId(),
                  title: title,
                  system: i == null ? '' : owned[i],
                  addedAt: DateTime.now(),
                ),
              ),
            );
          }),
        ],
      ),
      child: all.isEmpty
          ? Text(
              'Games you own and want to play. Tap 🏪 Stores to bring in '
              'your Steam, Xbox, GOG and Epic libraries.',
              style: TextStyle(color: scheme.outline),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (all.length > 6)
                  TextField(
                    key: const ValueKey('backlog-search'),
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                      hintText: 'Search backlog',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                if (stores.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final s in ['', ...stores])
                          ChoiceChip(
                            label: Text(s.isEmpty ? 'All' : s),
                            selected: _store == s,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _store = s),
                          ),
                      ],
                    ),
                  ),
                for (final g in shown.take(30))
                  ListTile(
                    key: ValueKey('backlog-${g.id}'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: SizedBox(
                      width: 40,
                      child: GameArt(
                        game: g,
                        height: 40,
                        radius: 8,
                        child: const SizedBox(),
                      ),
                    ),
                    title: Text(
                      g.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: g.system.isEmpty ? null : Text(g.system),
                    onTap: () => openGame(context, widget.listId, g.id),
                  ),
                if (shown.length > 30)
                  Text(
                    '+ ${shown.length - 30} more: search to find them',
                    style: TextStyle(fontSize: 12, color: scheme.outline),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('backlog-pick'),
                    icon: const Text('🎲'),
                    label: const Text('Pick one for me'),
                    onPressed: () {
                      final pool = shown.isEmpty ? all : shown;
                      final g = pool[DateTime.now().microsecond % pool.length];
                      openGame(context, widget.listId, g.id);
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
