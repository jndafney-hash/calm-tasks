import 'dart:io' show Platform;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'glow_icons.dart';

import '../../core/gaming.dart';
import '../../core/library.dart';
import '../../data/library_store.dart';
import '../store_scope.dart';
import 'gaming_look.dart';
import 'gaming_widgets.dart';

/// Build 286: the device page's sections, in the order you choose.
const deviceSectionIds = [
  'companion',
  'health',
  'storage',
  'emulators',
  'tools',
  'platforms',
  'specs',
  'accessories',
  'notes',
];

String deviceSectionName(String id) => switch (id) {
  'companion' => '📡 Calm Companion',
  'health' => '🩺 Health',
  'storage' => '💾 Storage & games',
  'emulators' => '🕹️ Emulators',
  'tools' => '🧰 Gaming tools',
  'platforms' => '🎮 Gaming platforms',
  'specs' => '⚙️ Specs',
  'accessories' => '🎒 Accessories',
  'notes' => '📝 Notes',
  _ => id,
};

/// Your order first, then any sections that are new since you set it.
List<String> deviceSectionOrder(Device d) => [
  for (final id in d.sectionOrder)
    if (deviceSectionIds.contains(id)) id,
  for (final id in deviceSectionIds)
    if (!d.sectionOrder.contains(id)) id,
];

