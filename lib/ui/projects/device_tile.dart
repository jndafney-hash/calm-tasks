import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../widgets/bouncy.dart';
import 'device_here.dart';
import 'battery_cell.dart';
import 'gaming_widgets.dart';

/// Build 308: how many games are on [d]: what cc found installed (or the
/// titles it reported) plus games you marked as on it.
int gamesHereCount(Device d, List<Game> games) {
  final titles = <String>{
    for (final g in d.installed) g.title.toLowerCase(),
    if (d.installed.isEmpty)
      for (final t in d.reportedGames) t.toLowerCase(),
    for (final g in games)
      if (g.installedOn.contains(d.id)) g.title.toLowerCase(),
  };
  return titles.length;
}

int romsHereCount(Device d) => d.romSets.isNotEmpty
    ? d.romSets.fold(0, (n, r) => n + r.count)
    : d.romCount;

/// Build 308: a big, bubbly device tile: its photo (or drawing) on a color
/// blob, the nickname, games and ROMs here, a red count of updates to do
/// and a cc dot (green = Calm Companion answered in the last hour).
class DeviceBubbleTile extends StatelessWidget {
  const DeviceBubbleTile({
    super.key,
    required this.device,
    required this.games,
    required this.onTap,
    this.width = 150,
  });
  final Device device;

  /// Games on it (see [gamesHereCount]).
  final int games;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final d = device;
    final tint = Color(d.vibeColor != 0 ? d.vibeColor : 0xFF6C5CE7);
    final updates = d.software.where((s) => s.update).length;
    final roms = romsHereCount(d);
    final hasPhoto = d.photo.isNotEmpty && File(d.photo).existsSync();
    final connected = deviceConnected(d);
    final free = d.drives.isNotEmpty
        ? d.drives.fold<int>(0, (n, x) => n + x.freeMb) / 1024
        : d.freeGb.toDouble();
    final total = d.drives.isNotEmpty
        ? d.drives.fold<int>(0, (n, x) => n + x.totalMb) / 1024
        : d.storageGb.toDouble();
    final sub = [
      if (d.nickname.trim().isNotEmpty) d.name,
      if (games > 0) '$games ${games == 1 ? 'game' : 'games'}',
      if (roms > 0) '$roms ROMs',
    ].join(' · ');
    final pic = DeviceIcon(d, size: hasPhoto ? 74 : 66);
    final battery = batteryOf(d);
    return Bouncy(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.85, end: 1),
        duration: const Duration(milliseconds: 600),
        curve: Curves.elasticOut,
        builder: (_, v, child) => Transform.scale(scale: v, child: child),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withValues(alpha: 0.14),
                Colors.white.withValues(alpha: 0.06),
              ],
            ),
            border: Border.all(
              color: (connected ? const Color(0xFF5CF0A0) : tint).withValues(
                alpha: 0.35,
              ),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(color: tint.withValues(alpha: 0.18), blurRadius: 14),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: ValueKey('device-tile-${d.id}'),
              borderRadius: BorderRadius.circular(26),
              onTap: onTap,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 82,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: width * 0.78,
                                height: 70,
                                decoration: BoxDecoration(
                                  borderRadius: const BorderRadius.all(
                                    Radius.elliptical(90, 60),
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
                              ),
                              // Build 338: the battery ring and % pill.
                              if (battery != null)
                                BatteryRing(
                                  key: ValueKey('device-tile-battery-${d.id}'),
                                  battery: battery,
                                  size: 80,
                                ),
                              pic,
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          d.displayName,
                          key: ValueKey('device-tile-name-${d.id}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                        // Build 365: the % pill sits under the name, so the
                        // device's picture stays front and center.
                        if (battery != null) ...[
                          const SizedBox(height: 3),
                          BatteryPill(
                            key: ValueKey('device-tile-battery-pill-${d.id}'),
                            battery: battery,
                          ),
                          const SizedBox(height: 2),
                        ],
                        Text(
                          sub,
                          maxLines: battery != null ? 1 : 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.25,
                            color: Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                        const Spacer(),
                        if (total > 0 && free >= 0)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: SizedBox(
                              height: 5,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  const ColoredBox(color: Colors.white24),
                                  FractionallySizedBox(
                                    alignment: Alignment.centerLeft,
                                    widthFactor: (1 - free / total).clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Color(0xFFFF7A59),
                                            Color(0xFF4FD8FF),
                                          ],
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
                  ),
                  if (updates > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _Dot(
                        key: ValueKey('device-tile-updates-${d.id}'),
                        color: const Color(0xFFFF4D5E),
                        child: Text(
                          '$updates',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  if (d.companion != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Tooltip(
                        message: connected
                            ? 'Calm Companion connected'
                            : 'Calm Companion paired, not heard from lately',
                        child: _Dot(
                          key: ValueKey(
                            'device-tile-cc-${connected ? 'on' : 'off'}-${d.id}',
                          ),
                          color: connected
                              ? const Color(0xFF2ED47A)
                              : Colors.white.withValues(alpha: 0.22),
                          // Build 312: the Calm Companion logo.
                          child: CcLogo(size: 18, on: connected),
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

class _Dot extends StatelessWidget {
  const _Dot({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 700),
    curve: Curves.elasticOut,
    builder: (_, v, c) => Transform.scale(scale: v, child: c),
    child: Container(
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(99),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8),
        ],
      ),
      child: child,
    ),
  );
}
