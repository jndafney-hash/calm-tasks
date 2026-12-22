import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../platform/file_vault.dart';

/// A project's own picture (e.g. the app's icon), pref `logo.<listId>`:
/// a file under the app's `logos` folder, chosen from the phone.
String? logoPathOf(TaskStore store, int listId) {
  final p = store.pref('logo.$listId');
  return p == null || p.isEmpty ? null : p;
}

/// Lets the user pick a picture and makes it the project's logo.
Future<void> pickProjectLogo(
  TaskStore store,
  int listId, {
  FileVault? vault,
}) async {
  final path = await (vault ?? FileVault()).pickLogo();
  if (path == null) return;
  final old = logoPathOf(store, listId);
  await store.setPref('logo.$listId', path);
  if (old != null && old != path) {
    try {
      await File(old).delete();
    } catch (_) {}
  }
}

Future<void> removeProjectLogo(TaskStore store, int listId) async {
  final old = logoPathOf(store, listId);
  await store.setPref('logo.$listId', '');
  if (old != null) {
    try {
      await File(old).delete();
    } catch (_) {}
  }
}

/// The logo, rounded, or [fallback] when there is none (or it's gone).
class ProjectLogo extends StatelessWidget {
  const ProjectLogo({
    super.key,
    required this.path,
    required this.size,
    required this.fallback,
  });

  final String? path;
  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.28),
      child: Image.file(
        File(p),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

/// Icons a project can use (fixed list so release builds keep them).
const projectIcons = <String, IconData>{
  'rocket': Icons.rocket_launch_outlined,
  'work': Icons.work_outline_rounded,
  'code': Icons.code_rounded,
  'terminal': Icons.terminal_rounded,
  'phone': Icons.phone_android_rounded,
  'web': Icons.language_rounded,
  'bug': Icons.bug_report_outlined,
  'game': Icons.sports_esports_outlined,
  'movie': Icons.movie_outlined,
  'music': Icons.music_note_outlined,
  'camera': Icons.photo_camera_outlined,
  'brush': Icons.brush_outlined,
  'palette': Icons.palette_outlined,
  'clay': Icons.emoji_objects_outlined,
  'build': Icons.build_outlined,
  'handyman': Icons.handyman_outlined,
  'home': Icons.home_outlined,
  'garden': Icons.yard_outlined,
  'plant': Icons.local_florist_outlined,
  'pets': Icons.pets_rounded,
  'car': Icons.directions_car_outlined,
  'travel': Icons.flight_takeoff_rounded,
  'book': Icons.menu_book_outlined,
  'school': Icons.school_outlined,
  'fitness': Icons.fitness_center_rounded,
  'food': Icons.restaurant_rounded,
  'money': Icons.savings_outlined,
  'shop': Icons.shopping_bag_outlined,
  'gift': Icons.card_giftcard_rounded,
  'heart': Icons.favorite_border_rounded,
  'star': Icons.star_outline_rounded,
  'idea': Icons.lightbulb_outline_rounded,
  'calendar': Icons.event_outlined,
  'people': Icons.people_outline_rounded,
  'baby': Icons.child_friendly_outlined,
  'health': Icons.health_and_safety_outlined,
  'science': Icons.science_outlined,
  'tv': Icons.tv_rounded,
  'chip': Icons.memory_rounded,
  'folder': Icons.folder_outlined,
};

/// The icon picked for a project (pref `icon.<listId>`), or null.
IconData? projectIconOf(TaskStore store, int listId) =>
    projectIcons[store.pref('icon.$listId') ?? ''];

/// Sheet: use your own picture, or pick one of the icons.
Future<void> showProjectIconSheet(
  BuildContext context,
  TaskStore store,
  int listId, {
  required Color color,
  FileVault? vault,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) {
    final current = store.pref('icon.$listId');
    final hasLogo = logoPathOf(store, listId) != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Icon', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () async {
                final nav = Navigator.of(context);
                await pickProjectLogo(store, listId, vault: vault);
                nav.pop();
              },
              icon: const Icon(Icons.image_outlined),
              label: Text(
                hasLogo ? 'Choose a different picture' : 'Use my own picture',
              ),
            ),
            if (hasLogo)
              TextButton(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  await removeProjectLogo(store, listId);
                  nav.pop();
                },
                child: const Text('Remove picture'),
              ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 6,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  for (final e in projectIcons.entries)
                    Material(
                      color: e.key == current
                          ? color.withValues(alpha: 0.22)
                          : Colors.transparent,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: e.key,
                        icon: Icon(e.value, color: color),
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          await store.setPref('icon.$listId', e.key);
                          // A picked icon shows instead of the picture.
                          if (hasLogo) await removeProjectLogo(store, listId);
                          nav.pop();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  },
);
