import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/hobby_kit.dart';
import '../../core/models.dart';
import '../../core/page_theme.dart';
import '../../data/task_store.dart';
import '../../core/clay.dart' show lowClay;
import '../projects/clay_ui.dart' show clayOf;
import 'clay_today.dart';
import 'gaming_today.dart';
import 'ring_card.dart';
import 'home_screen.dart' show newProject;
import '../projects/project_logo.dart' show projectIconOf;
import '../../core/task_logic.dart' show ListSummary;
import 'print_today.dart';
import '../projects/gaming_ui.dart' show openGame, openDevice;
import '../projects/gaming_widgets.dart'
    show GameArt, gamingOf, modernMode, stateColor;
import '../projects/hobby_kit_ui.dart';
import '../projects/page_theme_ui.dart';
import '../../core/print3d.dart';
import '../projects/print_ui.dart' show printOf, PrintPage;
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../widgets/shortcut_dock.dart';

/// One card on Today for a hobby with its own page (build 261): Gaming,
/// Clay, 3D printing, Plants. Quick info, what's moving, its projects as
/// small icons ([projects]), then its shortcuts. Tap to open its page.
class HobbyTodayCard extends StatelessWidget {
  const HobbyTodayCard({super.key, required this.area, required this.projects});
  final TaskList area;
  final Widget? projects;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final theme = pageThemeOf(store, area.id);
    if (theme == null) return const SizedBox.shrink();
    // Build 290: Gaming gets its split-screen card.
    if (theme.motif == PageMotif.pixels) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: GamingTodayCard(area: area, projects: projects),
      );
    }
    // Build 381: 3D printing gets its build-plate ring card.
    if (theme.motif == PageMotif.printer) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: PrintTodayCard(area: area, projects: projects),
      );
    }
    // Build 328: Clay gets its Craft mat card (Molding + Pottery).
    if (theme.motif == PageMotif.clay || theme.motif == PageMotif.wheel) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ClayTodayCard(area: area, projects: projects),
      );
    }
    final ink = Color(theme.ink);
    final dark =
        ThemeData.estimateBrightnessForColor(Color(theme.bottom)) ==
        Brightness.dark;
    final info = _info(context, store, theme.motif);
    final cardText = dark ? Colors.white : const Color(0xFF1D1F27);
    // Build 385 (render r-cards-vibe-layout): the vibe-code layout here
    // too. One ring per project inside the hobby (filled with its tasks
    // done); tap one for its next task and Open.
    final index = store.index;
    final subs = [
      for (final l in index.childLists(area.id))
        (l, index.summaryOf(l, store.now)),
    ];
    final open = subs.fold(0, (n, x) => n + x.$2.open);
    final late = subs.fold(0, (n, x) => n + x.$2.overdue);
    final look = RingCardLook(
      ink: dark ? ink : cardText,
      sub: cardText.withValues(alpha: 0.7),
      label: cardText.withValues(alpha: 0.9),
      track: cardText.withValues(alpha: 0.16),
      iconFill: Color.alphaBlend(
        Color(theme.bottom).withValues(alpha: 0.5),
        Colors.white,
      ),
      pickFill: cardText.withValues(alpha: 0.08),
      titleStyle: const TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w800,
        fontSize: 21,
      ),
      summaryStyle: const TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 10.5,
      ),
      ringLabelStyle: const TextStyle(
        fontFamily: 'Manrope',
        fontWeight: FontWeight.w700,
        fontSize: 11.5,
      ),
      ringSubStyle: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9),
    );
    return DefaultTextStyle.merge(
      style: TextStyle(color: cardText),
      child: ProjectRingCard(
        areaId: area.id,
        prefix: 'hobby-ring',
        look: look,
        live: open > 0,
        background: ThemedHeader(
          theme: theme,
          onPage: true,
          loop: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(theme.top).withValues(alpha: 0),
                  Color(theme.bottom).withValues(alpha: 0.35),
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
        title: area.name,
        summary: [
          '// ${subs.length} ${subs.length == 1 ? 'project' : 'projects'}',
          '$open open',
          if (late > 0) '$late late',
          if (subs.isEmpty && info.subtitle.isNotEmpty) info.subtitle,
        ].join(' · '),
        icon: Text(
          _emoji(store, area.id, theme.motif),
          style: const TextStyle(fontSize: 27),
        ),
        items: [
          for (final (l, sum) in subs)
            RingItem(
              id: 'p-${l.id}',
              label: l.name,
              sub: sum.open + sum.done == 0
                  ? 'no tasks'
                  : sum.open == 0
                  ? 'all done'
                  : '${sum.done}/${sum.open + sum.done}',
              fraction: sum.open + sum.done == 0
                  ? 0
                  : sum.done / (sum.open + sum.done),
              color: Color(l.color),
              dashed: sum.open + sum.done == 0,
              badge: sum.overdue > 0 ? const Color(0xFFFF5F7A) : null,
              picture: ColoredBox(
                color: Color(l.color).withValues(alpha: 0.25),
                child: Center(
                  child: projectIconOf(store, l.id) != null
                      ? Icon(
                          projectIconOf(store, l.id),
                          size: 20,
                          color: cardText,
                        )
                      : Text(
                          l.name.isEmpty ? '?' : l.name.characters.first,
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: cardText,
                          ),
                        ),
                ),
              ),
              onOpen: () =>
                  Navigator.of(context).push(ProjectScreen.route(l.id)),
            ),
        ],
        trailing: AddRing(
          key: ValueKey('hobby-ring-add-${area.id}'),
          look: look,
          label: '+ project',
          onTap: () => newProject(context, area: area),
        ),
        panel: (context, it) {
          final (l, sum) = subs.firstWhere((x) => 'p-${x.$1.id}' == it.id);
          return _SubPanel(list: l, summary: sum, dark: dark);
        },
        under: info.stats.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Row(
                  children: [
                    for (final (i, (big, small, warn))
                        in info.stats.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _Tile(
                          dark: dark,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                big,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: warn ? const Color(0xFFD94A3A) : null,
                                ),
                              ),
                              Text(
                                small,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cardText.withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
        footer: [
          if (info.items.isNotEmpty) ...[
            _Label(info.itemsLabel, cardText),
            ...info.items,
          ],
          // Build 290: every hobby card ends with its apps row.
          _Label('📱 APPS', cardText),
          ShortcutDock(store: store, listId: area.id, onCard: true),
        ],
      ),
    );
  }

  _Info _info(BuildContext context, TaskStore store, PageMotif m) =>
      switch (m) {
        PageMotif.pixels => _gaming(context, store),
        PageMotif.clay || PageMotif.wheel => _clay(context, store),
        PageMotif.printer => _print(context, store),
        _ => switch (kitFor(store, area.id)) {
          final kit? => _kit(context, store, kit),
          null => const _Info(),
        },
      };

  _Info _gaming(BuildContext context, TaskStore store) {
    final d = gamingOf(store, area.id);
    final playing = d.allPlaying;
    final needs = [
      for (final x in d.devices)
        if (x.state != DeviceState.ok) x,
    ];
    final modern = modernMode(store, area.id);
    return _Info(
      subtitle: modern ? '🎮 Modern · 🕹️ Retro' : '🕹️ Retro · 🎮 Modern',
      stats: [
        ('${playing.length}', 'playing now', false),
        ('${d.devices.length}', 'devices', false),
        (
          '${needs.length}',
          needs.length == 1 ? 'needs an update' : 'need updates',
          needs.isNotEmpty,
        ),
      ],
      itemsLabel: 'PLAYING NOW',
      items: [
        if (playing.isNotEmpty)
          SizedBox(
            height: 74,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final g in playing)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: SizedBox(
                      width: 124,
                      child: GestureDetector(
                        key: ValueKey('hobby-game-${g.id}'),
                        onTap: () => openGame(context, area.id, g.id),
                        child: GameArt(
                          game: g,
                          height: 74,
                          radius: 12,
                          subtitle: g.emulated
                              ? '🕹️ ${g.system}'
                              : '🎮 ${g.system}',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        for (final x in needs.take(2))
          _Row(
            key: ValueKey('hobby-device-${x.id}'),
            lead: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: stateColor(x.state),
                shape: BoxShape.circle,
              ),
            ),
            title: x.name,
            sub: x.stateNote.isEmpty ? 'Update ready' : x.stateNote,
            onTap: () => openDevice(context, area.id, x.id),
          ),
      ],
    );
  }

  _Info _clay(BuildContext context, TaskStore store) {
    final d = clayOf(store, area.id);
    final pottery = potteryMode(store, area.id);
    final going = [
      for (final p in d.pieces)
        if (p.pottery == pottery && !p.finished) p,
    ];
    final now = store.now;
    final next = ([
      for (final c in d.classes)
        if (c.when.isAfter(now)) c,
    ]..sort((a, b) => a.when.compareTo(b.when))).firstOrNull;
    final low = pottery
        ? [
            for (final c in d.glazes)
              if (c.low) c.name,
          ]
        : lowClay(d);
    final bake = d.bake;
    return _Info(
      subtitle: pottery ? '🏺 Pottery · 🧸 Molding' : '🧸 Molding · 🏺 Pottery',
      stats: [
        ('${going.length}', 'pieces going', false),
        if (!pottery && bake != null)
          (
            _mmss(bake.remaining(now)),
            bake.running ? 'bake left' : 'bake paused',
            false,
          )
        else if (next != null)
          (_when(next.when, now), next.title, false)
        else
          ('${d.pieces.where((p) => p.finished).length}', 'finished', false),
        (
          '${low.length}',
          low.length == 1 ? 'running low' : 'running low',
          low.isNotEmpty,
        ),
      ],
      itemsLabel: 'MOVING ALONG',
      items: [
        for (final p in going.take(3))
          _Row(
            key: ValueKey('hobby-piece-${p.id}'),
            lead: Text(p.emoji, style: const TextStyle(fontSize: 21)),
            title: p.name,
            dots: (p.stage, p.stages.length),
            pill: p.stageLabel,
          ),
        if (low.isNotEmpty)
          _Row(
            lead: const Text('🎨', style: TextStyle(fontSize: 21)),
            title: pottery ? 'Glazes' : 'Clay Stash',
            sub: '${low.join(', ')} · low',
            warn: true,
          ),
      ],
    );
  }

  /// Build 363: prints from the 3D printing page, with the printer's
  /// maintenance still from its kit.
  _Info _print(BuildContext context, TaskStore store) {
    final d = printOf(store, area.id);
    final now = store.now;
    final kit = kitDataOf(store, area.id);
    final due = kit.dueNow(printingKit, now);
    final printing = [
      for (final p in d.prints)
        if (p.stage == 3) p,
    ];
    final next = [
      for (final p in d.prints)
        if (p.stage > 0 && p.stage < 3) p,
    ];
    final low = d.lowSpools;
    return _Info(
      subtitle: '🧩 Prints · 🛠️ Printer',
      stats: [
        ('${printing.length}', 'printing', false),
        ('${d.prints.where((p) => p.stage < 3).length}', 'in the queue', false),
        (
          '${low.length}',
          low.length == 1 ? 'spool low' : 'spools low',
          low.isNotEmpty,
        ),
      ],
      itemsLabel: 'NOW',
      items: [
        for (final p in [...printing, ...next].take(2))
          _Row(
            key: ValueKey('hobby-print-${p.id}'),
            lead: Text(p.emoji, style: const TextStyle(fontSize: 21)),
            title: p.name,
            dots: (p.stage, printStages.length),
            pill: printStages[p.stage],
            onTap: () =>
                Navigator.of(context).push(PrintPage.route(area.id, p.id)),
          ),
        for (final i in due.take(2))
          _Row(
            key: ValueKey('hobby-due-${i.id}'),
            lead: const Text('🧽', style: TextStyle(fontSize: 21)),
            title: i.name,
            sub: 'every ${i.every} days · tap when done',
            pill: i.dueIn(now) < 0 ? '${-i.dueIn(now)} d late' : 'Today',
            strong: true,
            onTap: () => saveKitData(
              store,
              area.id,
              kit.upsert('maintenance', i.copyWith(lastDone: now)),
            ),
          ),
        if (low.isNotEmpty)
          _Row(
            key: const ValueKey('hobby-print-low'),
            lead: const Text('🧵', style: TextStyle(fontSize: 21)),
            title: 'Filament',
            sub:
                '${low.take(3).map((s) => '${s.name} ${s.grams} g').join(', ')} · low',
            warn: true,
          ),
      ],
    );
  }

  _Info _kit(BuildContext context, TaskStore store, HobbyKit kit) {
    final d = kitDataOf(store, area.id);
    final now = store.now;
    final stageCard = kit.modes.first.cards.firstWhere(
      (c) => c.kind == CardKind.stages,
    );
    final active = [
      for (final i in d.of(stageCard.id))
        if (i.stage > 0 && i.stage < stageCard.stages.length - 1) i,
    ];
    final queued = [
      for (final i in d.of(stageCard.id))
        if (i.stage == 0) i,
    ];
    final lowNames = <String>[
      for (final m in kit.modes)
        for (final c in m.cards)
          for (final i in d.of(c.id))
            if ((c.kind == CardKind.amounts && i.amount <= c.lowBelow) ||
                (c.kind == CardKind.chips && i.low))
              i.name,
    ];
    final due = d.dueNow(kit, now);
    final printer = kit.id == 'printer';
    Future<void> markDone(KitItem it) async {
      var next = d;
      for (final m in kit.modes) {
        for (final c in m.cards) {
          if (d.of(c.id).any((x) => x.id == it.id)) {
            next = next.upsert(c.id, it.copyWith(lastDone: now));
          }
        }
      }
      await saveKitData(store, area.id, next);
    }

    return _Info(
      subtitle: kit.modes.map((m) => m.label).join(' · '),
      stats: [
        ('${active.length}', printer ? 'in progress' : 'growing', false),
        if (printer)
          ('${queued.length}', 'in the queue', false)
        else
          ('${due.length}', 'care due', due.isNotEmpty),
        ('${lowNames.length}', 'running low', lowNames.isNotEmpty),
      ],
      itemsLabel: 'NOW',
      items: [
        for (final i in active.take(2))
          _Row(
            key: ValueKey('hobby-kit-${i.id}'),
            lead: Text(
              printer ? '🧩' : '🫙',
              style: const TextStyle(fontSize: 21),
            ),
            title: i.name,
            dots: (i.stage, stageCard.stages.length),
            pill: stageCard.stages[i.stage],
          ),
        for (final i in due.take(3))
          _Row(
            key: ValueKey('hobby-due-${i.id}'),
            lead: Text(
              printer ? '🧽' : '💧',
              style: const TextStyle(fontSize: 21),
            ),
            title: i.name,
            sub: 'every ${i.every} days · tap when done',
            pill: i.dueIn(now) < 0 ? '${-i.dueIn(now)} d late' : 'Today',
            strong: true,
            onTap: () => markDone(i),
          ),
        if (lowNames.isNotEmpty)
          _Row(
            lead: Text(
              printer ? '🧵' : '🪴',
              style: const TextStyle(fontSize: 21),
            ),
            title: printer ? 'Filament & parts' : 'Supplies',
            sub: '${lowNames.take(3).join(', ')} · low',
            warn: true,
          ),
      ],
    );
  }
}

String _emoji(TaskStore store, int id, PageMotif m) => switch (m) {
  PageMotif.pixels => '🎮',
  PageMotif.wheel => '🏺',
  PageMotif.clay => potteryMode(store, id) ? '🏺' : '🧸',
  PageMotif.printer => '🖨️',
  PageMotif.terrarium => '🌿',
  _ => '✨',
};

String _mmss(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String _when(DateTime t, DateTime now) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute == 0 ? '' : ':${t.minute.toString().padLeft(2, '0')}';
  final ap = t.hour < 12 ? 'am' : 'pm';
  final day = t.difference(now).inDays < 6
      ? days[t.weekday - 1]
      : '${t.month}/${t.day}';
  return '$day $h$m $ap';
}

class _Info {
  const _Info({
    this.subtitle = '',
    this.stats = const [],
    this.itemsLabel = '',
    this.items = const [],
  });
  final String subtitle;
  final List<(String, String, bool)> stats;
  final String itemsLabel;
  final List<Widget> items;
}

class _Tile extends StatelessWidget {
  const _Tile({required this.child, required this.dark});
  final Widget child;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
    decoration: BoxDecoration(
      color: (dark ? Colors.black : Colors.white).withValues(
        alpha: dark ? 0.22 : 0.7,
      ),
      borderRadius: BorderRadius.circular(14),
    ),
    child: child,
  );
}

class _Label extends StatelessWidget {
  const _Label(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 12, 0, 6),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: color.withValues(alpha: 0.6),
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.lead,
    required this.title,
    this.sub,
    this.pill,
    this.dots,
    this.warn = false,
    this.strong = false,
    this.onTap,
  });
  final Widget lead;
  final String title;
  final String? sub;
  final String? pill;
  final (int, int)? dots;
  final bool warn;
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const red = Color(0xFFD94A3A);
    final dark =
        ThemeData.estimateBrightnessForColor(
          DefaultTextStyle.of(context).style.color ?? Colors.black,
        ) ==
        Brightness.light;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: (dark ? Colors.black : Colors.white).withValues(
          alpha: dark ? 0.22 : 0.7,
        ),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              children: [
                SizedBox(width: 28, child: Center(child: lead)),
                const SizedBox(width: 8),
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
                          fontSize: 13.5,
                        ),
                      ),
                      if (sub != null)
                        Text(
                          sub!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: warn ? red : null,
                          ),
                        ),
                      if (dots case (final at, final n))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              for (var k = 0; k < n; k++)
                                Container(
                                  width: 14,
                                  height: 4,
                                  margin: const EdgeInsets.only(right: 3),
                                  decoration: BoxDecoration(
                                    color: k <= at
                                        ? scheme.primary
                                        : scheme.outlineVariant,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (pill != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: strong ? scheme.primary : scheme.surface,
                      borderRadius: BorderRadius.circular(99),
                      border: strong
                          ? null
                          : Border.all(color: scheme.outlineVariant),
                    ),
                    child: Text(
                      pill!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: strong ? scheme.onPrimary : scheme.onSurface,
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

/// A due care/maintenance icon hops a few times, then rests (battery).
class _Bounce extends StatefulWidget {
  const _Bounce({required this.child});
  final Widget child;

  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context) && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, child) {
      // Three soft hops that get smaller.
      final t = _c.value * 3;
      final hop = (1 - (2 * (t % 1) - 1) * (2 * (t % 1) - 1)) * (6 - t * 1.6);
      return Transform.translate(
        offset: Offset(0, _c.isCompleted ? 0 : -hop),
        child: child,
      );
    },
    child: widget.child,
  );
}

