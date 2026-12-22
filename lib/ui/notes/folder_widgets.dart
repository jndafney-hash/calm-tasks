import 'package:material_ui/material_ui.dart';

import '../../core/notes.dart';
import '../store_scope.dart';
import '../widgets/color_picker.dart';
import 'note_style.dart';

/// A picked folder; [folderId] null = no folder.
class FolderChoice {
  const FolderChoice(this.folderId);
  final int? folderId;
}

/// Bottom sheet of every folder, nested, plus "No folder".
Future<FolderChoice?> pickFolder(
  BuildContext context, {
  int? current,
  String title = 'Folder',
}) => showModalBottomSheet<FolderChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      maxChildSize: 0.9,
      builder: (context, scroll) => ListView(
        controller: scroll,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          ListTile(
            leading: Icon(
              Icons.folder_off_outlined,
              color: scheme.onSurfaceVariant,
            ),
            title: const Text('No folder'),
            trailing: current == null ? const Icon(Icons.check_rounded) : null,
            onTap: () => Navigator.pop(context, const FolderChoice(null)),
          ),
          for (final (f, depth) in store.folders.flat())
            ListTile(
              contentPadding: EdgeInsets.only(
                left: 16.0 + depth * 22,
                right: 16,
              ),
              leading: Icon(Icons.folder_rounded, color: Color(f.color)),
              title: Text(f.name),
              trailing: current == f.id
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, FolderChoice(f.id)),
            ),
          ListTile(
            leading: Icon(
              Icons.create_new_folder_outlined,
              color: scheme.primary,
            ),
            title: Text(
              'New folder',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: () async {
              final f = await showEditFolder(context);
              if (f != null && context.mounted) {
                Navigator.pop(context, FolderChoice(f.id));
              }
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  },
);

/// Add (no [folder]) or edit a folder: name, colour, inside which folder.
Future<NoteFolder?> showEditFolder(
  BuildContext context, {
  NoteFolder? folder,
  int? parentId,
}) => showModalBottomSheet<NoteFolder>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _EditFolderSheet(folder: folder, parentId: parentId),
);

class _EditFolderSheet extends StatefulWidget {
  const _EditFolderSheet({this.folder, this.parentId});

  final NoteFolder? folder;
  final int? parentId;

  @override
  State<_EditFolderSheet> createState() => _EditFolderSheetState();
}

class _EditFolderSheetState extends State<_EditFolderSheet> {
  late final _name = TextEditingController(text: widget.folder?.name ?? '');
  late int _color = widget.folder?.color ?? noteColors.first;
  late int? _parent = widget.folder?.parentId ?? widget.parentId;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final f = widget.folder;
    if (f == null) {
      nav.pop(await store.addFolder(name, color: _color, parentId: _parent));
    } else {
      final next = f.copyWith(name: name, color: _color, parentId: _parent);
      await store.updateFolder(next);
      nav.pop(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final parent = store.folders.folder(_parent);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.folder == null ? 'New folder' : 'Edit folder',
            style: text.titleLarge,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: widget.folder == null,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              hintText: 'Folder name, e.g. Meetings',
              prefixIcon: Icon(Icons.folder_rounded, color: Color(_color)),
            ),
          ),
          const SizedBox(height: 16),
          ColorPicker(
            color: _color,
            onChanged: (c) => setState(() => _color = c),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.drive_file_move_outline),
            title: const Text('Inside'),
            subtitle: Text(
              parent == null
                  ? 'Top level'
                  : store.folders
                        .pathTo(parent.id)
                        .map((f) => f.name)
                        .join(' › '),
            ),
            onTap: () async {
              final c = await pickFolder(
                context,
                current: _parent,
                title: 'Put it inside',
              );
              if (c == null) return;
              final f = widget.folder;
              // Not inside itself or its own subfolders.
              if (f != null &&
                  c.folderId != null &&
                  store.folders.withDescendants(f.id).contains(c.folderId)) {
                return;
              }
              setState(() => _parent = c.folderId);
            },
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _name.text.trim().isEmpty ? null : _save,
            child: Text(widget.folder == null ? 'Add folder' : 'Save'),
          ),
        ],
      ),
    );
  }
}

/// Every folder, nested: add subfolders, edit, delete (notes are kept).
class FoldersScreen extends StatelessWidget {
  const FoldersScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const FoldersScreen());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final flat = store.folders.flat();
    return Scaffold(
      appBar: AppBar(title: const Text('Folders')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showEditFolder(context),
        icon: const Icon(Icons.create_new_folder_outlined),
        label: const Text('New folder'),
      ),
      body: flat.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Folders keep notes together: Meetings, Recipes, Ideas…\n'
                  'They can have folders inside them too.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
              children: [
                for (final (f, depth) in flat)
                  ListTile(
                    contentPadding: EdgeInsets.only(
                      left: 12.0 + depth * 24,
                      right: 4,
                    ),
                    leading: Icon(Icons.folder_rounded, color: Color(f.color)),
                    title: Text(f.name),
                    subtitle: Text(_count(store.notesIn(f.id).length)),
                    onTap: () => showEditFolder(context, folder: f),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Folder options',
                      onSelected: (v) async {
                        if (v == 'edit') {
                          await showEditFolder(context, folder: f);
                        }
                        if (v == 'sub' && context.mounted) {
                          await showEditFolder(context, parentId: f.id);
                        }
                        if (v == 'delete' && context.mounted) {
                          await confirmDeleteFolder(context, f);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(
                          value: 'sub',
                          child: Text('Add a folder inside'),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete folder'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  static String _count(int n) => n == 1 ? '1 note' : '$n notes';
}

/// Asks, then deletes a folder (and the folders inside it). Notes stay.
Future<bool> confirmDeleteFolder(BuildContext context, NoteFolder f) async {
  final store = StoreScope.read(context);
  final inside = store.folders.withDescendants(f.id).length - 1;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('Delete “${f.name}”?'),
      content: Text(
        '${inside > 0 ? 'The $inside folder${inside == 1 ? '' : 's'} inside it go too. ' : ''}'
        'Its notes are kept: they move up a level.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  await store.deleteFolder(f.id);
  return true;
}
