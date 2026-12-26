import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/device_photo.dart';
import '../../platform/device_photo_fetch.dart';
import '../../platform/links.dart';
import 'battery_cell.dart';
import 'battery_page.dart';
import 'device_photo_editor.dart';
import 'device_here.dart';
import 'gaming_look.dart';
import 'gaming_widgets.dart';

/// The top of a device's page (build 280): its real photo (looked up by
/// name, or your own) floating in a wobbly color blob, or the drawing
/// until there is one. Chips and stats pop in with a springy overshoot,
/// pixels drift up like on the Gaming page. Motion runs ~30 s, then rests.
class DeviceHero extends StatefulWidget {
  const DeviceHero({
    super.key,
    required this.device,
    required this.games,
    required this.save,
    required this.onVibe,
    this.listId,
    this.onPair,
    this.onCheck,
  });

  final Device device;
  final int games;
  final Future<void> Function(Device) save;
  final VoidCallback onVibe;

  /// Build 340: where the device is kept (the Battery page follows it).
  final int? listId;

  /// Build 383: the empty battery cell pairs Calm Companion (not paired
  /// yet) or checks now (paired, no reading yet).
  final VoidCallback? onPair;
  final VoidCallback? onCheck;

  /// Devices already looked up this run (so a miss isn't retried on every
  /// open).
  static final tried = <String>{};

  @override
  State<DeviceHero> createState() => _DeviceHeroState();
}

/// Build 286: the hero takes the Gaming look's colors (warm Retro / cool
/// Modern); set at the start of each build, read by the parts below.
class _Hue {
  static Color a = const Color(0xFFFF4FD8);
  static Color b = const Color(0xFF4FD8FF);
  static Color c = const Color(0xFF8CFF6A);
  static Color d = const Color(0xFFF2B544);
  static Color ink = const Color(0xFFC9C3EA);
  // Build 383: real defaults (these pointed at themselves, which
  // overflowed the stack if the hero ever drew without a Gaming look).
  static Color top = const Color(0xFF2C2350);
  static Color bottom = const Color(0xFF1A1230);
  static Color chip = const Color(0xFF3A2F5E);
  static GamingLook? look;

  static void from(GamingLook? l) {
    look = l;
    if (l == null) return;
    a = l.a;
    b = l.b;
    c = l.c;
    d = l.hud.end;
    ink = l.sub;
    top = l.panel2;
    bottom = l.bg;
    chip = Color.alphaBlend(Colors.white.withValues(alpha: 0.07), l.panel);
  }
}

Color get _pink => _Hue.a;
Color get _cyan => _Hue.b;
Color get _lime => _Hue.c;
Color get _gold => _Hue.d;
Color get _ink => _Hue.ink;

