import 'dart:async';
import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../../core/battery_history.dart';
import '../../core/gaming.dart';
import '../../data/battery_store.dart';
import '../../data/companion_sync.dart';
import '../../platform/notifications.dart';
import '../store_scope.dart';
import 'battery_cell.dart';
import 'gaming_widgets.dart' show gamingOf;

/// Build 340 (render r-battery-page): tap the battery beside a device and
/// this pops up: the big battery (pixel art in Retro, the liquid cell in
/// Modern), time left / time to full, the last 6 hours, its stats and the
/// low/full alerts.
class BatteryPage extends StatefulWidget {
  const BatteryPage({
    super.key,
    required this.device,
    required this.retro,
    this.listId,
  });
  final Device device;
  final bool retro;

  /// Where the device is kept, to follow new reports while open.
  final int? listId;

  static String heroTag(String id) => 'battery-$id';

  static Route<void> route(Device d, {required bool retro, int? listId}) =>
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) =>
            BatteryPage(device: d, retro: retro, listId: listId),
        transitionsBuilder: (_, a, _, child) {
          final c = CurvedAnimation(parent: a, curve: Curves.easeOutBack);
          return FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.12),
                end: Offset.zero,
              ).animate(c),
              child: child,
            ),
          );
        },
      );

  @override
  State<BatteryPage> createState() => _BatteryPageState();
}

class _BatteryPageState extends State<BatteryPage> {
  List<BatterySample> _hist = const [];
  Timer? _poll;
  ({int percent, bool charging})? _live;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    // While open, ask the device every 2 minutes (not in tests).
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _poll = Timer.periodic(const Duration(minutes: 2), (_) => _ask());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Device get _device {
    final id = widget.listId;
    if (id == null) return widget.device;
    return gamingOf(StoreScope.read(context), id).device(widget.device.id) ??
        widget.device;
  }

  Future<void> _load() async {
    final store = StoreScope.read(context);
    final now = await recordBattery(
      store,
      _device,
      _device.companion?.lastSeen ?? DateTime.now(),
    );
    if (mounted) setState(() => _hist = now);
    // Then the readings the background check took.
    final h = await mergeBackgroundBattery(store, widget.device.id);
    if (mounted) setState(() => _hist = h);
  }

