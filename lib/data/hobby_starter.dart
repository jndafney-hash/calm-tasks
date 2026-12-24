import '../core/models.dart';
import 'task_store.dart';
import 'vibe_sync.dart';

/// One-tap hobbies (build 273): each one is an area whose name gives it its
/// own page (Gaming, Clay, 3D printing, Plants), plus Vibe Coding with your
/// apps linked to their public GitHub repos.
class HobbyStarter {
  const HobbyStarter(this.id, this.emoji, this.name, this.color);
  final String id;
  final String emoji;
  final String name;
  final int color;
}

const hobbyStarters = [
  HobbyStarter('gaming', '🎮', 'Gaming', 0xFF6C5CE7),
  HobbyStarter('clay', '🏺', 'Clay', 0xFFB86B4B),
  HobbyStarter('printing', '🖨️', '3D printing', 0xFF3D8BD8),
  HobbyStarter('plants', '🌱', 'Plants', 0xFF4C9A5B),
  HobbyStarter('vibe', '💻', 'Vibe Coding', 0xFF5C9468),
];

/// Starters you don't have yet (a top-level area with that name).
List<HobbyStarter> missingHobbies(TaskStore s) {
  final have = {
    for (final l in s.index.subLists(null))
      if (l.isFolder && !l.archived) l.name.toLowerCase(),
  };
  // Vibe sync's own folder ("Vibe code") counts as Vibe Coding.
  final vibeFolder = s.index.list(int.tryParse(s.pref('vibe.folder') ?? ''));
  if (vibeFolder != null && !vibeFolder.archived) have.add('vibe coding');
  return [
    for (final h in hobbyStarters)
      if (!have.contains(h.name.toLowerCase())) h,
  ];
}

/// Makes the [picks] (starter ids) you don't have yet; returns how many.
Future<int> setUpHobbies(TaskStore s, Set<String> picks) async {
  var n = 0;
  final sync = VibeSync.of(s);
  for (final h in missingHobbies(s)) {
    if (!picks.contains(h.id)) continue;
    final area = await s.addList(h.name, color: h.color, kind: ListKind.folder);
    n++;
    if (h.id == 'vibe') {
      // Your GitHub apps go here: the ones already linked move in, the
      // rest arrive with the next sync (your public repos).
      await s.setPref('vibe.folder', '${area.id}');
      for (final id in sync.links.values.toSet()) {
        final app = s.index.list(id);
        if (app != null && app.parentId != area.id) {
          await s.updateList(app.copyWith(parentId: area.id));
        }
      }
      if (!sync.on) await sync.setOn(true);
    }
  }
  return n;
}