class _DeviceHeroState extends State<DeviceHero> with TickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );
  Timer? _rest;
  String _busy = '';
  String? _photoPath;
  bool _photoThere = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _intro.value = 1;
        _photoLookup();
        return;
      }
      // Build 367: the page slides in first; the intro, the drifting
      // pixels and a photo lookup start once it's there, so they don't
      // fight the transition for frames.
      final route = ModalRoute.of(context)?.animation;
      if (route == null || route.isCompleted) {
        _start();
      } else {
        void go(AnimationStatus st) {
          if (st != AnimationStatus.completed) return;
          route.removeStatusListener(go);
          if (mounted) _start();
        }

        route.addStatusListener(go);
      }
    });
  }

  void _start() {
    _intro.forward();
    _wake();
    _photoLookup();
  }

  void _photoLookup() {
    final d = widget.device;
    if (d.photo.isEmpty && DeviceHero.tried.add(d.id)) _find(auto: true);
  }

  void _wake() {
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (!_loop.isAnimating) _loop.repeat();
    _rest?.cancel();
    // Build 357: keeps moving; only tests rest (so they settle).
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _rest = Timer(const Duration(seconds: 30), () {
        if (mounted) _loop.stop();
      });
    }
  }

  @override
  void dispose() {
    _rest?.cancel();
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  Future<void> _find({bool auto = false}) async {
    final d = widget.device;
    setState(() => _busy = 'Looking for a photo…');
    String? msg;
    var none = false;
    try {
      DevicePhotoHit? hit;
      if (auto) {
        hit = await DevicePhotos.find(d.name, maker: d.maker);
      } else {
        final hits = await DevicePhotos.findMany(d.name, maker: d.maker);
        if (mounted) setState(() => _busy = '');
        if (hits.isEmpty) {
          none = true;
        } else if (mounted) {
          hit = await pickDevicePhoto(context, hits);
          if (hit == null) return;
        }
      }
      if (hit == null) {
        msg = "Couldn't find a free photo of it.";
        none = true;
      } else {
        if (mounted) setState(() => _busy = 'Cutting it out…');
        final path = await DevicePhotos.saveHit(d.id, hit);
        if (path == null) {
          msg = "Couldn't download the photo.";
        } else {
          await widget.save(
            _current().copyWith(photo: path, photoCredit: hit.credit),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = '');
    }
    if (auto || !mounted) return;
    if (none) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("No free photo found. Try store photos."),
          action: SnackBarAction(label: 'Search stores', onPressed: _retail),
        ),
      );
    } else if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  /// Google Images on big retailers' sites, in the browser; copy one and
  /// paste it back here.
  Future<void> _retail() async {
    final d = widget.device;
    await Links.open(retailImageSearch(d.name, maker: d.maker));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Long press a photo, Copy image, then come back and Paste a picture',
        ),
        duration: Duration(seconds: 6),
      ),
    );
  }

  Future<void> _paste() async {
    final d = widget.device;
    setState(() => _busy = 'Cutting it out…');
    String? path;
    try {
      path = await DevicePhotos.pasteAndSave(d.id);
      if (path != null) {
        await widget.save(_current().copyWith(photo: path, photoCredit: ''));
      }
    } finally {
      if (mounted) setState(() => _busy = '');
    }
    if (path == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No picture on the clipboard. Copy one first.'),
        ),
      );
    }
  }

  Device _current() => widget.device;

  Future<void> _own() async {
    final d = widget.device;
    setState(() => _busy = 'Cutting it out…');
    try {
      final path = await DevicePhotos.pickAndSave(d.id);
      if (path != null) {
        await widget.save(_current().copyWith(photo: path, photoCredit: ''));
      }
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _pictureMenu() async {
    final d = widget.device;
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('photo-find'),
                leading: const Icon(Icons.travel_explore_rounded),
                title: const Text('Find a photo online'),
                subtitle: const Text(
                  'Pick from free photos (Wikimedia Commons)',
                ),
                onTap: () => Navigator.pop(c, 'find'),
              ),
              ListTile(
                key: const ValueKey('photo-retail'),
                leading: const Icon(Icons.storefront_rounded),
                title: const Text('Search store photos'),
                subtitle: const Text(
                  'Google Images: Best Buy, Amazon, Walmart…',
                ),
                onTap: () => Navigator.pop(c, 'retail'),
              ),
              ListTile(
                key: const ValueKey('photo-paste'),
                leading: const Icon(Icons.content_paste_rounded),
                title: const Text('Paste a picture'),
                onTap: () => Navigator.pop(c, 'paste'),
              ),
              ListTile(
                key: const ValueKey('photo-own'),
                leading: const Icon(Icons.photo_library_rounded),
                title: const Text('Choose my own photo'),
                onTap: () => Navigator.pop(c, 'own'),
              ),
              if (d.photo.isNotEmpty)
                ListTile(
                  key: const ValueKey('photo-edit'),
                  leading: const Icon(Icons.crop_rotate_rounded),
                  title: const Text('Edit and resize'),
                  subtitle: const Text('Crop, turn, flip, make it bigger'),
                  onTap: () => Navigator.pop(c, 'edit'),
                ),
              if (d.photo.isNotEmpty)
                ListTile(
                  key: const ValueKey('photo-drawing'),
                  leading: const Icon(Icons.draw_rounded),
                  title: const Text('Use the drawing'),
                  onTap: () => Navigator.pop(c, 'drawing'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (v == 'find') await _find();
    if (v == 'own') await _own();
    if (v == 'retail') await _retail();
    if (v == 'paste') await _paste();
    if (v == 'edit' && mounted) {
      await DevicePhotoEditor.open(context, widget.device, widget.save);
    }
    if (v == 'drawing') {
      await widget.save(d.copyWith(photo: '', photoCredit: ''));
    }
    _wake();
  }

  /// Springy pop for the [i]th item.
  Widget _pop(int i, Widget child) {
    final start = (0.12 + i * 0.07).clamp(0.0, 0.7);
    final a = CurvedAnimation(
      parent: _intro,
      curve: Interval(
        start,
        math.min(1, start + 0.35),
        curve: Curves.elasticOut,
      ),
    );
    return ScaleTransition(scale: a, child: child);
  }

  /// Build 312: the Calm Companion logo with when it last answered.
  Widget _ccPill(Device d) {
    final on = deviceConnected(d);
    final ago = ccAgo(d.companion?.lastSeen, DateTime.now());
    return Container(
      key: ValueKey('hero-cc-${on ? 'on' : 'off'}'),
      padding: const EdgeInsets.fromLTRB(4, 3, 11, 3),
      decoration: BoxDecoration(
        color: on ? _lime : Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CcLogo(
            size: 20,
            on: on,
            message: on
                ? 'Calm Companion connected'
                : 'Calm Companion paired, not heard from lately',
          ),
          const SizedBox(width: 6),
          Text(
            on
                ? 'Connected${ago.isEmpty ? '' : ' · $ago'}'
                : 'Paired · offline',
            style: TextStyle(
              color: on ? const Color(0xFF13210C) : Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800),
    ),
  );

  Widget _stat(String value, String label, Color c, {bool jiggle = false}) {
    Widget v = Text(
      value,
      style:
          _Hue.look?.title(size: _Hue.look!.retro ? 12 : 19, color: c) ??
          TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 19),
    );
    if (jiggle) {
      v = AnimatedBuilder(
        animation: _loop,
        builder: (_, child) => Transform.rotate(
          angle: math.sin(_loop.value * math.pi * 12) * 0.1,
          child: child,
        ),
        child: v,
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: _Hue.chip,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          v,
          Text(label, style: TextStyle(color: _ink, fontSize: 11.5)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _Hue.from(GamingLook.of(context));
    final d = widget.device;
    final tint = Color(d.vibeColor != 0 ? d.vibeColor : 0xFF6C5CE7);
    final updates = d.software.where((s) => s.update).length;
    // Build 367: the file is checked once per photo, and it's decoded
    // at screen size (a big original took a moment to decode on open).
    if (_photoPath != d.photo) {
      _photoPath = d.photo;
      _photoThere = d.photo.isNotEmpty && File(d.photo).existsSync();
    }
    final hasPhoto = _photoThere;
    var pi = 0;
    final picture = hasPhoto
        ? Image.file(
            File(d.photo),
            key: const ValueKey('device-photo'),
            height: 170 * d.photoScale,
            fit: BoxFit.contain,
            cacheWidth:
                (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context))
                    .round(),
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => DeviceIcon(d, size: 120),
          )
        : DeviceIcon(d, size: 120);
    final roms = d.romSets.isNotEmpty
        ? d.romSets.fold<int>(0, (n, r) => n + r.count)
        : d.romCount;
    final stats = <Widget>[
      _stat('${widget.games}', 'games here', _cyan),
      if (roms > 0) _stat('$roms', 'ROMs here', _pink),
      _stat(
        updates == 0 ? 'All set' : '$updates',
        updates == 0 ? 'updates' : 'updates to do',
        updates == 0 ? _lime : const Color(0xFFFF5A6E),
        jiggle: updates > 0,
      ),
    ];
    return Container(
      key: const ValueKey('device-hero'),
      margin: const EdgeInsets.only(bottom: 10),
      // Build 290: no box of its own, so it blends into the page.
      child: Stack(
        children: [
          // Drifting pixels.
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _loop,
                builder: (_, _) => CustomPaint(painter: _Pixels(_loop.value)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
            child: Column(
              children: [
                // Build 338: the battery cell stands beside the device.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: GestureDetector(
                        key: const ValueKey('device-picture'),
                        onTap: _pictureMenu,
                        child: SizedBox(
                          height: 200 * d.photoScale,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              AnimatedBuilder(
                                animation: _loop,
                                builder: (_, _) {
                                  final t = _loop.value * 2 * math.pi;
                                  double r(double p) =>
                                      110 + 30 * math.sin(t + p);
                                  return Container(
                                    width: 260 * d.photoScale.clamp(0.8, 1.35),
                                    height: 180 * d.photoScale.clamp(0.8, 1.35),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.only(
                                        topLeft: Radius.elliptical(r(0), r(1)),
                                        topRight: Radius.elliptical(r(2), r(3)),
                                        bottomLeft: Radius.elliptical(
                                          r(4),
                                          r(5),
                                        ),
                                        bottomRight: Radius.elliptical(
                                          r(1),
                                          r(4),
                                        ),
                                      ),
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          tint,
                                          const Color(0xFFE0559B),
                                          const Color(0xFFF2A65A),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              AnimatedBuilder(
                                animation: _loop,
                                builder: (_, child) {
                                  final t = _loop.value * 2 * math.pi * 2;
                                  return Transform.translate(
                                    offset: Offset(0, -5 + 5 * math.sin(t)),
                                    child: Transform.rotate(
                                      angle: 0.025 * math.sin(t + 1),
                                      child: child,
                                    ),
                                  );
                                },
                                child: picture,
                              ),
                              if (_busy.isNotEmpty)
                                Positioned(
                                  bottom: 4,
                                  child: _pill(
                                    _busy,
                                    Colors.black.withValues(alpha: 0.55),
                                    Colors.white,
                                  ),
                                ),
                              if (d.companion != null)
                                Positioned(
                                  top: 2,
                                  right: 0,
                                  child: _pop(pi++, _ccPill(d)),
                                ),
                              if (d.batteryHealth >= 0)
                                Positioned(
                                  bottom: 6,
                                  left: 0,
                                  child: _pop(
                                    pi++,
                                    _pill(
                                      'Battery ${d.batteryHealth}%',
                                      Colors.white,
                                      _Hue.top,
                                    ),
                                  ),
                                ),
                              if (!hasPhoto && _busy.isEmpty)
                                Positioned(
                                  bottom: 4,
                                  child: _pill(
                                    'Tap to add a photo',
                                    Colors.white.withValues(alpha: 0.14),
                                    Colors.white,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (batteryOf(d) case final b?)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, right: 4),
                        child: Builder(
                          builder: (context) {
                            // Build 340: follows the page's Retro/Modern look.
                            final retro =
                                GamingLook.of(context)?.retro ?? d.retro;
                            return BatteryCell(
                              battery: b,
                              retro: retro,
                              height: (150 * d.photoScale).clamp(110.0, 190.0),
                              heroTag: BatteryPage.heroTag(d.id),
                              onTap: () => Navigator.of(context).push(
                                BatteryPage.route(
                                  d,
                                  retro: retro,
                                  listId: widget.listId,
                                ),
                              ),
                            );
                          },
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(left: 8, right: 4),
                        child: Builder(
                          builder: (context) {
                            final retro =
                                GamingLook.of(context)?.retro ?? d.retro;
                            return BatteryCellEmpty(
                              paired: d.companion != null,
                              retro: retro,
                              height: (150 * d.photoScale).clamp(110.0, 190.0),
                              onTap: d.companion == null
                                  ? widget.onPair
                                  : widget.onCheck,
                            );
                          },
                        ),
                      ),
                  ],
                ),
                if (hasPhoto && d.photoCredit.isNotEmpty)
                  Text(
                    'Photo: ${d.photoCredit}',
                    key: const ValueKey('device-photo-credit'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _ink, fontSize: 10.5),
                  ),
                const SizedBox(height: 6),
                Text(
                  d.displayName,
                  key: const ValueKey('device-title'),
                  textAlign: TextAlign.center,
                  style:
                      _Hue.look?.title(
                        size: _Hue.look!.retro ? 15 : 24,
                        color: Colors.white,
                      ) ??
                      const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Text(
                  [
                    // Build 308: with a nickname, the real name goes here.
                    if (d.nickname.trim().isNotEmpty)
                      d.name
                    else if (d.maker.isNotEmpty)
                      d.maker,
                    if (d.year != 0) '${d.year}',
                    if (d.os.isNotEmpty) d.os,
                  ].join(' · '),
                  style: TextStyle(color: _ink),
                ),
                const SizedBox(height: 8),
                InkWell(
                  key: const ValueKey('device-vibe'),
                  borderRadius: BorderRadius.circular(99),
                  onTap: widget.onVibe,
                  child: d.vibe.isEmpty
                      ? Padding(
                          padding: EdgeInsets.all(4),
                          child: Text(
                            '+ Add a vibe',
                            style: TextStyle(
                              color: _cyan,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      : _pill(d.vibeLabel, tint, Colors.white),
                ),
                const SizedBox(height: 6),
                InkWell(
                  key: const ValueKey('device-nickname'),
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => editNickname(context, d, widget.save),
                  child: _pill(
                    d.nickname.trim().isEmpty
                        ? '✎ Nickname'
                        : '✎ ${d.nickname}',
                    Colors.white.withValues(alpha: 0.1),
                    _cyan,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final s in stats) Expanded(child: _pop(pi++, s)),
                  ],
                ),
                if (d.storageGb > 0 && d.freeGb >= 0) ...[
                  const SizedBox(height: 10),
                  _StorageBar(
                    intro: _intro,
                    used: (1 - d.freeGb / d.storageGb).clamp(0.0, 1.0),
                    label: '${d.freeGb} / ${d.storageGb} GB free',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StorageBar extends StatelessWidget {
  const _StorageBar({
    required this.intro,
    required this.used,
    required this.label,
  });
  final Animation<double> intro;
  final double used;
  final String label;

  @override
  Widget build(BuildContext context) {
    final grow = CurvedAnimation(
      parent: intro,
      curve: const Interval(0.3, 1, curve: Curves.elasticOut),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: _Hue.chip,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Text(
                'Storage',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              Text(label, style: TextStyle(color: _ink, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Container(
              height: 11,
              color: _Hue.bottom,
              alignment: Alignment.centerLeft,
              child: AnimatedBuilder(
                animation: grow,
                builder: (_, _) => FractionallySizedBox(
                  widthFactor: (used * grow.value).clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.circular(99)),
                      gradient: LinearGradient(colors: [_cyan, _pink]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pixels extends CustomPainter {
  _Pixels(this.t);
  final double t;

  static List<(double, double, double, Color, double)> get _dots => [
    (0.06, 0.55, 9.0, _lime, 0.0),
    (0.92, 0.40, 7.0, _pink, 0.3),
    (0.18, 0.18, 6.0, _cyan, 0.6),
    (0.82, 0.70, 9.0, _gold, 0.45),
    (0.50, 0.85, 6.0, _lime, 0.8),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, y, s, c, ph) in _dots) {
      final f = (t * 2 + ph) % 1;
      canvas.drawRect(
        Rect.fromLTWH(x * size.width, y * size.height - f * 50, s, s),
        Paint()..color = c.withValues(alpha: 0.9 * (1 - f)),
      );
    }
  }

  @override
  bool shouldRepaint(_Pixels old) => old.t != t;
}
