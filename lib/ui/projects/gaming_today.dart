import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../store_scope.dart';
import 'gaming_ui.dart';
import 'panel_home.dart';

import 'gaming_widgets.dart' show GameArt;

/// A gaming project with something in Playing now.
/// Only on the gaming page's own card (build 261: a Gaming hobby shows a
/// hobby card instead).
bool showsGamingToday(TaskStore store, int listId) =>
    panelHome(store, listId) == listId &&
    showsGaming(store, listId) &&
    gamingOf(store, listId).allPlaying.isNotEmpty;

/// Today card (build 259): both modes' Playing now games with their art.
/// Tap one to open its game page.
class GamingTodayStrip extends StatelessWidget {
  const GamingTodayStrip({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final d = gamingOf(StoreScope.of(context), listId);
    final games = [...d.playing(emulated: false), ...d.playing(emulated: true)];
    return Padding(
      key: ValueKey('gaming-today-$listId'),
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 78,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final g in games)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 128,
                  child: GestureDetector(
                    key: ValueKey('today-game-${g.id}'),
                    onTap: () => openGame(context, listId, g.id),
                    child: GameArt(
                      game: g,
                      height: 78,
                      radius: 12,
                      subtitle: [
                        g.emulated ? '🕹️' : '🎮',
                        if (g.system.isNotEmpty) g.system,
                        if (g.progress > 0) '${g.progress}%',
                      ].join(' '),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