/// Build 385: a project's panel on its hobby card: its next task, what's
/// late, and Open.
class _SubPanel extends StatelessWidget {
  const _SubPanel({
    required this.list,
    required this.summary,
    required this.dark,
  });
  final TaskList list;
  final ListSummary summary;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? Colors.white : const Color(0xFF1D1F27);
    final next = summary.next;
    return Container(
      key: ValueKey('hobby-sub-panel-${list.id}'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: (dark ? Colors.white : Colors.white).withValues(
          alpha: dark ? 0.1 : 0.7,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Color(list.color), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            list.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            next == null
                ? (summary.done > 0 ? 'Everything is done ✓' : 'No tasks yet')
                : 'Next: ${next.title}',
            key: ValueKey('hobby-sub-next-${list.id}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'Manrope', fontSize: 13, color: ink),
          ),
          if (summary.overdue > 0 || summary.dueSoon > 0)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                [
                  if (summary.overdue > 0) '${summary.overdue} late',
                  if (summary.dueSoon > 0) '${summary.dueSoon} due this week',
                ].join(' · '),
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10.5,
                  color: summary.overdue > 0
                      ? const Color(0xFFFF5F7A)
                      : ink.withValues(alpha: 0.7),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Material(
            color: Color(list.color),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: ValueKey('hobby-sub-open-${list.id}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () =>
                  Navigator.of(context).push(ProjectScreen.route(list.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Center(
                  child: Text(
                    'Open ${list.name} ›',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color:
                          ThemeData.estimateBrightnessForColor(
                                Color(list.color),
                              ) ==
                              Brightness.dark
                          ? Colors.white
                          : const Color(0xFF1D1F27),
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
