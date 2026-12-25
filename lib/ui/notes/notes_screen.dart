import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../trash/trash_screen.dart';
import '../../core/trash.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../core/notes.dart';
import '../ink/ink_painter.dart';
import '../../platform/note_lock.dart';
import '../store_scope.dart';
import '../widgets/copy_text.dart';
import '../widgets/search_button.dart';
import 'jokes_quotes.dart';
import 'folder_widgets.dart';
import 'note_editor_screen.dart';
import 'note_style.dart';
import '../widgets/bouncy.dart';
import '../widgets/bubble_card.dart';
import '../settings/test_run_link.dart';

/// Which notes the Notes tab shows: all, one folder (and its subfolders),
/// or the projects' notes. Shared so the + button adds to the open folder.
final notesFolder = ValueNotifier<int?>(null);

/// Folder id meaning "notes that belong to projects".
const projectsFolder = -1;

/// Makes a note in the open folder and opens it.
Future<void> newNote(BuildContext context) async {
  final store = StoreScope.read(context);
  final nav = Navigator.of(context);
  final f = notesFolder.value;
  final n = await store.addNotebookNote(
    folderId: f == null || f == projectsFolder ? null : f,
  );
  nav.push(NoteEditorScreen.route(n.id, isNew: true));
}

/// The Notes tab: folder chips (subfolders appear under a chosen folder),
/// pinned notes first, a grid or a list, and a quick filter.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _query = TextEditingController();
  var _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final grid = store.pref('notes_view') != 'list';

    return ValueListenableBuilder(
      valueListenable: notesFolder,
      builder: (context, folderId, _) {
        final tree = store.folders;
        // A folder that was deleted: back to all.
        final open = folderId == projectsFolder || tree.folder(folderId) != null
            ? folderId
            : null;
        final path = tree.pathTo(open);
        final top = path.isEmpty ? null : path.first.id;
        final notes =
            (open == projectsFolder
                    ? store.allNotes.where((n) => n.inProject)
                    : store.notesIn(open))
                .where((n) => n.matches(_query.text))
                .toList();
        final pinned = notes.where((n) => n.pinned).toList();
        final others = notes.where((n) => !n.pinned).toList();
        final hasProjectNotes = store.allNotes.any((n) => n.inProject);

        Widget chip(
          String label,
          bool selected,
          VoidCallback onTap, {
          Color? color,
          IconData? icon,
        }) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: selected,
              showCheckmark: false,
              onSelected: (_) => onTap(),
              avatar: icon == null
                  ? null
                  : Icon(
                      icon,
                      size: 18,
                      color: selected ? scheme.onPrimary : color,
                    ),
              label: Text(label),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w600,
                color: selected ? scheme.onPrimary : scheme.onSurface,
              ),
              selectedColor: color ?? scheme.primary,
              backgroundColor: scheme.surfaceContainerLowest,
              side: BorderSide(color: scheme.outlineVariant),
              shape: const StadiumBorder(),
            ),
          );
        }

        final subRows = <Widget>[];
        for (final (depth, f) in path.indexed) {
          final kids = tree.childrenOf(f.id);
          if (kids.isEmpty) continue;
          final next = depth + 1 < path.length ? path[depth + 1].id : null;
          subRows.add(
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.only(left: 24.0 + depth * 14, right: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.subdirectory_arrow_right_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  for (final k in kids)
                    chip(
                      k.name,
                      next == k.id,
                      () => notesFolder.value = next == k.id ? f.id : k.id,
                      color: Color(k.color),
                      icon: Icons.folder_rounded,
                    ),
                ],
              ),
            ),
          );
        }

        return CustomScrollView(
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(child: Text('Notes', style: text.displaySmall)),
                      IconButton(
                        tooltip: _searching ? 'Close filter' : 'Filter notes',
                        onPressed: () => setState(() {
                          _searching = !_searching;
                          if (!_searching) _query.clear();
                        }),
                        icon: Icon(
                          _searching
                              ? Icons.close_rounded
                              : Icons.filter_list_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: grid ? 'Show as a list' : 'Show as a grid',
                        onPressed: () =>
                            store.setPref('notes_view', grid ? 'list' : 'grid'),
                        icon: Icon(
                          grid
                              ? Icons.view_agenda_outlined
                              : Icons.grid_view_rounded,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Folders',
                        onPressed: () =>
                            Navigator.of(context).push(FoldersScreen.route()),
                        icon: const Icon(Icons.folder_copy_outlined),
                      ),
                      const SearchButton(),
                      const SizedBox(width: 8),
                      const TrashButton(
                        section: TrashSection.notes,
                        tonal: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_searching)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: TextField(
                    controller: _query,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Filter these notes',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: scheme.surfaceContainerLowest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(28),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    chip('All', open == null, () => notesFolder.value = null),
                    for (final f in tree.childrenOf(null))
                      chip(
                        f.name,
                        top == f.id,
                        () => notesFolder.value = top == f.id ? null : f.id,
                        color: Color(f.color),
                        icon: Icons.folder_rounded,
                      ),
                    if (hasProjectNotes)
                      chip(
                        'Projects',
                        open == projectsFolder,
                        () => notesFolder.value = open == projectsFolder
                            ? null
                            : projectsFolder,
                        icon: Icons.work_outline_rounded,
                      ),
                    ActionChip(
                      avatar: Icon(
                        Icons.add_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      label: Text(
                        'Folder',
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: scheme.surfaceContainerLowest,
                      side: BorderSide(color: scheme.outlineVariant),
                      shape: const StadiumBorder(),
                      onPressed: () async {
                        final f = await showEditFolder(
                          context,
                          parentId: open == projectsFolder ? null : open,
                        );
                        if (f != null) notesFolder.value = f.id;
                      },
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(child: Column(children: subRows)),
            // Build 332: jokes and quotes you saved or added.
            if (open == null)
              SliverToBoxAdapter(child: JokesQuotesTile(query: _query.text)),
            if (notes.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Empty(
                  filtered: _query.text.trim().isNotEmpty,
                  inFolder: open != null,
                ),
              )
            else ...[
              if (pinned.isNotEmpty) ...[
                _Header('PINNED', Icons.push_pin_rounded),
                _NoteGroup(notes: pinned, grid: grid),
                if (others.isNotEmpty) _Header('OTHERS', null),
              ],
              _NoteGroup(notes: others, grid: grid),
            ],
            TestRunLink.sliver('Notes'),
            const SliverToBoxAdapter(child: SizedBox(height: 72)),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.label, this.icon);
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
            ],
            Text(label, style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.filtered, required this.inFolder});
  final bool filtered;
  final bool inFolder;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 40, 40, 120),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            filtered ? Icons.search_off_rounded : Icons.sticky_note_2_outlined,
            size: 56,
            color: scheme.primary.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 14),
          Text(
            filtered
                ? 'No notes match'
                : inFolder
                ? 'Nothing in this folder yet'
                : 'Your notes live here',
            style: text.titleMedium,
          ),
          const SizedBox(height: 6),
          if (!filtered)
            Text(
              'Tap + for a note: meeting notes, lists with check boxes, '
              'photos, ideas. Folders keep them tidy.',
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

/// Notes as a two-column staggered grid or a list.
class _NoteGroup extends StatelessWidget {
  const _NoteGroup({required this.notes, required this.grid});

  final List<ProjectNote> notes;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    if (!grid) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: notes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) => NoteCard(note: notes[i], compact: true),
        ),
      );
    }
    // Balance the columns by a rough height guess.
    final cols = [<ProjectNote>[], <ProjectNote>[]];
    final h = [0.0, 0.0];
    for (final n in notes) {
      final c = h[0] <= h[1] ? 0 : 1;
      cols[c].add(n);
      h[c] += _guess(n);
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverToBoxAdapter(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, col) in cols.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    for (final n in col)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NoteCard(note: n),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static double _guess(ProjectNote n) {
    final lines = n.rich.lines.where((l) => l.$1.trim().isNotEmpty).length;
    return 60 + lines.clamp(0, 8) * 20 + (n.rich.images.isEmpty ? 0 : 120);
  }
}