  Future<void> _ask() async {
    final link = _device.companion;
    if (link == null) return;
    final r = await fetchReport(link);
    final bat = r?['battery'];
    if (bat is! Map || bat['percent'] is! num || !mounted) return;
    final p = (bat['percent'] as num).round().clamp(0, 100);
    final c = bat['charging'] == true;
    final store = StoreScope.read(context);
    final h = addBatterySample(batteryHistory(store, widget.device.id), (
      at: DateTime.now(),
      percent: p,
      charging: c,
    ));
    await saveBatteryHistory(store, widget.device.id, h);
    if (mounted) {
      setState(() {
        _hist = h;
        _live = (percent: p, charging: c);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final d = _device;
    final retro = widget.retro;
    final base = batteryOf(d);
    if (base == null) {
      return const Scaffold(body: Center(child: Text('No battery reported')));
    }
    final b = _live == null
        ? base
        : (
            percent: _live!.percent,
            charging: _live!.charging,
            stale: false,
            age: Duration.zero,
          );
    final color = retro
        ? retroBatteryColor(b.percent, stale: b.stale)
        : batteryColor(b.percent, stale: b.stale);
    final ink = retro ? const Color(0xFFCDB3E6) : const Color(0xFFA9A6D8);
    final accent = retro ? const Color(0xFFFFB84F) : const Color(0xFF4FD8FF);
    TextStyle pix(double size, Color c) => TextStyle(
      fontFamily: 'PressStart2P',
      fontSize: size,
      height: 1.6,
      color: c,
    );
    TextStyle head(double size, Color c) => retro
        ? pix(size * 0.55, c)
        : TextStyle(
            fontFamily: 'ChakraPetch',
            fontWeight: FontWeight.w700,
            fontSize: size,
            color: c,
          );
    final eta = b.stale ? null : batteryEta(_hist, now: DateTime.now());
    String etaLine() {
      if (b.stale) return 'Last heard ${batteryAge(b.age)}';
      if (eta == null) {
        if (b.percent >= 100 && b.charging) return 'Full';
        return b.charging
            ? 'Learning how fast it charges…'
            : 'Learning how fast it drains…';
      }
      return eta.toFull
          ? 'Full in ~${etaText(eta.minutes)}'
          : '~${etaText(eta.minutes)} left';
    }

    String? etaSub() {
      if (eta == null) return null;
      final at = TimeOfDay.fromDateTime(
        DateTime.now().add(Duration(minutes: eta.minutes)),
      ).format(context);
      return eta.toFull ? 'around $at' : 'empty around $at';
    }

    final h = d.health;
    int? n(String k) => h[k] is num ? (h[k] as num).round() : null;
    final stats = <(String, String)>[
      if (n('batteryTempC') case final c?) ('$c°', 'temp'),
      if (n('batteryCycles') case final c?) ('$c', 'cycles'),
      if (d.batteryHealth >= 0) ('${d.batteryHealth}%', 'health'),
    ];
    final alert = batteryAlertOf(store, d.id);
    Future<void> setAlert(BatteryAlert a) async {
      final ask = a.any && !alert.any;
      await setBatteryAlert(store, d, a);
      if (ask) unawaited(Notifications.request());
    }

    Widget box(Widget child) => Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(retro ? 6 : 16),
      ),
      child: child,
    );
    Widget toggle(
      String key,
      String title,
      String sub,
      bool on,
      ValueChanged<bool> f,
    ) => InkWell(
      key: ValueKey(key),
      onTap: () => f(!on),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                  Text(sub, style: TextStyle(fontSize: 11, color: ink)),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 44,
              height: 26,
              padding: const EdgeInsets.all(3),
              alignment: on ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: on
                    ? (retro
                          ? const Color(0xFFFFB84F)
                          : const Color(0xFF8CFF5A))
                    : Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(retro ? 4 : 13),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color:
                              (retro
                                      ? const Color(0xFFFFB84F)
                                      : const Color(0xFF8CFF5A))
                                  .withValues(alpha: 0.5),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
              child: Container(
                width: 20,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(retro ? 2 : 10),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      key: const ValueKey('battery-page'),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: retro
                ? const [Color(0xFF412858), Color(0xFF321B44)]
                : const [Color(0xFF282F66), Color(0xFF1C2150)],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('battery-close'),
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      retro ? 'BATTERY' : 'Battery',
                      textAlign: TextAlign.center,
                      style: retro
                          ? pix(10, accent)
                          : const TextStyle(
                              fontFamily: 'Manrope',
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: Colors.white,
                            ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              Text(
                d.displayName,
                textAlign: TextAlign.center,
                style: head(20, Colors.white),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                child: Row(
                  children: [
                    BatteryCell(
                      battery: b,
                      retro: retro,
                      height: 190,
                      label: false,
                      heroTag: BatteryPage.heroTag(d.id),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: b.percent.toDouble()),
                            duration: const Duration(milliseconds: 1100),
                            curve: Curves.easeOutCubic,
                            builder: (_, v, _) => Text(
                              '${v.round()}%',
                              key: const ValueKey('battery-page-pct'),
                              style: retro
                                  ? pix(28, Colors.white).copyWith(
                                      shadows: const [
                                        Shadow(
                                          color: Color(0xFFFF4FD8),
                                          offset: Offset(3, 3),
                                        ),
                                      ],
                                    )
                                  : TextStyle(
                                      fontFamily: 'ChakraPetch',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 52,
                                      color: Colors.white,
                                      shadows: [
                                        Shadow(color: color, blurRadius: 18),
                                      ],
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (b.charging && !b.stale) '⚡',
                              retro
                                  ? batteryStatus(b).toUpperCase()
                                  : batteryStatus(b),
                            ].join(' '),
                            key: const ValueKey('battery-page-status'),
                            style: retro
                                ? pix(9, accent)
                                : TextStyle(
                                    fontFamily: 'Manrope',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: Color.lerp(color, Colors.white, 0.5),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              box(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      retro ? etaLine().toUpperCase() : etaLine(),
                      key: const ValueKey('battery-eta'),
                      style: head(19, Colors.white),
                    ),
                    if (etaSub() case final s?)
                      Text(s, style: TextStyle(fontSize: 11, color: ink)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 70,
                      width: double.infinity,
                      child: CustomPaint(
                        key: const ValueKey('battery-chart'),
                        painter: _ChartPainter(
                          _hist,
                          DateTime.now(),
                          retro: retro,
                          color: color,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          retro ? '6H AGO' : '6 h ago',
                          style: retro
                              ? pix(6.5, ink)
                              : TextStyle(fontSize: 10.5, color: ink),
                        ),
                        Text(
                          retro ? 'NOW' : 'now',
                          style: retro
                              ? pix(6.5, ink)
                              : TextStyle(fontSize: 10.5, color: ink),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (stats.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                  child: Row(
                    children: [
                      for (final (v, l) in stats)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(
                                retro ? 6 : 12,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(v, style: head(16, Colors.white)),
                                Text(
                                  l,
                                  style: TextStyle(fontSize: 10.5, color: ink),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (d.companion != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                  child: Text(
                    'BATTERY ALERTS',
                    style: retro
                        ? pix(8.5, accent)
                        : const TextStyle(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            letterSpacing: 0.8,
                            color: Color(0xFFC9C2FF),
                          ),
                  ),
                ),
                box(
                  Column(
                    children: [
                      toggle(
                        'battery-alert-low',
                        "Tell me when it's low",
                        'Checks every 15 min on the same Wi‑Fi',
                        alert.low,
                        (v) => setAlert(alert.copyWith(low: v)),
                      ),
                      if (alert.low)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final l in BatteryAlert.levels)
                                ChoiceChip(
                                  key: ValueKey('battery-level-$l'),
                                  label: Text(
                                    '$l%',
                                    style: retro
                                        ? pix(8, Colors.white)
                                        : const TextStyle(
                                            fontFamily: 'ChakraPetch',
                                            fontWeight: FontWeight.w700,
                                          ),
                                  ),
                                  selected: alert.level == l,
                                  selectedColor: accent.withValues(alpha: 0.3),
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.06,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      retro ? 4 : 10,
                                    ),
                                    side: BorderSide(
                                      color: alert.level == l
                                          ? accent
                                          : Colors.white24,
                                      width: 1.5,
                                    ),
                                  ),
                                  showCheckmark: false,
                                  labelStyle: const TextStyle(
                                    color: Colors.white,
                                  ),
                                  onSelected: (_) =>
                                      setAlert(alert.copyWith(level: l)),
                                ),
                            ],
                          ),
                        ),
                      Divider(color: Colors.white.withValues(alpha: 0.08)),
                      toggle(
                        'battery-alert-full',
                        "Tell me when it's full",
                        'One ping at 100%',
                        alert.full,
                        (v) => setAlert(alert.copyWith(full: v)),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text(
                    'Works while this phone and the device are on the same '
                    'Wi‑Fi and Calm Companion is running on it.',
                    style: TextStyle(fontSize: 11, color: ink),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The last 6 hours: Retro = chunky bars (dim = unplugged), Modern = a
/// smooth glowing line with a fill.
class _ChartPainter extends CustomPainter {
  _ChartPainter(this.h, this.now, {required this.retro, required this.color});
  final List<BatterySample> h;
  final DateTime now;
  final bool retro;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final start = now.subtract(batteryKeep);
    final pts = [
      for (final s in h)
        if (s.at.isAfter(start)) s,
    ];
    double x(DateTime t) =>
        size.width *
        (t.difference(start).inSeconds / batteryKeep.inSeconds).clamp(0, 1);
    double y(int p) => size.height * (1 - p / 100);
    final grid = Paint()..color = Colors.white.withValues(alpha: 0.06);
    for (final p in [25, 50, 75]) {
      canvas.drawRect(Rect.fromLTWH(0, y(p), size.width, 1), grid);
    }
    if (pts.isEmpty) return;
    if (retro) {
      const bars = 14;
      final w = size.width / bars;
      for (var i = 0; i < bars; i++) {
        final t0 = start.add(batteryKeep * (i / bars));
        final t1 = start.add(batteryKeep * ((i + 1) / bars));
        final inBar = pts.where((s) => !s.at.isBefore(t0) && s.at.isBefore(t1));
        final s = inBar.isNotEmpty
            ? inBar.last
            : pts.lastWhere(
                (s) => s.at.isBefore(t0),
                orElse: () => (at: t0, percent: -1, charging: false),
              );
        if (s.percent < 0) continue;
        final top = (y(s.percent) / 4).floorToDouble() * 4;
        final last = i == bars - 1 || t1.isAfter(now);
        canvas.drawRect(
          Rect.fromLTRB(i * w + 1, top, (i + 1) * w - 2, size.height),
          Paint()
            ..color = last
                ? const Color(0xFFFF4FD8)
                : color.withValues(alpha: s.charging ? 1 : 0.6),
        );
        if (t1.isAfter(now)) break;
      }
      return;
    }
    final path = Path()..moveTo(x(pts.first.at), y(pts.first.percent));
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final mx = (x(a.at) + x(b.at)) / 2;
      path.cubicTo(mx, y(a.percent), mx, y(b.percent), x(b.at), y(b.percent));
    }
    final fill = Path.from(path)
      ..lineTo(x(pts.last.at), size.height)
      ..lineTo(x(pts.first.at), size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.4), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 1.5),
    );
    canvas.drawCircle(
      Offset(x(pts.last.at), y(pts.last.percent)),
      4,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_ChartPainter o) =>
      o.h != h || o.retro != retro || o.color != color;
}
