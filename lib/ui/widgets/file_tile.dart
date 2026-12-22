import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../platform/file_vault.dart';
import '../store_scope.dart';
import '../widgets/bubble_card.dart';

/// One attached file: thumbnail or type icon, name, size; tap opens it in
/// the phone's viewer, the bin removes it (after asking). [onTask] names
/// the task it's on, in a project's Files.
class FileTile extends StatelessWidget {
  const FileTile({
    super.key,
    required this.file,
    required this.vault,
    this.onTask,
    this.flat = false,
  });

  final Attachment file;
  final FileVault vault;
  final String? onTask;

  /// No card around it (inside another card).
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.of(context);
    final f = file;
    final tile = ListTile(
      contentPadding: EdgeInsets.fromLTRB(flat ? 8 : 12, 6, 4, 6),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 48,
          height: 48,
          child: f.isImage
              ? Image.file(
                  File(f.path),
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  errorBuilder: (_, _, _) => FileIcon(f),
                )
              : FileIcon(f),
        ),
      ),
      title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          formatBytes(f.size),
          relativeDay(f.addedAt, store.now),
          if (onTask != null) 'on “$onTask”',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        if (!await vault.open(f.path)) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('No app on this phone can open that file.'),
            ),
          );
        }
      },
      trailing: IconButton(
        tooltip: 'Remove file',
        icon: Icon(
          Icons.delete_outline_rounded,
          color: scheme.onSurfaceVariant,
        ),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (d) => AlertDialog(
              title: Text('Remove “${f.name}”?'),
              content: const Text(
                'The app’s copy is deleted. The original (if you still '
                'have it) isn’t touched.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(d, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(d, true),
                  child: const Text('Remove'),
                ),
              ],
            ),
          );
          if (ok == true) await store.deleteAttachment(f.id);
        },
      ),
    );
    if (flat) return tile;
    return BubbleCard(clipBehavior: Clip.antiAlias, child: tile);
  }
}

/// A file type's icon on a tinted square.
class FileIcon extends StatelessWidget {
  const FileIcon(this.file, {super.key});
  final Attachment file;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (file.extension) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'txt' || 'log' || 'md' => Icons.description_outlined,
      'zip' || '7z' || 'rar' => Icons.folder_zip_outlined,
      'mp4' || 'mov' || 'mkv' || 'webm' => Icons.movie_outlined,
      'mp3' || 'wav' || 'm4a' => Icons.audiotrack_outlined,
      'json' || 'dart' || 'kt' || 'xml' || 'yaml' => Icons.code_rounded,
      _ when file.isImage => Icons.image_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return Container(
      color: scheme.primaryContainer,
      child: Icon(icon, color: scheme.onPrimaryContainer),
    );
  }
}

/// A task's files, with Add file / Add photo (task details).
class TaskFiles extends StatelessWidget {
  const TaskFiles({super.key, required this.task});

  final TaskItem task;

  Future<void> _add(BuildContext context, {required bool photos}) async {
    final store = StoreScope.read(context);
    final picked = await FileVault().pickForTask(task.id, photos: photos);
    for (final f in picked) {
      await store.addAttachment(
        listId: task.listId ?? 0,
        taskId: task.id,
        name: f.name,
        path: f.path,
        size: f.size,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final files = store.filesForTask(task.id);
    final vault = FileVault();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in files) FileTile(file: f, vault: vault, flat: true),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => _add(context, photos: true),
              icon: Icon(
                Icons.add_photo_alternate_outlined,
                color: scheme.primary,
              ),
              label: const Text('Add photo'),
            ),
            TextButton.icon(
              onPressed: () => _add(context, photos: false),
              icon: Icon(Icons.attach_file_rounded, color: scheme.primary),
              label: const Text('Add file'),
            ),
          ],
        ),
      ],
    );
  }
}