/// A note's card: photo, title, a preview (checklists show their boxes),
/// folder or project, and when it was edited. Long-press for options.
class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.note, this.compact = false});

  final ProjectNote note;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // A locked note's card shows only its title.
    final rich = note.locked ? NoteContent.fromText('') : note.rich;
    final atts = rich.attachments;
    final photo = atts
        .where(
          (a) => a.type == NoteAttachment.image || a.type == NoteAttachment.ink,
        )
        .firstOrNull;
    final voice = atts.where((a) => a.type == NoteAttachment.audio).toList();
    final pdfs = atts.where((a) => a.type == NoteAttachment.pdf).length;
    final extras = <(IconData, String)>[
      if (voice.isNotEmpty)
        (
          Icons.mic_none_rounded,
          formatClock(
            Duration(milliseconds: voice.fold(0, (t, a) => t + a.ms)),
          ),
        ),
      if (pdfs > 0)
        (Icons.picture_as_pdf_outlined, pdfs == 1 ? 'PDF' : '$pdfs PDFs'),
    ];
    final (done, all) = rich.checklist;
    final lines = rich.lines.where((l) => l.$1.trim().isNotEmpty).toList();
    // The first line is the title when there's no title.
    final body = note.title.trim().isEmpty && lines.isNotEmpty
        ? lines.skip(1).toList()
        : lines;
    final folder = store.folders.folder(note.folderId);
    final project = note.inProject ? store.index.list(note.listId) : null;
    final where = project?.name ?? folder?.name;
    final whereColor = project != null
        ? Color(project.color)
        : folder != null
        ? Color(folder.color)
        : null;

    final preview = <Widget>[
      if (note.locked)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Icon(
                Icons.lock_rounded,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Locked',
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      for (final (line, style) in body.take(compact ? 2 : 7))
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (style == 'checked' || style == 'unchecked')
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 6),
                  child: Icon(
                    style == 'checked'
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                    size: 15,
                    color: style == 'checked'
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                )
              else if (style == 'bullet')
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '•',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              Expanded(
                child: Text(
                  line,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    fontSize: 13,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                    decoration: style == 'checked'
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];

    return Semantics(
      button: true,
      label: note.displayTitle,
      child: Bouncy(
        child: BubbleCard(
          base: noteTint(context, note.color),
          tint: note.color == null ? null : Color(note.color!),
          strength: 0.8,
          child: InkWell(
            onTap: () =>
                Navigator.of(context).push(NoteEditorScreen.route(note.id)),
            onLongPress: () => noteActions(context, note),
            child: compact
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _TitleRow(note: note),
                              ...preview,
                              const SizedBox(height: 6),
                              _Footer(
                                where: where,
                                whereColor: whereColor,
                                note: note,
                                checklist: all > 0 ? '$done/$all' : null,
                                extras: extras,
                              ),
                            ],
                          ),
                        ),
                        if (photo != null) ...[
                          const SizedBox(width: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: _Visual(item: photo, width: 64, height: 64),
                          ),
                        ],
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (photo != null) _Visual(item: photo, height: 116),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _TitleRow(note: note),
                            ...preview,
                            const SizedBox(height: 8),
                            _Footer(
                              where: where,
                              whereColor: whereColor,
                              note: note,
                              checklist: all > 0 ? '$done/$all' : null,
                              extras: extras,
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

class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.note});
  final ProjectNote note;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          note.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurface,
            letterSpacing: 0,
          ),
        ),
      ),
      if (note.pinned)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            Icons.push_pin_rounded,
            size: 14,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
    ],
  );
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.where,
    required this.whereColor,
    required this.note,
    required this.checklist,
    this.extras = const [],
  });

  final List<(IconData, String)> extras;
  final String? where;
  final Color? whereColor;
  final ProjectNote note;
  final String? checklist;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant);
    return Wrap(
      spacing: 8,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (where != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                note.inProject
                    ? Icons.work_outline_rounded
                    : Icons.folder_rounded,
                size: 12,
                color: whereColor,
              ),
              const SizedBox(width: 3),
              Text(where!, style: style),
            ],
          ),
        if (checklist != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.checklist_rounded,
                size: 13,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 3),
              Text(checklist!, style: style),
            ],
          ),
        for (final (icon, label) in extras)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: scheme.onSurfaceVariant),
              const SizedBox(width: 3),
              Text(label, style: style),
            ],
          ),
        Text(relativeDay(note.updatedAt, store.now), style: style),
      ],
    );
  }
}

