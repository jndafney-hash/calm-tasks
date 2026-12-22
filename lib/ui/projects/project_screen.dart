import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../platform/file_vault.dart';
import '../lists/edit_list_sheet.dart';
import '../lists/lists_screen.dart';
import '../store_scope.dart';
import '../widgets/task_tile.dart';
import '../notes/note_editor_screen.dart';

/// A project: Tasks (in sections you name), Notes and Files.
class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.listId, this.vault});

  final int listId;
  final FileVault? vault;

  static Route<void> route(int listId) =>
      MaterialPageRoute(builder: (_) => ProjectScreen(listId: listId));

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));
  late final FileVault _vault = widget.vault ?? FileVault();
  var _showDone = false;
  var _busy = false;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _newNote() async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    final n = await store.addNote(widget.listId);
    nav.push(NoteEditorScreen.route(n.id, isNew: true));
  }

  Future<void> _attach() async {
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final files = await _vault.pickAndStore(widget.listId);
      for (final f in files) {
        await store.addAttachment(
          listId: widget.listId,
          name: f.name,
          path: f.path,
          size: f.size,
        );
      }
      if (files.isNotEmpty) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              files.length == 1
                  ? 'Attached “${files.single.name}”'
                  : 'Attached ${files.length} files',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn’t attach that file.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addSection() async {
    final store = StoreScope.read(context);
    final name = await _askName(context, title: 'New section');
    if (name != null && name.trim().isNotEmpty) {
      await store.addList(
        name,
        parentId: widget.listId,
        kind: ListKind.section,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final project = index.list(widget.listId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (project == null) return Scaffold(appBar: AppBar());
    final color = Color(project.color);
    final (done, total) = index.listProgress(project.id);
    final path = index.listPath(project.id);
    final notes = store.notesFor(project.id);
    final files = store.filesFor(project.id);

    return Scaffold(
      floatingActionButton: switch (_tabs.index) {
        0 => FloatingActionButton.extended(
          shape: const StadiumBorder(),
          onPressed: _addSection,
          icon: const Icon(Icons.playlist_add_rounded),
          label: const Text('Section'),
        ),
        1 => FloatingActionButton.extended(
          shape: const StadiumBorder(),
          onPressed: _newNote,
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('Note'),
        ),
        _ => FloatingActionButton.extended(
          shape: const StadiumBorder(),
          onPressed: _busy ? null : _attach,
          icon: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : const Icon(Icons.attach_file_rounded),
          label: const Text('Attach'),
        ),
      },
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverAppBar(
            pinned: true,
            actions: [
              if (_tabs.index == 0)
                IconButton(
                  tooltip: _showDone ? 'Hide finished' : 'Show finished',
                  icon: Icon(
                    _showDone
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                  ),
                  onPressed: () => setState(() => _showDone = !_showDone),
                ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (v) async {
                  switch (v) {
                    case 'edit':
                      await showEditList(context, list: project);
                    case 'delete':
                      final nav = Navigator.of(context);
                      if (await confirmDeleteList(context, project)) nav.pop();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit project')),
                  PopupMenuItem(value: 'delete', child: Text('Delete project')),
                ],
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Row(
                children: [
                  _ProgressRing(done: done, total: total, color: color),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (path.length > 1)
                          Text(
                            path
                                .take(path.length - 1)
                                .map((l) => l.name)
                                .join('  ›  '),
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        Text(project.name, style: text.headlineMedium),
                        Text(
                          total == 0
                              ? 'Project'
                              : '${total - done} open · $done done',
                          style: text.bodySmall?.copyWith(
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
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabsHeader(
              TabBar(
                controller: _tabs,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                ),
                labelStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                labelColor: scheme.primary,
                unselectedLabelColor: scheme.onSurfaceVariant,
                tabs: [
                  const Tab(text: 'Tasks'),
                  Tab(text: notes.isEmpty ? 'Notes' : 'Notes ${notes.length}'),
                  Tab(text: files.isEmpty ? 'Files' : 'Files ${files.length}'),
                ],
              ),
              scheme.surface,
              scheme.surfaceContainerHighest,
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabs,
          children: [
            _TasksTab(project: project, showDone: _showDone),
            _NotesTab(notes: notes, onNew: _newNote),
            _FilesTab(files: files, vault: _vault, onAttach: _attach),
          ],
        ),
      ),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader(this.bar, this.background, this.track);
  final TabBar bar;
  final Color background;
  final Color track;

  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(
    color: background,
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(18),
      ),
      child: bar,
    ),
  );

  @override
  bool shouldRebuild(_TabsHeader old) =>
      old.bar != bar || old.background != background;
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.done,
    required this.total,
    required this.color,
  });

  static const size = 56.0;
  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: total == 0 ? 0 : done / total),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => CircularProgressIndicator(
              value: v,
              strokeWidth: size / 9,
              strokeCap: StrokeCap.round,
              color: color,
              backgroundColor: color.withValues(alpha: 0.16),
              constraints: BoxConstraints.tight(Size(size, size)),
            ),
          ),
          Icon(
            Icons.rocket_launch_outlined,
            size: size * 0.4,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// Small progress ring for list rows.
class MiniProgressRing extends StatelessWidget {
  const MiniProgressRing({
    super.key,
    required this.done,
    required this.total,
    required this.color,
  });

  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 30,
    height: 30,
    child: Stack(
      alignment: Alignment.center,
      children: [
        CircularProgressIndicator(
          value: total == 0 ? 0 : done / total,
          strokeWidth: 3.5,
          strokeCap: StrokeCap.round,
          color: color,
          backgroundColor: color.withValues(alpha: 0.18),
          constraints: BoxConstraints.tight(const Size(26, 26)),
        ),
        Icon(Icons.rocket_launch_rounded, size: 12, color: color),
      ],
    ),
  );
}

// ------------------------------------------------------------------ tasks

class _TasksTab extends StatefulWidget {
  const _TasksTab({required this.project, required this.showDone});

  final TaskList project;
  final bool showDone;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  final _collapsed = <int>{};

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final scheme = Theme.of(context).colorScheme;
    final p = widget.project;
    final loose = index.tasksInList(p.id, store.now, showDone: widget.showDone);
    final sections = index.sectionsOf(p.id);

    return CustomScrollView(
      key: const PageStorageKey('tasks'),
      slivers: [
        if (loose.isNotEmpty || sections.isEmpty) ...[
          _TaskSliver(tasks: loose),
          SliverToBoxAdapter(
            child: _InlineAdd(listId: p.id, hint: 'Add a task'),
          ),
        ],
        for (final s in sections) ...[
          SliverToBoxAdapter(
            child: _SectionHeader(
              section: s,
              open: index.openCount(s.id),
              collapsed: _collapsed.contains(s.id),
              onToggle: () => setState(
                () => _collapsed.contains(s.id)
                    ? _collapsed.remove(s.id)
                    : _collapsed.add(s.id),
              ),
            ),
          ),
          if (!_collapsed.contains(s.id)) ...[
            _TaskSliver(
              tasks: index.tasksInList(
                s.id,
                store.now,
                showDone: widget.showDone,
              ),
            ),
            SliverToBoxAdapter(
              child: _InlineAdd(listId: s.id, hint: 'Add to ${s.name}'),
            ),
          ],
        ],
        if (sections.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Text(
                'Tip: tap Section to group tasks, like “Tests to run” or '
                '“Ideas to add”.',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

class _TaskSliver extends StatelessWidget {
  const _TaskSliver({required this.tasks});
  final List<TaskItem> tasks;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    sliver: SliverList.separated(
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) =>
          TaskTile(key: ValueKey(tasks[i].id), task: tasks[i], showList: false),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.section,
    required this.open,
    required this.collapsed,
    required this.onToggle,
  });

  final TaskList section;
  final int open;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.read(context);
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 8, 2),
        child: Row(
          children: [
            AnimatedRotation(
              turns: collapsed ? -0.25 : 0,
              duration: const Duration(milliseconds: 200),
              child: Icon(
                Icons.expand_more_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                section.name.toUpperCase(),
                style: text.titleSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            if (open > 0)
              Text(
                '$open',
                style: text.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            const Spacer(),
            PopupMenuButton<String>(
              tooltip: 'Section options',
              icon: Icon(
                Icons.more_horiz_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onSelected: (v) async {
                if (v == 'rename') {
                  final name = await _askName(
                    context,
                    title: 'Rename section',
                    initial: section.name,
                  );
                  if (name != null && name.trim().isNotEmpty) {
                    await store.updateList(section.copyWith(name: name.trim()));
                  }
                } else if (v == 'delete' && context.mounted) {
                  await confirmDeleteList(context, section);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'delete', child: Text('Delete section')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "+ Add to Tests to run": type and press enter; stays open for the next.
class _InlineAdd extends StatefulWidget {
  const _InlineAdd({required this.listId, required this.hint});
  final int listId;
  final String hint;

  @override
  State<_InlineAdd> createState() => _InlineAddState();
}

class _InlineAddState extends State<_InlineAdd> {
  final _c = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    _c.clear();
    await StoreScope.read(context).addTask(title: t, listId: widget.listId);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Icon(Icons.add_rounded, color: scheme.primary),
          ),
          Expanded(
            child: TextField(
              controller: _c,
              focusNode: _focus,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ notes

class _NotesTab extends StatelessWidget {
  const _NotesTab({required this.notes, required this.onNew});

  final List<ProjectNote> notes;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final now = StoreScope.of(context).now;
    if (notes.isEmpty) {
      return _EmptyTab(
        icon: Icons.sticky_note_2_outlined,
        title: 'No notes yet',
        body: 'Keep plans, decisions and ideas here.',
        action: 'New note',
        onAction: onNew,
      );
    }
    return ListView.separated(
      key: const PageStorageKey('notes'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: notes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final n = notes[i];
        final preview = n.locked ? '🔒 Locked' : n.body.trim();
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () =>
                Navigator.of(context).push(NoteEditorScreen.route(n.id)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.title.trim().isEmpty ? 'Untitled' : n.title,
                          style: text.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (n.pinned)
                        Icon(
                          Icons.push_pin_rounded,
                          size: 16,
                          color: scheme.primary,
                          semanticLabel: 'Pinned',
                        ),
                    ],
                  ),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      preview,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Edited ${relativeDay(n.updatedAt, now).toLowerCase()}',
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ files

class _FilesTab extends StatelessWidget {
  const _FilesTab({
    required this.files,
    required this.vault,
    required this.onAttach,
  });

  final List<Attachment> files;
  final FileVault vault;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = StoreScope.of(context);
    if (files.isEmpty) {
      return _EmptyTab(
        icon: Icons.folder_open_rounded,
        title: 'No files yet',
        body: 'Attach screenshots, logs, PDFs — anything.',
        action: 'Attach files',
        onAction: onAttach,
      );
    }
    return ListView.separated(
      key: const PageStorageKey('files'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
      itemCount: files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final f = files[i];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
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
                        errorBuilder: (_, _, _) => _FileIcon(f),
                      )
                    : _FileIcon(f),
              ),
            ),
            title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${formatBytes(f.size)} · ${relativeDay(f.addedAt, store.now)}',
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
          ),
        );
      },
    );
  }
}

class _FileIcon extends StatelessWidget {
  const _FileIcon(this.file);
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

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(40, 48, 40, 120),
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 36, color: scheme.primary),
          ),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton(onPressed: onAction, child: Text(action)),
        ),
      ],
    );
  }
}

/// A one-field dialog for a name.
Future<String?> _askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'e.g. Tests to run'),
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, c.text),
          child: const Text('Save'),
        ),
      ],
    ),
  ).whenComplete(c.dispose);
}
