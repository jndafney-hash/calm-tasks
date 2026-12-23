import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/task_store.dart';
import '../../platform/file_vault.dart';
import '../../data/vibe_sync.dart';
import 'logo_crop.dart';

/// A project's own picture (e.g. the app's icon), pref `logo.<listId>`:
/// a file under the app's `logos` folder, chosen from the phone.
String? logoPathOf(TaskStore store, int listId) {
  final p = store.pref('logo.$listId');
  return p == null || p.isEmpty ? null : p;
}

/// Lets the user pick a picture (or paste one), fit it in the crop
/// screen, and makes it the project's logo. False if nothing changed.
Future<bool> pickProjectLogo(
  BuildContext context,
  TaskStore store,
  int listId, {
  FileVault? vault,
  bool paste = false,
}) async {
  final v = vault ?? FileVault();
  final picked = paste ? await v.pastedImage() : await v.pickLogo();
  if (picked == null) return false;
  final file = File(picked);
  final bytes = await file.readAsBytes();
  // The picked copy is only needed until it's cropped.
  await file.delete().catchError((_) => file);
  if (!context.mounted) return false;
  final cropped = await LogoCropScreen.crop(context, bytes);
  if (cropped == null) return false;
  final path = await v.storeBytes('logos', 'logo.png', cropped);
  final old = logoPathOf(store, listId);
  await store.setPref('logo.$listId', path);
  await store.setQuietPref('logo.seed.$listId', '');
  if (old != null && old != path) {
    try {
      await File(old).delete();
    } catch (_) {}
  }
  return true;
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
      borderRadius: BorderRadius.circular(size * logoRounding),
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
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await pickProjectLogo(
                        context,
                        store,
                        listId,
                        vault: vault,
                      );
                      nav.pop();
                    },
                    icon: const Icon(Icons.image_outlined),
                    label: Text(
                      hasLogo
                          ? 'Choose a different picture'
                          : 'Use my own picture',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const ValueKey('logo-paste'),
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await pickProjectLogo(
                      context,
                      store,
                      listId,
                      vault: vault,
                      paste: true,
                    );
                    if (!ok && (vault ?? FileVault()).lastPasteEmpty) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'No picture on the clipboard. Copy one first.',
                          ),
                        ),
                      );
                      return;
                    }
                    nav.pop();
                  },
                  icon: const Icon(Icons.content_paste_rounded),
                  label: const Text('Paste'),
                ),
              ],
            ),
            if (VibeSync.of(store).repoOf(listId) != null)
              TextButton.icon(
                key: const ValueKey('logo-refetch'),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await VibeSync.of(store).refetchLogo(listId);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Got the newest icon from GitHub.'
                            : 'No icon found in the repo (icon.png, '
                                  'logo.png or the app icon).',
                      ),
                    ),
                  );
                  if (ok) nav.pop();
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Get the icon from GitHub again'),
              ),
            if (hasLogo) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                key: const ValueKey('logo-recrop'),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  final f = File(logoPathOf(store, listId)!);
                  final bytes = await f.readAsBytes();
                  if (!context.mounted) return;
                  final cropped = await LogoCropScreen.crop(context, bytes);
                  if (cropped == null) return;
                  final path = await (vault ?? FileVault()).storeBytes(
                    'logos',
                    'logo.png',
                    cropped,
                  );
                  await store.setPref('logo.$listId', path);
                  await store.setQuietPref('logo.seed.$listId', '');
                  await f.delete().catchError((_) => f);
                  nav.pop();
                },
                icon: const Icon(Icons.crop_rounded),
                label: const Text('Crop this picture'),
              ),
            ],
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
