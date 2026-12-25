import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/gaming.dart';
import '../../core/library.dart' show steamArt;
import '../../platform/links.dart';
import '../../core/hint_chat.dart';
import '../store_scope.dart';
import 'hint_chat_screen.dart';
import 'game_case_hero.dart';
import 'game_media.dart';
import 'gaming_look.dart';
import 'glow_icons.dart';
import 'gaming_widgets.dart';
import '../../core/game_media.dart';

/// One game's page (build 259): art header, stat tiles, Stuck?, Best way
/// to play (a grade per device with settings), links, button setups,
/// where it's installed, where you left off, and Play / Finished / Shelve.
class GamePage extends StatelessWidget {
  const GamePage({super.key, required this.listId, required this.gameId});
  final int listId;
  final String gameId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final data = gamingOf(store, listId);
    final g = data.game(gameId);
    if (g == null) {
      return const Scaffold(body: Center(child: Text('Game removed')));
    }
    Future<void> save(Game n) => saveGaming(store, listId, data.withGame(n));
    final devices = [
      for (final d in data.devices)
        if (g.emulated ? d.emulation : d.modern) d,
    ];
    final scheme = Theme.of(context).colorScheme;
    // Build 318: the game's own Retro / Modern switch sets the page look
    // (like a device page), not the Gaming tab's.
    final look = GamingLook.forEra(store, const SizedBox(), retro: g.emulated);
    final info = gameMediaInfo(g);
    return Scaffold(
      key: ValueKey('game-page-${g.id}'),
      extendBodyBehindAppBar: true,
      backgroundColor: look.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: Colors.white,
        title: const SizedBox.shrink(),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('game-menu'),
            onSelected: (v) async {
              if (v == 'rename') {
                final t = await askGaming(context, 'Rename', initial: g.title);
                if (t != null && t.isNotEmpty) {
                  await save(g.copyWith(title: t));
                }
              } else if (v == 'system') {
                final s = await askGaming(
                  context,
                  g.emulated ? 'System' : 'Where you own it',
                  initial: g.system,
                );
                if (s != null) await save(g.copyWith(system: s));
              } else if (v == 'demand') {
                final i = await chooseGaming(
                  context,
                  'How demanding is it?',
                  demandLabels,
                );
                if (i != null) await save(g.copyWith(demand: i));
              } else if (v == 'hltb') {
                final s = await askGaming(
                  context,
                  'How long to beat (hours)',
                  initial: g.hltb == 0 ? '' : '${g.hltb}',
                  keyboard: TextInputType.number,
                );
                final h = double.tryParse(s ?? '');
                if (h != null) await save(g.copyWith(hltb: h));
              } else if (v == 'delete') {
                await saveGaming(store, listId, data.withoutGame(g.id));
                if (context.mounted) Navigator.pop(context);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(
                value: 'system',
                child: Text(g.emulated ? 'System' : 'Store'),
              ),
              if (!g.emulated)
                const PopupMenuItem(
                  value: 'demand',
                  child: Text('How demanding'),
                ),
              const PopupMenuItem(
                value: 'hltb',
                child: Text('How long to beat'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Remove')),
            ],
          ),
        ],
      ),
      body: GamingLook(
        retro: look.retro,
        hud: look.hud,
        pattern: look.pattern,
        child: Theme(
          data: look.theme(Theme.of(context)),
          child: GamingBackdrop(
            part: BackdropPart.screen,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    14,
                    MediaQuery.paddingOf(context).top + kToolbarHeight - 8,
                    14,
                    0,
                  ),
                  sliver: SliverList.list(
                    children: [
                      GameCaseHero(
                        info: info,
                        backdrop: g.steamId.isNotEmpty
                            ? steamHero(g.steamId)
                            : '',
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: GameLogo(
                          title: g.title,
                          logo: info.logo,
                          size: 26,
                          retro: g.emulated,
                          align: TextAlign.left,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          GameEraSwitch(
                            key: const ValueKey('game-era'),
                            retro: g.emulated,
                            onChanged: (r) => save(g.copyWith(emulated: r)),
                          ),
                          for (final t in [
                            if (g.system.isNotEmpty) g.system,
                            if (!g.emulated) demandLabels[g.demand],
                          ])
                            Chip(label: Text(t), shape: const StadiumBorder()),
                        ],
                      ),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                  sliver: SliverList.list(
                    children: [
                      _Stats(
                        game: g,
                        onHours: (h) => save(g.copyWith(hours: h)),
                      ),
                      const SizedBox(height: 10),
                      _Stuck(listId: listId, game: g, save: save),
                      _BestWay(game: g, devices: devices, save: save),
                      _Links(game: g, save: save),
                      _Buttons(game: g, devices: devices, save: save),
                      _InstalledOn(game: g, devices: devices, save: save),
                      _LeftOff(game: g, save: save),
                      const SizedBox(height: 4),
                      _Actions(game: g, save: save),
                      if (g.status == GameStatus.finished ||
                          g.status == GameStatus.shelved)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            g.status == GameStatus.finished
                                ? '🏆 Finished'
                                : '📚 On the shelf: back in the '
                                      '${g.emulated ? 'list' : 'backlog'} any time',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: scheme.outline),
                          ),
                        ),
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

typedef _SaveGame = Future<void> Function(Game);

class _Stats extends StatelessWidget {
  const _Stats({required this.game, required this.onHours});
  final Game game;
  final ValueChanged<double> onHours;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tile(String key, String big, String small, {VoidCallback? onTap}) =>
        Expanded(
          child: Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: ValueKey('stat-$key'),
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Text(
                      big,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                    Text(
                      small,
                      style: TextStyle(fontSize: 11, color: scheme.outline),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    String h(double x) =>
        x == x.roundToDouble() ? '${x.toInt()}' : x.toStringAsFixed(1);
    return Row(
      children: [
        tile(
          'played',
          '${h(game.hours)} h',
          'played',
          onTap: () async {
            final s = await askGaming(
              context,
              'Hours played',
              initial: game.hours == 0 ? '' : h(game.hours),
              keyboard: TextInputType.number,
            );
            final v = double.tryParse(s ?? '');
            if (v != null) onHours(v);
          },
        ),
        const SizedBox(width: 8),
        tile('hltb', game.hltb == 0 ? '–' : '${h(game.hltb)} h', 'to beat'),
        const SizedBox(width: 8),
        tile('progress', '${game.progress}%', 'story'),
      ],
    );
  }
}

/// ✨ Stuck? Ask Claude (quick asks open the hint chat) and the tips you
/// saved.
class _Stuck extends StatelessWidget {
  const _Stuck({required this.listId, required this.game, required this.save});
  final int listId;
  final Game game;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        // Build 296: glass, like the other cards on the page.
        gradient: const LinearGradient(
          colors: [Color(0x40FF4FD8), Color(0x407C8CFF)],
        ),
        border: Border.all(color: const Color(0x55FF4FD8)),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '✨ Stuck?',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
                TextButton(
                  key: const ValueKey('game-add-tip'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () async {
                    final t = await askGaming(
                      context,
                      'Save a tip',
                      hint: 'Where the key is, a boss trick…',
                      multiline: true,
                    );
                    if (t != null && t.isNotEmpty) {
                      await save(game.copyWith(tips: [...game.tips, t]));
                    }
                  },
                  child: const Text('+ Tip'),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _AskChip(
                  key: const ValueKey('game-ask'),
                  label: '✨ Ask',
                  strong: true,
                  onTap: () => openHintChat(context, listId, game.id),
                ),
                for (final (label, ask) in hintQuick)
                  _AskChip(
                    key: ValueKey('game-ask-$label'),
                    label: label,
                    onTap: () =>
                        openHintChat(context, listId, game.id, ask: ask),
                  ),
              ],
            ),
            if (game.tips.isNotEmpty) const SizedBox(height: 6),
            for (final (i, t) in game.tips.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• '),
                    Expanded(child: Text(t)),
                    GestureDetector(
                      onTap: () => save(
                        game.copyWith(tips: [...game.tips]..removeAt(i)),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Best way to play: an S/A/B/C/✕ grade per device, best one first, with
/// starting settings. Tap a row to set your own grade and settings.
class _BestWay extends StatelessWidget {
  const _BestWay({
    required this.game,
    required this.devices,
    required this.save,
  });
  final Game game;
  final List<Device> devices;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = [for (final d in devices) (d, tierFor(game, d))]
      ..sort((a, b) => (a.$2?.index ?? 9).compareTo(b.$2?.index ?? 9));
    return GamingCard(
      id: 'best-way',
      title: '🏅 Best way to play',
      child: rows.isEmpty
          ? Text(
              'Add your devices at the top of the Gaming page to see '
              'which one plays it best.',
              style: TextStyle(color: scheme.outline),
            )
          : Column(
              children: [
                for (final (i, (d, t)) in rows.indexed)
                  InkWell(
                    key: ValueKey('best-${d.id}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _edit(context, d, t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TierBadge(t),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        d.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (i == 0 &&
                                        t != null &&
                                        t.index <= Tier.a.index)
                                      Container(
                                        margin: const EdgeInsets.only(left: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2FAE64),
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                        ),
                                        child: const Text(
                                          'BEST',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                    if (game.tiers.containsKey(d.id))
                                      Padding(
                                        padding: const EdgeInsets.only(left: 6),
                                        child: Text(
                                          '· yours',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.outline,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                VibePill(d, small: true),
                                const SizedBox(height: 3),
                                Text(
                                  t == null
                                      ? "Tap to grade it (its power isn't known)"
                                      : '${tierMeaning(t)} · '
                                            '${suggestedSettings(game, d, t)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Grades are estimates from each device\'s power. '
                    'Tap one to set your own.',
                    style: TextStyle(fontSize: 11, color: scheme.outline),
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _edit(BuildContext context, Device d, Tier? t) async {
    final i = await chooseGaming(context, '${d.name}: how does it run?', [
      for (final x in Tier.values) '${tierLabel(x)} · ${tierMeaning(x)}',
      'Use the estimate',
      'My settings…',
    ]);
    if (i == null || !context.mounted) return;
    if (i < Tier.values.length) {
      await save(
        game.copyWith(tiers: {...game.tiers, d.id: Tier.values[i].name}),
      );
    } else if (i == Tier.values.length) {
      await save(game.copyWith(tiers: {...game.tiers}..remove(d.id)));
    } else {
      final s = await askGaming(
        context,
        'Best settings on ${d.name}',
        initial: game.settings[d.id] ?? '',
        hint: '40 fps · Medium · FSR off',
      );
      if (s == null) return;
      await save(
        game.copyWith(
          settings: s.isEmpty
              ? ({...game.settings}..remove(d.id))
              : {...game.settings, d.id: s},
        ),
      );
    }
  }
}

/// Manual, controls guide, wiki, art: links you save.
class _Links extends StatelessWidget {
  const _Links({required this.game, required this.save});
  final Game game;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = Uri.encodeQueryComponent(
      '${game.title}${game.system.isEmpty || !game.emulated ? '' : ' ${game.system}'}',
    );
    final quick = <(String, String)>[
      ('📖 Manual', 'https://www.google.com/search?q=$q+manual+pdf'),
      ('🎮 Controls', 'https://www.google.com/search?q=$q+controls'),
      ('🖼 Art', 'https://www.steamgriddb.com/search/grids?term=$q'),
      ('🧭 Guide', 'https://www.google.com/search?q=$q+guide'),
    ];
    return GamingCard(
      id: 'links',
      title: 'Manual, controls & art',
      trailing: gamingAdd('link', 'Link', () async {
        final label = await askGaming(context, 'Link name', hint: 'Manual');
        if (label == null || label.isEmpty || !context.mounted) return;
        final url = await askGaming(context, 'Link', hint: 'https://…');
        if (url == null || url.isEmpty) return;
        await save(game.copyWith(links: [...game.links, '$label|$url']));
      }),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, l) in game.links.indexed)
            InputChip(
              label: Text(l.split('|').first),
              onPressed: () => Links.open(Uri.parse(l.split('|').last)),
              onDeleted: () =>
                  save(game.copyWith(links: [...game.links]..removeAt(i))),
            ),
          for (final (label, url) in quick)
            ActionChip(
              label: Text(label),
              side: BorderSide(color: scheme.outlineVariant),
              onPressed: () => Links.open(Uri.parse(url)),
            ),
        ],
      ),
    );
  }
}

/// My button setup, per device.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.game,
    required this.devices,
    required this.save,
  });
  final Game game;
  final List<Device> devices;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return GamingCard(
      id: 'buttons',
      title: 'My button setup',
      child: Column(
        children: [
          for (final d in devices)
            InkWell(
              key: ValueKey('buttons-${d.id}'),
              onTap: () async {
                final s = await askGaming(
                  context,
                  'Buttons on ${d.name}',
                  initial: game.buttons[d.id] ?? '',
                  hint: 'Back paddles = dodge / heal…',
                  multiline: true,
                );
                if (s == null) return;
                await save(
                  game.copyWith(
                    buttons: s.isEmpty
                        ? ({...game.buttons}..remove(d.id))
                        : {...game.buttons, d.id: s},
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DeviceIcon(d, size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            game.buttons[d.id] ??
                                'Default · tap to write yours',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Copy',
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      onPressed: game.buttons[d.id] == null
                          ? null
                          : () => Clipboard.setData(
                              ClipboardData(text: game.buttons[d.id]!),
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

class _InstalledOn extends StatelessWidget {
  const _InstalledOn({
    required this.game,
    required this.devices,
    required this.save,
  });
  final Game game;
  final List<Device> devices;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    if (devices.isEmpty) return const SizedBox.shrink();
    return GamingCard(
      id: 'installed',
      title: 'Downloaded on',
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final d in devices)
            FilterChip(
              key: ValueKey('on-${d.id}'),
              label: Text(d.name),
              selected: game.installedOn.contains(d.id),
              onSelected: (on) => save(
                game.copyWith(
                  installedOn: on
                      ? {...game.installedOn, d.id}
                      : ({...game.installedOn}..remove(d.id)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LeftOff extends StatelessWidget {
  const _LeftOff({required this.game, required this.save});
  final Game game;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GamingCard(
      id: 'left-off',
      title: 'Where I left off',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const ValueKey('left-off'),
            onTap: () async {
              final s = await askGaming(
                context,
                'Where I left off',
                initial: game.leftOff,
                hint: 'Chapter 4, about to fight…',
                multiline: true,
              );
              if (s != null) await save(game.copyWith(leftOff: s));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                game.leftOff.isEmpty ? 'Tap to write a note' : game.leftOff,
                style: TextStyle(
                  color: game.leftOff.isEmpty ? scheme.outline : null,
                ),
              ),
            ),
          ),
          Row(
            children: [
              Text(
                'Progress',
                style: TextStyle(fontSize: 12, color: scheme.outline),
              ),
              Expanded(
                child: Slider(
                  key: const ValueKey('game-progress'),
                  value: game.progress.toDouble(),
                  max: 100,
                  divisions: 20,
                  label: '${game.progress}%',
                  onChanged: (v) => save(game.copyWith(progress: v.round())),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.game, required this.save});
  final Game game;
  final _SaveGame save;

  @override
  Widget build(BuildContext context) {
    final playing = game.status == GameStatus.playing;
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: FilledButton.icon(
            key: const ValueKey('game-play'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2FAE64),
            ),
            icon: Icon(playing ? Icons.shelves : Icons.play_arrow_rounded),
            // Build 298: Now Playing goes back on the shelf from here.
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(playing ? 'Back on shelf' : 'Now Playing'),
            ),
            onPressed: () => save(
              game.copyWith(
                status: playing ? GameStatus.backlog : GameStatus.playing,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 2,
          child: OutlinedButton(
            key: const ValueKey('game-finished'),
            onPressed: () async {
              final i = await chooseGaming(context, 'Finished! Your rating', [
                for (var s = 5; s >= 1; s--) '★' * s,
                'Skip rating',
              ]);
              await save(
                game.copyWith(
                  status: GameStatus.finished,
                  progress: 100,
                  rating: i == null || i == 5 ? game.rating : 5 - i,
                ),
              );
            },
            child: const Text('🏆 Done'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          flex: 2,
          child: OutlinedButton(
            key: const ValueKey('game-shelve'),
            onPressed: () => save(
              game.copyWith(
                status: game.status == GameStatus.shelved
                    ? GameStatus.backlog
                    : GameStatus.shelved,
              ),
            ),
            child: Text(
              game.status == GameStatus.shelved ? '↩ Unshelve' : '📚 Shelve',
            ),
          ),
        ),
      ],
    );
  }
}

class _AskChip extends StatelessWidget {
  const _AskChip({
    super.key,
    required this.label,
    required this.onTap,
    this.strong = false,
  });
  final String label;
  final VoidCallback onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) => Material(
    color: strong ? Colors.white : Colors.white24,
    borderRadius: BorderRadius.circular(99),
    child: InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: strong ? const Color(0xFF6C5CE7) : Colors.white,
          ),
        ),
      ),
    ),
  );
}

/// Build 296: how [g] sits on the shelf, with its cover and logo.
MediaInfo gameMediaInfo(Game g) {
  final steam = g.steamId.isNotEmpty ? g.steamId : steamIdFromArt(g.art);
  final art = g.art.isNotEmpty
      ? g.art
      : steam.isNotEmpty
      ? steamArt(steam)
      : '';
  return MediaInfo(
    title: g.title,
    source: steam.isNotEmpty
        ? 'steam'
        : g.stores.isNotEmpty
        ? g.stores.first.split(':').first
        : (g.emulated ? 'rom' : g.system.toLowerCase()),
    art: art,
    logo: steam.isEmpty ? '' : steamLogo(steam),
    media: mediaFor(retro: g.emulated, system: g.system),
  );
}

/// Build 318: Retro | Modern for one game. It turns the game's page and
/// its piece on the shelf (cart or disc / case).
class GameEraSwitch extends StatelessWidget {
  const GameEraSwitch({
    super.key,
    required this.retro,
    required this.onChanged,
  });
  final bool retro;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(bool r, String label, GlowGlyph glyph, Color c) {
      final on = retro == r;
      return GestureDetector(
        key: ValueKey('game-era-${r ? 'retro' : 'modern'}'),
        onTap: on ? null : () => onChanged(r),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? c.withValues(alpha: 0.9) : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            boxShadow: on
                ? [BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 12)]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlowIcon(glyph, size: 16, color: on ? Colors.white : c),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: on ? Colors.white : c,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(true, 'Retro', GlowGlyph.joystick, const Color(0xFFFF7A59)),
          seg(false, 'Modern', GlowGlyph.controller, const Color(0xFF4FD8FF)),
        ],
      ),
    );
  }
}