/// Drag (or ▲▼) to reorder the sections; saved on the device.
Future<void> reorderDeviceSections(
  BuildContext context,
  Device d,
  Future<void> Function(Device) save,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) {
    var order = deviceSectionOrder(d);
    return StatefulBuilder(
      builder: (context, set) {
        Future<void> put(List<String> o) async {
          set(() => order = o);
          await save(d.copyWith(sectionOrder: o));
        }

        void move(int i, int by) {
          final j = i + by;
          if (j < 0 || j >= order.length) return;
          final o = [...order];
          final x = o.removeAt(i);
          o.insert(j, x);
          put(o);
        }

        return SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Reorder sections',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Expanded(
                child: ReorderableListView(
                  key: const ValueKey('device-reorder'),
                  buildDefaultDragHandles: false,
                  onReorderItem: (a, b) {
                    final o = [...order];
                    final x = o.removeAt(a);
                    o.insert(b, x);
                    put(o);
                  },
                  children: [
                    for (final (i, id) in order.indexed)
                      ListTile(
                        key: ValueKey('reorder-$id'),
                        leading: ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_indicator_rounded),
                        ),
                        title: Row(
                          children: [
                            GlowIcon(
                              glyphForCard(id),
                              size: 20,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(plainTitle(deviceSectionName(id))),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: ValueKey('reorder-up-$id'),
                              tooltip: 'Move up',
                              icon: const Icon(Icons.arrow_upward_rounded),
                              onPressed: i == 0 ? null : () => move(i, -1),
                            ),
                            IconButton(
                              key: ValueKey('reorder-down-$id'),
                              tooltip: 'Move down',
                              icon: const Icon(Icons.arrow_downward_rounded),
                              onPressed: i == order.length - 1
                                  ? null
                                  : () => move(i, 1),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  },
);

// ── Storage ───────────────────────────────────────────────────────────

class DriveBars extends StatelessWidget {
  const DriveBars({super.key, required this.device});
  final Device device;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    final scheme = Theme.of(context).colorScheme;
    final drives = device.drives;
    String gb(int mb) => mb >= 1024 * 1024
        ? '${(mb / 1024 / 1024).toStringAsFixed(1)} TB'
        : '${(mb / 1024).round()} GB';
    final free = drives.fold<int>(0, (n, x) => n + x.freeMb);
    final total = drives.fold<int>(0, (n, x) => n + x.totalMb);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: gb(free),
                style:
                    look?.title(size: look.retro ? 15 : 24, color: look.c) ??
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              TextSpan(
                text: '  free of ${gb(total)}',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        for (final (i, x) in drives.indexed) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  x.mount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                '${gb(x.freeMb)} free of ${gb(x.totalMb)}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 5),
          _FillBar(
            key: ValueKey('drive-$i'),
            value: x.usedShare,
            colors: look == null
                ? [scheme.primary, scheme.tertiary]
                : (i.isEven ? [look.a, look.c] : [look.b, look.hud.end]),
            delay: Duration(milliseconds: 150 * i),
          ),
        ],
      ],
    );
  }
}

/// A bar that fills when it appears: in blocks (Retro) or gliding with a
/// little overshoot (Modern).
class _FillBar extends StatelessWidget {
  const _FillBar({
    super.key,
    required this.value,
    required this.colors,
    this.delay = Duration.zero,
  });
  final double value;
  final List<Color> colors;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final look = GamingLook.of(context);
    final retro = look?.retro ?? false;
    final still = MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(retro ? 3 : 99),
      child: Container(
        height: 12,
        color: Colors.white.withValues(alpha: 0.12),
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? value : 0, end: value),
          duration: Duration(milliseconds: 1100) + delay,
          curve: retro ? const StepCurve(10) : Curves.easeOutBack,
          builder: (_, v, _) => FractionallySizedBox(
            widthFactor: v.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Emulators, tools, platforms ──────────────────────────────────────

/// One section of app icons: the device's [kind] apps, in your order.
/// Hold an icon to move it, mark an update, or remove it.
class AppIconSection extends StatelessWidget {
  const AppIconSection({
    super.key,
    required this.device,
    required this.kind,
    required this.save,
  });
  final Device device;
  final AppKind kind;
  final Future<void> Function(Device) save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mine = [
      for (final (i, s) in device.software.indexed)
        if (appKindOf(s.name) == kind) (i, s),
    ];
    if (mine.isEmpty) {
      return Text(switch (kind) {
        AppKind.emulator => 'RetroArch, DuckStation, PCSX2… show up here.',
        AppKind.tool => 'Legion Space, RTSS, Steam ROM Manager…',
        AppKind.platform => 'Steam, Winhanced, Xbox, GOG Galaxy…',
      }, style: TextStyle(color: scheme.onSurfaceVariant));
    }
    return LayoutBuilder(
      builder: (context, box) {
        final per = (box.maxWidth / 82).floor().clamp(3, 8);
        final w = box.maxWidth / per;
        return Wrap(
          runSpacing: 10,
          children: [
            for (final (n, (i, s)) in mine.indexed)
              SizedBox(
                width: w,
                child: AppIcon(
                  key: ValueKey('app-${kind.name}-$n'),
                  item: s,
                  index: n,
                  onTap: () => _menu(context, i, s, mine),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _menu(
    BuildContext context,
    int i,
    SoftwareItem s,
    List<(int, SoftwareItem)> mine,
  ) async {
    final at = mine.indexWhere((x) => x.$1 == i);
    final where = appWhereLabel(s.where);
    final c = await chooseGaming(
      context,
      [
        knownApp(s.name)?.label ?? s.name,
        if (s.version.isNotEmpty) s.version,
        if (where.isNotEmpty) 'found in $where',
      ].join(' · '),
      [
        if (at > 0) '← Move earlier',
        if (at < mine.length - 1) 'Move later →',
        s.update ? 'Updated it' : 'Has an update',
        'Remove',
      ],
    );
    if (c == null) return;
    final opts = [
      if (at > 0) 'earlier',
      if (at < mine.length - 1) 'later',
      'update',
      'remove',
    ];
    final list = [...device.software];
    switch (opts[c]) {
      case 'earlier' || 'later':
        // Swap with its neighbor in this section (other sections keep
        // their places in the list).
        final other = mine[at + (opts[c] == 'earlier' ? -1 : 1)].$1;
        final t = list[i];
        list[i] = list[other];
        list[other] = t;
      case 'update':
        list[i] = s.copyWith(update: !s.update);
      default:
        list.removeAt(i);
    }
    await save(
      device.copyWith(
        software: list,
        state: list.any((x) => x.update) ? DeviceState.update : DeviceState.ok,
      ),
    );
  }
}

final _iconCache = <String, Uint8List?>{};

/// Build 312: an app icon cc sent (base64 PNG), decoded once.
Uint8List? appIconBytes(String b64) {
  if (b64.isEmpty) return null;
  if (_iconCache.length > 200) _iconCache.clear();
  return _iconCache.putIfAbsent(b64, () {
    try {
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  });
}

/// Build 312: where cc found an app, in words.
String appWhereLabel(String where) => switch (where) {
  'installed' => 'Installed programs',
  'start' => 'Start menu',
  'store' => 'Microsoft Store',
  'folder' => 'Emulator folder',
  'steam' => 'Steam',
  'android' => 'Android apps',
  _ => '',
};

/// An app's tile: its color and letters, a dot when it has an update.
/// Retro icons hop in steps; Modern ones float with a soft glow. The loop
/// runs ~30 s after the page opens, then rests.
class AppIcon extends StatefulWidget {
  const AppIcon({
    super.key,
    required this.item,
    required this.index,
    required this.onTap,
  });
  final SoftwareItem item;
  final int index;
  final VoidCallback onTap;

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  Timer? _rest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      return;
    }
    if (!_c.isAnimating && _rest == null) {
      _c.value = (widget.index * 0.13) % 1;
      _c.repeat();
      // Build 357: keeps moving; only tests rest (so they settle).
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        _rest = Timer(const Duration(seconds: 30), () {
          if (mounted) {
            _c.animateTo(1, duration: const Duration(milliseconds: 300));
          }
        });
      }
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
    final retro = look?.retro ?? false;
    final k = knownApp(widget.item.name);
    final label = k?.label ?? widget.item.name;
    final short = k?.short ?? _initials(widget.item.name);
    final color = Color(k?.color ?? artColors(widget.item.name).$1);
    final glow = look?.a ?? Theme.of(context).colorScheme.primary;
    final png = appIconBytes(widget.item.icon);
    final tile = Container(
      width: 54,
      height: 54,
      alignment: Alignment.center,
      clipBehavior: png == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        // Build 312: the app's own icon from cc sits on a soft tile.
        color: png == null ? color : const Color(0xFF1E2238),
        borderRadius: BorderRadius.circular(retro ? 9 : 18),
        border: Border.all(color: glow.withValues(alpha: 0.45), width: 2),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: png != null
          ? Padding(
              padding: const EdgeInsets.all(7),
              child: Image.memory(
                png,
                key: ValueKey('app-real-icon-${widget.item.name}'),
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Text(short),
              ),
            )
          : Text(
              short,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
    );
    return InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, child) {
                    final t = _c.value;
                    if (retro) {
                      // A quick 3-frame hop, then a pause.
                      final hop = t < 0.25
                          ? ((t / 0.25 * 3).floor() == 1 ? -6.0 : -3.0)
                          : 0.0;
                      return Transform.translate(
                        offset: Offset(0, t < 0.25 ? hop : 0),
                        child: child,
                      );
                    }
                    final s = math.sin(t * 2 * math.pi);
                    return Transform.translate(
                      offset: Offset(0, -2.5 - 2.5 * s),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: glow.withValues(alpha: 0.18 + 0.18 * s),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: child,
                      ),
                    );
                  },
                  child: tile,
                ),
                if (widget.item.update)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB84F),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: look?.bg ?? Colors.white,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
            if (widget.item.version.isNotEmpty)
              Text(
                widget.item.version,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _initials(String name) {
  final w = name.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (w.isEmpty) return '?';
  if (w.length == 1) return w.first.substring(0, w.first.length.clamp(1, 2));
  return '${w[0][0]}${w[1][0]}'.toUpperCase();
}

// ── Library ───────────────────────────────────────────────────────────

/// One card in a device's library.
class LibraryEntry {
  const LibraryEntry(
    this.title,
    this.source, {
    this.id = '',
    this.art = '',
    this.system = '',
  });
  final String title;
  final String source;
  final String id;
  final String art;

  /// Build 296: the console for ROMs ("SNES"), from your game if known.
  final String system;
}

/// Everything cc reported for [d] (with Steam art where it can), plus the
/// games you marked as on it; one card per title.
///
/// Build 308: only what is installed on it (cc's installed games, else the
/// titles it reported), never every game you own elsewhere.
List<LibraryEntry> deviceLibrary(
  List<OwnedGame> owned,
  Device d,
  List<Game> marked,
) {
  final art = {
    for (final o in owned)
      if (o.art.isNotEmpty) o.title.toLowerCase(): o.art,
  };
  final seen = <String>{};
  final out = <LibraryEntry>[];
  for (final e in shelfLibrary(const [], const [], marked)) {
    if (seen.add(e.title.toLowerCase())) out.add(e);
  }
  final here = d.installed.isNotEmpty
      ? d.installed
      : [for (final t in d.reportedGames) ReportedGame(t, source: 'steam')];
  for (final g in here) {
    if (!seen.add(g.title.toLowerCase())) continue;
    out.add(
      LibraryEntry(
        g.title,
        g.source.isEmpty ? 'steam' : g.source,
        id: g.id,
        art:
            art[g.title.toLowerCase()] ??
            (g.source == 'steam' && g.id.isNotEmpty ? steamArt(g.id) : ''),
      ),
    );
  }
  out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return out;
}

/// Build 298: everything you have, from every device and store, plus every
/// game you added ([only] = just that device's).
List<LibraryEntry> shelfLibrary(
  List<OwnedGame> owned,
  List<Device> devices,
  List<Game> marked, {
  Device? only,
}) {
  final seen = <String>{};
  final out = <LibraryEntry>[];
  void add(LibraryEntry e) {
    if (seen.add(e.title.toLowerCase())) out.add(e);
  }

  for (final g in marked) {
    add(
      LibraryEntry(
        g.title,
        g.emulated ? 'rom' : (g.steamId.isNotEmpty ? 'steam' : 'game'),
        id: g.steamId,
        art: g.art.isNotEmpty
            ? g.art
            : g.steamId.isNotEmpty
            ? steamArt(g.steamId)
            : '',
        system: g.emulated ? g.system : '',
      ),
    );
  }
  for (final o in owned) {
    if (only != null && o.from != only.id) continue;
    add(
      LibraryEntry(
        o.title,
        o.source,
        id: o.id,
        art: o.art.isNotEmpty
            ? o.art
            : o.source == 'steam' && o.id.isNotEmpty
            ? steamArt(o.id)
            : '',
      ),
    );
  }
  for (final d in devices) {
    for (final t in d.reportedGames) {
      add(LibraryEntry(t, 'steam'));
    }
  }
  out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return out;
}

String sourceLabel(String s) => switch (s) {
  'steam' => 'Steam',
  'winhanced' => 'Winhanced',
  'gog' => 'GOG',
  'epic' => 'Epic',
  'xbox' => 'Xbox',
  'ea' => 'EA',
  'ubisoft' => 'Ubisoft',
  'battlenet' => 'Battle.net',
  'emulators' || 'rom' => 'ROM',
  'game' => 'Yours',
  _ => s.isEmpty ? 'Other' : '${s[0].toUpperCase()}${s.substring(1)}',
};

class DeviceLibrary extends StatefulWidget {
  const DeviceLibrary({
    super.key,
    required this.listId,
    required this.device,
    required this.marked,
    required this.onOpen,
  });
  final int listId;
  final Device device;
  final List<Game> marked;
  final void Function(LibraryEntry) onOpen;

  @override
  State<DeviceLibrary> createState() => _DeviceLibraryState();
}

class _DeviceLibraryState extends State<DeviceLibrary> {
  String _q = '';
  String _src = '';
  int _shown = 24;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final look = GamingLook.of(context);
    final scheme = Theme.of(context).colorScheme;
    final all = deviceLibrary(
      LibraryStore.owned(store, widget.listId),
      widget.device,
      widget.marked,
    );
    final sources = {for (final e in all) e.source}.toList()..sort();
    final q = _q.trim().toLowerCase();
    final list = [
      for (final e in all)
        if ((_src.isEmpty || e.source == _src) &&
            (q.isEmpty || e.title.toLowerCase().contains(q)))
          e,
    ];
    final r = look?.radius ?? 18;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          [
            '${all.length} ${all.length == 1 ? 'game' : 'games'}',
            if (widget.device.romCount > 0) '${widget.device.romCount} ROMs',
          ].join(' · '),
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('library-search'),
          onChanged: (v) => setState(() {
            _q = v;
            _shown = 24;
          }),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Search ${all.length} games',
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.08),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(99),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        if (sources.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final s in ['', ...sources])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      key: ValueKey('library-src-${s.isEmpty ? 'all' : s}'),
                      label: Text(s.isEmpty ? 'All' : sourceLabel(s)),
                      selected: _src == s,
                      onSelected: (_) => setState(() {
                        _src = s;
                        _shown = 24;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (list.isEmpty)
          Text(
            all.isEmpty
                ? 'Pair Calm Companion to see every game on this device.'
                : 'No games match.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          )
        else
          GridView.builder(
            key: const ValueKey('library-grid'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 130,
              childAspectRatio: 2 / 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: list.length.clamp(0, _shown),
            itemBuilder: (_, i) => _LibraryCard(
              key: ValueKey('library-card-${list[i].title}'),
              entry: list[i],
              radius: r * 0.7,
              onTap: () => widget.onOpen(list[i]),
            ),
          ),
        if (list.length > _shown)
          TextButton(
            key: const ValueKey('library-more'),
            onPressed: () => setState(() => _shown += 36),
            child: Text('Show more (${list.length - _shown})'),
          ),
      ],
    );
  }
}

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({
    super.key,
    required this.entry,
    required this.radius,
    required this.onTap,
  });
  final LibraryEntry entry;
  final double radius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (a, b) = artColors(entry.title);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Material(
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(radius),
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(a), Color(b)],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (entry.art.startsWith('https://'))
                Image.network(
                  entry.art,
                  fit: BoxFit.cover,
                  cacheWidth: (130 * dpr).round(),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    sourceLabel(entry.source).toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(7, 18, 7, 7),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: Text(
                    entry.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Build 290: what Calm Companion reads on the device itself (temps,
/// battery, memory, uptime, disk health) as glowing tiles.
class DeviceHealthView extends StatelessWidget {
  const DeviceHealthView({super.key, required this.device});
  final Device device;

  @override
  Widget build(BuildContext context) {
    final h = device.health;
    int? n(String k) => h[k] is num ? (h[k] as num).round() : null;
    final look = GamingLook.of(context);
    final warm = const Color(0xFFFF7A59), cool = const Color(0xFF4FD8FF);
    Color temp(int c) => c >= 85
        ? const Color(0xFFFF4F6A)
        : c >= 70
        ? const Color(0xFFFFB84F)
        : cool;
    final tiles = <(String, String, Color)>[
      if (n('cpuTempC') case final c?) ('$c°C', 'CPU', temp(c)),
      if (n('gpuTempC') case final c?) ('$c°C', 'GPU', temp(c)),
      if (n('batteryPercent') case final p?)
        ('$p%', h['charging'] == true ? 'battery ⚡' : 'battery', cool),
      if (device.batteryHealth >= 0)
        (
          '${device.batteryHealth}%',
          'battery health',
          device.batteryHealth < 80 ? warm : cool,
        ),
      if (n('batteryCycles') case final c?) ('$c', 'charge cycles', cool),
      if (n('batteryTempC') case final c?) ('$c°C', 'battery', temp(c + 25)),
      if (n('cpuLoadPercent') case final l?)
        ('$l%', 'CPU busy', l > 85 ? warm : cool),
      if (n('ramFreeMb') case final f?)
        (
          '${(f / 1024).toStringAsFixed(1)} GB',
          device.ramGb > 0 ? 'free of ${device.ramGb} GB RAM' : 'RAM free',
          cool,
        ),
      if (n('uptimeMin') case final m?)
        (
          m >= 1440
              ? '${m ~/ 1440} d'
              : m >= 60
              ? '${m ~/ 60} h'
              : '$m min',
          'on since restart',
          cool,
        ),
    ];
    final disks = [
      for (final x in (h['disks'] as List?) ?? const [])
        if (x is Map && x['name'] is String) x,
    ];
    if (tiles.isEmpty && disks.isEmpty) {
      return Text(
        device.companion == null
            ? 'Pair Calm Companion on this device to see its temperatures, '
                  'battery and disk health.'
            : 'Press Check now: the next report brings its health.',
        key: const ValueKey('health-empty'),
        style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
      );
    }
    return Column(
      key: const ValueKey('device-health'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, (big, small, c)) in tiles.indexed)
              Container(
                key: ValueKey('health-$i'),
                width: 104,
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: c.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(look?.radius ?? 16),
                  border: Border.all(color: c.withValues(alpha: 0.35)),
                  boxShadow: [
                    BoxShadow(color: c.withValues(alpha: 0.12), blurRadius: 8),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      big,
                      style: (look?.title() ?? const TextStyle()).copyWith(
                        color: c,
                        fontSize: look?.retro == true ? 11 : 17,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      small,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        for (final x in disks) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              GlowIcon(
                GlowGlyph.disk,
                size: 18,
                color: x['status'] == 'Healthy' || x['status'] == null
                    ? cool
                    : warm,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${x['name']}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                [
                  if (x['status'] is String) '${x['status']}',
                  if (x['wearPercent'] is num) '${x['wearPercent']}% worn',
                  if (x['tempC'] is num) '${x['tempC']}°C',
                ].join(' · '),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Build 308: what is on this device: games vs ROMs vs everything else on
/// its drives, the biggest things here, and the way into the shelf.
class DeviceGamesHere extends StatelessWidget {
  const DeviceGamesHere({
    super.key,
    required this.device,
    required this.count,
    required this.onSeeAll,
    required this.onFullShelf,
  });
  final Device device;

  /// Games on this device (installed, plus the ones you marked).
  final int count;
  final VoidCallback onSeeAll;
  final VoidCallback onFullShelf;

  static String size(int mb) => mb >= 1024 * 1024
      ? '${(mb / 1024 / 1024).toStringAsFixed(1)} TB'
      : mb >= 1024
      ? '${(mb / 1024).round()} GB'
      : '$mb MB';

  @override
  Widget build(BuildContext context) {
    final d = device;
    final look = GamingLook.of(context);
    final scheme = Theme.of(context).colorScheme;
    final games = d.gamesMb, roms = d.romsMb;
    final used = d.drives.fold<int>(0, (n, x) => n + x.totalMb - x.freeMb);
    final total = d.drives.fold<int>(0, (n, x) => n + x.totalMb);
    final other = math.max(0, used - games - roms);
    final cGames = look?.b ?? const Color(0xFF7C8CFF);
    final cRoms = look?.a ?? const Color(0xFFFF6B9A);
    const cOther = Color(0xFF9AA0C8);
    final big = <(String, String, int, Color)>[
      for (final g in d.installed)
        if (g.sizeMb > 0) (g.title, sourceLabel(g.source), g.sizeMb, cGames),
      for (final r in d.romSets)
        if (r.sizeMb > 0)
          (
            '${r.system.toUpperCase()} ROMs · ${r.count}',
            'ROMs',
            r.sizeMb,
            cRoms,
          ),
    ]..sort((a, b) => b.$3.compareTo(a.$3));
    Widget dot(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          t,
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
      ],
    );
    return Column(
      key: const ValueKey('device-games-here'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (total > 0 && (games > 0 || roms > 0)) ...[
          const SizedBox(height: 12),
          // One bar for every drive: games, ROMs, everything else, free.
          ClipRRect(
            key: const ValueKey('device-space-split'),
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  for (final (mb, c) in [
                    (games, cGames),
                    (roms, cRoms),
                    (other, cOther),
                  ])
                    if (mb > 0)
                      Expanded(
                        flex: math.max(1, mb * 1000 ~/ total),
                        child: ColoredBox(color: c),
                      ),
                  Expanded(
                    flex: math.max(1, (total - used) * 1000 ~/ total),
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              if (games > 0) dot(cGames, 'Games ${size(games)}'),
              if (roms > 0) dot(cRoms, 'ROMs ${size(roms)}'),
              if (other > 0) dot(cOther, 'Other ${size(other)}'),
            ],
          ),
        ],
        if (big.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            'Biggest here',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          for (final (i, b) in big.take(5).indexed)
            Padding(
              key: ValueKey('device-big-$i'),
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [b.$4, b.$4.withValues(alpha: 0.45)],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      b.$1.isEmpty ? '?' : b.$1.characters.first,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          b.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    size(b.$3),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFFF2B544),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const ValueKey('device-see-all'),
                onPressed: count == 0 ? null : onSeeAll,
                child: Text(
                  count == 0 ? 'No games here yet' : 'See all $count here ›',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonal(
                key: const ValueKey('device-full-shelf'),
                onPressed: onFullShelf,
                child: const Text(
                  'Full Game shelf ›',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