/// A photo, or a drawing on its paper (top of the ink, cropped).
class _Visual extends StatelessWidget {
  const _Visual({required this.item, this.width, required this.height});
  final NoteAttachment item;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (item.type == NoteAttachment.image) {
      return _Photo(path: item.path, width: width, height: height);
    }
    return Container(
      width: width ?? double.infinity,
      height: height,
      color: paperColor,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: InkPreview(path: item.path, minHeight: 200),
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.path, this.width, required this.height});
  final String path;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => Image.file(
    File(path),
    width: width ?? double.infinity,
    height: height,
    fit: BoxFit.cover,
    cacheWidth: 600,
    errorBuilder: (_, _, _) => Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    ),
  );
}

/// Long-press options for a note: pin, color, move, delete (with Undo).
Future<void> noteActions(BuildContext context, ProjectNote note) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              note.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          ListTile(
            leading: Icon(
              note.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            ),
            title: Text(note.pinned ? 'Unpin' : 'Pin to top'),
            onTap: () => Navigator.pop(context, 'pin'),
          ),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('Copy text'),
            onTap: () => Navigator.pop(context, 'copy'),
          ),
          ListTile(
            leading: Icon(
              note.locked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
            ),
            title: Text(note.locked ? 'Remove lock' : 'Lock note'),
            onTap: () => Navigator.pop(context, 'lock'),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Color'),
            onTap: () => Navigator.pop(context, 'color'),
          ),
          if (!note.inProject)
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('Move to folder'),
              onTap: () => Navigator.pop(context, 'move'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded),
            title: const Text('Delete'),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (!context.mounted || pick == null) return;
  switch (pick) {
    case 'lock':
      if (!await NoteLock.instance.unlock(
        context,
        reason: note.locked ? 'Remove the lock' : 'Lock this note',
      )) {
        return;
      }
      await store.updateNote(
        store.note(note.id)!.copyWith(locked: !note.locked),
        touch: false,
      );
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(note.locked ? 'Lock removed' : 'Note locked')),
        );
    case 'copy':
      if (note.locked &&
          !await NoteLock.instance.unlock(
            context,
            reason: 'Copy your locked note',
          )) {
        return;
      }
      if (!context.mounted) return;
      final text = note.rich.plainText.trim();
      await copyText(
        context,
        [
          if (note.title.trim().isNotEmpty) note.title.trim(),
          if (text.isNotEmpty) text,
        ].join('\n\n'),
        what: 'the note',
      );
    case 'pin':
      await store.updateNote(note.copyWith(pinned: !note.pinned), touch: false);
    case 'color':
      final c = await pickNoteColor(context, note.color);
      if (c != null) {
        await store.updateNote(
          store.note(note.id)!.copyWith(color: c == -1 ? null : c),
          touch: false,
        );
      }
    case 'move':
      final c = await pickFolder(
        context,
        current: note.folderId,
        title: 'Move to',
      );
      if (c != null) {
        await store.updateNote(
          store.note(note.id)!.copyWith(folderId: c.folderId),
          touch: false,
        );
      }
    case 'delete':
      final gone = await store.deleteNote(note.id);
      if (gone == null) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            persist: false,
            duration: const Duration(seconds: 10),
            content: Text('Deleted “${gone.displayTitle}”'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => store.restoreNote(gone),
            ),
          ),
        );
  }
}
