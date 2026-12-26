import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/supplies.dart';
import 'supplies_ui.dart';

import '../../data/vibe_sync.dart';
import 'project_board.dart';
import 'vibe_panel.dart';
import 'vibe_history.dart' show BuildChip;
import 'vibe_tabs.dart';
import 'build_rings.dart' show BuildRings, BuildPart;
import 'vibe_look.dart' show VibeLookScope;
import 'project_test_run.dart';
import 'hold_refresh.dart';
import '../widgets/shortcut_dock.dart';
import 'clay_ui.dart';

import 'gaming_ui.dart';
import 'hobby_kit_ui.dart';
import 'print_ui.dart';
import 'panel_home.dart';
import 'vibe_hobby.dart';

import 'page_theme_ui.dart';
import 'question_box.dart';
import 'plan_editor.dart';
import 'render_review.dart';
import '../../core/vibe.dart';
import '../../core/page_theme.dart';

import '../../core/dates.dart';
import '../../core/models.dart';
import '../../platform/file_vault.dart';
import '../../data/project_extras.dart';
import 'project_extras_ui.dart';
import 'project_logo.dart';
import '../lists/edit_list_sheet.dart';
import '../lists/lists_screen.dart';
import '../home/home_screen.dart' show newProject;
import '../store_scope.dart';
import '../widgets/drag_bar.dart';
import '../widgets/task_tile.dart';
import '../notes/note_editor_screen.dart';
import '../lists/archive.dart';
import '../widgets/file_tile.dart';
import '../../core/focus.dart';
import '../../core/blocks.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../task/task_detail_screen.dart';
import '../widgets/add_menu.dart';
import '../widgets/bubble_card.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';
import '../related/related_card.dart';

/// A project: a stack of blocks you choose and order (task lists,
/// shopping lists, notes, files), under its area.
class ProjectScreen extends StatefulWidget with PlaceId {
  @override
  String get placeId => 'project.$listId';

  const ProjectScreen({super.key, required this.listId, this.vault});

  final int listId;
  final FileVault? vault;

  static Route<void> route(int listId) =>
      MaterialPageRoute(builder: (_) => ProjectScreen(listId: listId));

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  late final FileVault _vault = widget.vault ?? FileVault();
  var _showDone = false;
  var _busy = false;

  String get _prefKey => 'blocks.${widget.listId}';

  List<ProjectBlock> _blocks(TaskStore store) {
    final index = store.index;
    return resolveBlocks(
      parseBlocks(store.pref(_prefKey)),
      sectionIds: [for (final s in index.sectionsOf(widget.listId)) s.id],
      hasLooseTasks: index
          .tasksInList(widget.listId, store.now, showDone: true)
          .isNotEmpty,
    );
  }

  Future<void> _saveBlocks(List<ProjectBlock> b) =>
      StoreScope.read(context).setPref(_prefKey, encodeBlocks(b));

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

  /// "+ Add": pick a block kind (task lists and shopping lists get a
  /// name and a section of their own).
  Future<void> _addBlock() async {
    final store = StoreScope.read(context);
    final blocks = _blocks(store);
    final kind = await showModalBottomSheet<BlockKind>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Add to this project',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              for (final k in BlockKind.values)
                ListTile(
                  leading: Icon(blockIcon(k)),
                  title: Text(blockKindLabel(k)),
                  subtitle: Text(switch (k) {
                    BlockKind.tasks => 'Steps, ideas, bugs to fix… name it.',
                    BlockKind.shopping =>
                      'Things to buy; send them to your '
                          'Shopping list (and Walmart cart).',
                    BlockKind.notes => 'Plans, write-ups, photos, drawings.',
                    BlockKind.files => 'PDFs, screenshots, anything.',
                    BlockKind.research =>
                      'Things to look up later, and what you found.',
                    BlockKind.budget => 'Costs, what you paid, and a limit.',
                    BlockKind.log => 'Dated updates: what you did, learned.',
                    BlockKind.ideas => 'Maybes and "what if"s, kept for later.',
                    BlockKind.contacts =>
                      'People for this: tap to call or email.',
                    BlockKind.specs =>
                      'Sizes, colors, model numbers to keep handy.',
                    BlockKind.supplies =>
                      'What to buy: compare prices, brands and stores. '
                          'Shows in Shopping too.',
                  }),
                  enabled:
                      k == BlockKind.tasks ||
                      k == BlockKind.shopping ||
                      (k == BlockKind.supplies &&
                          blocks
                                  .where((b) => b.kind == BlockKind.supplies)
                                  .length <
                              SupplyRole.values.length) ||
                      !blocks.any((b) => b.kind == k),
                  onTap: () => Navigator.pop(context, k),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
    if (kind == null || !mounted) return;
    ProjectBlock block;
    if (kind == BlockKind.supplies) {
      final project = store.index.list(widget.listId);
      if (project == null) return;
      final b = await pickSupplyBlock(context, project, blocks);
      if (b == null) return;
      block = b;
    } else if (kind == BlockKind.tasks || kind == BlockKind.shopping) {
      final name = await _askName(
        context,
        title: kind == BlockKind.tasks ? 'New task list' : 'New shopping list',
        hint: kind == BlockKind.tasks ? 'e.g. To set up' : 'e.g. Parts to buy',
      );
      if (name == null || name.trim().isEmpty) return;
      final section = await store.addList(
        name,
        parentId: widget.listId,
        kind: ListKind.section,
      );
      block = ProjectBlock(kind, sectionId: section.id);
    } else {
      block = ProjectBlock(kind);
    }
    // The list from before the new section existed: otherwise it would
    // already show up as a plain task list.
    await _saveBlocks([...blocks, block]);
  }

  Future<void> _blockMenu(ProjectBlock b, String action) async {
    final store = StoreScope.read(context);
    final blocks = [..._blocks(store)];
    final i = blocks.indexWhere((x) => x.key == b.key);
    if (i < 0) return;
    switch (action) {
      case 'arrange':
        await showArrangeSections(context, widget.listId);
        return;
      case 'up' when i > 0:
        blocks.insert(i - 1, blocks.removeAt(i));
      case 'down' when i < blocks.length - 1:
        blocks.insert(i + 1, blocks.removeAt(i));
      case 'rename' when b.kind == BlockKind.supplies:
        final project = store.index.list(widget.listId);
        if (project == null) return;
        final label = await askSupplyLabel(
          context,
          project.name,
          b.role!,
          initial: supplyTitle(b),
        );
        if (label == null) return;
        blocks[i] = b.copyWith(label: label);
        await ShoppingList.of(store).relabel(
          project.id,
          b.role!,
          section: projectSection(project),
          label: label,
        );
      case 'rename':
        final section = store.index.list(b.sectionId);
        if (section == null) return;
        final name = await _askName(
          context,
          title: 'Rename',
          initial: section.name,
        );
        if (name != null && name.trim().isNotEmpty) {
          await store.updateList(section.copyWith(name: name.trim()));
        }
        return;
      case 'remove':
        final section = store.index.list(b.sectionId);
        if (section != null) {
          // Its items go with it (asks first).
          if (!mounted || !await confirmDeleteList(context, section)) return;
          blocks.removeAt(i);
        } else {
          if (b.kind == BlockKind.tasks) {
            final loose = store.index.tasksInList(
              widget.listId,
              store.now,
              showDone: true,
            );
            if (loose.isNotEmpty) {
              final yes = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: const Text('Delete these tasks?'),
                  content: Text(
                    '${loose.length} task${loose.length == 1 ? '' : 's'} '
                    'will be deleted.',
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
              if (yes != true) return;
              for (final t in loose) {
                await store.deleteTask(t.id);
              }
            }
          }
          blocks.removeAt(i);
        }
      default:
        return;
    }
    await _saveBlocks(blocks);
  }

  /// Headers, to scroll to a block opened from the board.
  final _headerKeys = <String, GlobalKey>{};

  /// Board card tapped: back to the list, that block open, scrolled to.
  Future<void> _openFromBoard(ProjectBlock b) async {
    final store = StoreScope.read(context);
    await setBoardOn(store, widget.listId, false);
    if (b.collapsed) await _toggle(b);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _headerKeys[b.key]?.currentContext;
      if (c != null && c.mounted) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _toggle(ProjectBlock b) async {
    final store = StoreScope.read(context);
    await _saveBlocks([
      for (final x in _blocks(store))
        x.key == b.key ? x.copyWith(collapsed: !x.collapsed) : x,
    ]);
  }

  // Build 247: the theme covers the whole page, not just the header;
  // the page builds inside it so cards and words pick up its colors.
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return ThemedPage(
      theme: pageThemeOf(store, widget.listId),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final store = StoreScope.of(context);
    final index = store.index;
    final project = index.list(widget.listId);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (project == null) return Scaffold(appBar: AppBar());
    final color = Color(project.color);
    final (done, total) = index.listProgress(project.id);
    final path = index.listPath(project.id);
    final extras = ProjectExtras(store, project.id);
    final gamingHere =
        panelHome(store, project.id) == project.id &&
        showsGaming(store, project.id);
    final blocks = _blocks(store);
    final vibeApp = VibeSync.of(store).repoOf(project.id) != null;
    final pageTheme = pageThemeOf(store, project.id);
    // Header text in the theme's ink (build 237).
    final ink = pageTheme == null ? null : Color(pageTheme.ink);
    final ht = ink == null
        ? text
        : text.apply(bodyColor: ink, displayColor: ink);
    final hs = ink == null
        ? scheme
        : scheme.copyWith(
            onSurface: ink,
            onSurfaceVariant: ink.withValues(alpha: 0.75),
            primary: ink,
          );

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        shape: const StadiumBorder(),
        onPressed: _addBlock,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            actions: [
              if (VibeSync.of(store).repoOf(project.id) != null)
                RefreshButton(listId: project.id),
              IconButton(
                key: const ValueKey('board-toggle'),
                tooltip: boardOn(store, project.id)
                    ? 'List view'
                    : 'Board view',
                icon: Icon(
                  boardOn(store, project.id)
                      ? Icons.view_agenda_outlined
                      : Icons.dashboard_outlined,
                ),
                onPressed: () =>
                    setBoardOn(store, project.id, !boardOn(store, project.id)),
              ),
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
                    case 'icon':
                      await showProjectIconSheet(
                        context,
                        store,
                        project.id,
                        color: color,
                        vault: _vault,
                      );
                      if (mounted) setState(() {});
                    case 'files':
                      await _attach();
                    case 'theme':
                      await showThemeIdeas(context, project.id);
                    case 'vibe':
                      await showVibeLink(context, project.id);
                    case 'plan':
                      await openPlanEditor(context, project.id);
                    case 'area':
                      await moveToArea(context, project);
                    case 'archive':
                      await toggleArchive(context, project);
                    case 'delete':
                      final nav = Navigator.of(context);
                      if (await confirmDeleteList(context, project)) nav.pop();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Name and color'),
                  ),
                  const PopupMenuItem(
                    value: 'icon',
                    child: Text('Change icon or picture'),
                  ),
                  const PopupMenuItem(value: 'files', child: Text('Add files')),
                  const PopupMenuItem(
                    value: 'theme',
                    child: Text('✨ Theme ideas'),
                  ),
                  if (VibeSync.of(store).repoOf(project.id) != null)
                    const PopupMenuItem(
                      value: 'plan',
                      child: Text('Edit build plan'),
                    ),
                  const PopupMenuItem(
                    value: 'vibe',
                    child: Text('GitHub and Claude'),
                  ),
                  const PopupMenuItem(
                    value: 'area',
                    child: Text('Move to another hobby or goal'),
                  ),
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(
                      project.archived
                          ? 'Bring back from archive'
                          : 'Archive project',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete project'),
                  ),
                ],
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: _themed(
              pageTheme,
              Padding(
                padding: EdgeInsets.fromLTRB(
                  pageTheme == null ? 24 : 16,
                  0,
                  pageTheme == null ? 24 : 16,
                  pageTheme == null ? 8 : 0,
                ),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        HoldToRefresh(
                          listId: project.id,
                          child: _ProgressRing(
                            done: done,
                            total: total,
                            color: color,
                            logo: logoPathOf(store, project.id),
                            icon: projectIconOf(store, project.id),
                          ),
                        ),
                        Positioned(
                          right: -6,
                          top: -6,
                          child: ProjectHand(listId: project.id, size: 30),
                        ),
                      ],
                    ),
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
                              style: ht.bodySmall?.copyWith(
                                color: hs.onSurfaceVariant,
                              ),
                            ),
                          // Build 342: "▶ 340" by the name, on every tab.
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  project.name,
                                  key: const ValueKey('project-title'),
                                  // Build 383: Modeling Clay's title is
                                  // in the bubbly clay font.
                                  style: pageTheme?.motif == PageMotif.clay
                                      ? ht.headlineMedium?.copyWith(
                                          fontFamily: 'Modak',
                                          fontWeight: FontWeight.w400,
                                          height: 1.05,
                                          letterSpacing: 0.5,
                                        )
                                      : pageTheme?.motif == PageMotif.printer
                                      ? ht.headlineMedium?.copyWith(
                                          fontFamily: 'ChakraPetch',
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFFFF6B1A),
                                        )
                                      : ht.headlineMedium,
                                ),
                              ),
                              BuildChip(listId: project.id),
                            ],
                          ),
                          // Short summary: tap to write or change it.
                          InkWell(
                            key: const ValueKey('project-summary'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () =>
                                editProjectSummary(context, project.id),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                extras.summary.isEmpty
                                    ? '+ Add a short summary'
                                    : extras.summary,
                                style: ht.bodyMedium?.copyWith(
                                  color: extras.summary.isEmpty
                                      ? hs.primary
                                      : hs.onSurface,
                                ),
                              ),
                            ),
                          ),
                          Text(
                            [
                              total == 0
                                  ? 'Project'
                                  : '${total - done} open · $done done',
                              if (store.focusOnList(project.id) case final m
                                  when m > 0)
                                '${formatFocusMinutes(m)} focused',
                            ].join(' · '),
                            style: ht.bodySmall?.copyWith(
                              color: hs.onSurfaceVariant,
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
          // Claude's question, pinned above everything until answered.
          // Build 336: an app's page shows these in Current › Decide now.
          if (!vibeApp && asksYou(context, project.id))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: QuestionBox(listId: project.id),
              ),
            ),
          // Build 318: a render waiting for you, pinned the same way.
          if (!vibeApp && rendersWaiting(context, project.id).isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                child: RenderPeek(listId: project.id),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Build 261: apps and websites for this project, on top.
                  // Build 344: an app's shortcuts live on the Today card.
                  if (!vibeApp) ...[
                    ShortcutDock(
                      store: store,
                      listId: project.id,
                      suggest: [
                        for (final r in extras.research)
                          if (r.url.isNotEmpty) r.url,
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  // A hobby's page: its projects, one tap away. Build 284:
                  // Gaming's page leads with Playing now instead (its
                  // projects show here only if it has any).
                  // Build 357: the Vibe page's projects are its rings
                  // (New project is the ＋ ring there).
                  if (project.isFolder &&
                      !isVibeHobby(store, project.id) &&
                      !(gamingHere &&
                          index
                              .childLists(project.id)
                              .every((p) => p.archived))) ...[
                    Text('Projects in ${project.name}', style: text.titleSmall),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final p in index.childLists(project.id))
                          if (!p.archived)
                            ActionChip(
                              key: ValueKey('hobby-project-${p.id}'),
                              shape: const StadiumBorder(),
                              avatar: Icon(
                                Icons.circle,
                                size: 12,
                                color: Color(p.color),
                              ),
                              label: Text(p.name),
                              onPressed: () =>
                                  Navigator.of(context)
                                      .push(ProjectScreen.route(p.id)),
                            ),
                        ActionChip(
                          shape: const StadiumBorder(),
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('New project'),
                          onPressed: () => newProject(context, area: project),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  // Build 357: a Vibe Code app has no status pill or
                  // "ready to test" banner: its build ring is on top.
                  if (!vibeApp &&
                      !isVibeHobby(store, project.id) &&
                      (!gamingHere ||
                          extras.status.status != ProjectStatus.green ||
                          extras.status.reason.isNotEmpty))
                    StatusPill(listId: project.id),
                  if (!vibeApp &&
                      !isVibeHobby(store, project.id) &&
                      extras.status.auto?.kind != VibeKind.question &&
                      (extras.status.status != ProjectStatus.green ||
                          extras.status.reason.isNotEmpty)) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => editProjectStatus(context, project.id),
                      child: HoldupBanner(listId: project.id),
                    ),
                  ],
                  // Build 336: Current · Queue · Entries · Tests.
                  if (vibeApp) ...[
                    VibeLookScope(
                      look: vibeLookFor(store, project.id),
                      child: BuildRings(
                        listId: project.id,
                        run: runFor(store, project.id),
                        part: BuildPart.top,
                      ),
                    ),
                    const SizedBox(height: 10),
                    VibeTabs(listId: project.id),
                  ],
                ],
              ),
            ),
          ),
          // Build 261: a hobby page (Gaming, Clay, 3D printing, Plants)
          // lives on the topmost list wearing it; its projects link there.
          if (isVibeHobby(store, project.id))
            SliverToBoxAdapter(child: VibeHobbyPanel(listId: project.id)),
          if (panelHome(store, project.id) case final home?) ...[
            if (home != project.id)
              SliverToBoxAdapter(child: _PanelLink(home: home))
            else if (showsClay(store, project.id))
              SliverToBoxAdapter(child: ClayPanel(listId: project.id))
            else if (showsGaming(store, project.id))
              ...gamingSlivers(context, project.id)
            else if (showsPrinting(store, project.id))
              SliverToBoxAdapter(child: PrintPanel(listId: project.id))
            else if (kitFor(store, project.id) case final kit?)
              SliverToBoxAdapter(
                child: HobbyKitPanel(listId: project.id, kit: kit),
              ),
          ],
          if (blocks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 40, 32, 0),
                child: Text(
                  'Empty project. Tap Add for task lists, shopping lists, '
                  'notes or files.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
          if (boardOn(store, project.id))
            SliverToBoxAdapter(
              child: ProjectBoard(
                project: project,
                blocks: blocks,
                onOpen: _openFromBoard,
                onMove: (b, dir) => _blockMenu(b, dir),
              ),
            ),
          for (final (i, b)
              in (boardOn(store, project.id) ? const <ProjectBlock>[] : blocks)
                  .indexed) ...[
            SliverToBoxAdapter(
              key: _headerKeys.putIfAbsent(b.key, GlobalKey.new),
              child: _BlockHeader(
                block: b,
                project: project,
                first: i == 0,
                last: i == blocks.length - 1,
                onToggle: () => _toggle(b),
                onMenu: (a) => _blockMenu(b, a),
              ),
            ),
            if (!b.collapsed)
              ...switch (b.kind) {
                BlockKind.tasks || BlockKind.shopping => _taskBlock(b, project),
                BlockKind.notes => [
                  _NotesSliver(
                    notes: store.notesFor(project.id),
                    onNew: _newNote,
                  ),
                ],
                BlockKind.files => [
                  _FilesSliver(
                    files: store.filesFor(project.id),
                    vault: _vault,
                    busy: _busy,
                    onAttach: _attach,
                  ),
                ],
                BlockKind.research => [ResearchSliver(listId: project.id)],
                BlockKind.budget => [
                  BudgetSliver(listId: project.id, color: Color(project.color)),
                ],
                BlockKind.log => [
                  LogSliver(listId: project.id, color: Color(project.color)),
                ],
                BlockKind.ideas || BlockKind.contacts || BlockKind.specs => [
                  EntrySliver(
                    listId: project.id,
                    kind: b.kind.name,
                    color: Color(project.color),
                  ),
                ],
                BlockKind.supplies => [
                  SuppliesSliver(project: project, block: b),
                ],
              },
          ],
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverToBoxAdapter(
              child: RelatedCard(
                ref: 'list:${widget.listId}',
                // Build 344: counts that open one kind at a time.
                counts: isVibeHobby(store, widget.listId) || vibeApp,
              ),
            ),
          ),
          TestRunLink.sliver('Projects'),
          const SliverToBoxAdapter(child: SizedBox(height: 72)),
        ],
      ),
    );
  }

  List<Widget> _taskBlock(ProjectBlock b, TaskList project) {
    final store = StoreScope.of(context);
    final id = b.sectionId ?? project.id;
    final tasks = store.index.tasksInList(id, store.now, showDone: _showDone);
    final shopping = b.kind == BlockKind.shopping;
    final open = store.index
        .tasksInList(id, store.now, showDone: false)
        .where((t) => !t.isDone)
        .toList();
    return [
      _TaskSliver(tasks: tasks, listId: id),
      SliverToBoxAdapter(
        child: DropToSection(
          listId: id,
          child: _InlineAdd(
            listId: id,
            hint: shopping ? 'Add an item' : 'Add a task',
          ),
        ),
      ),
      if (shopping && open.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final list = ShoppingList.of(store);
                  for (final t in open) {
                    await list.add(t.title);
                  }
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        'Added ${open.length} to your Shopping list',
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.shopping_basket_outlined),
                label: Text('Add ${open.length} to Shopping list'),
              ),
            ),
          ),
        ),
    ];
  }
}

IconData blockIcon(BlockKind k) => switch (k) {
  BlockKind.tasks => Icons.checklist_rounded,
  BlockKind.shopping => Icons.shopping_basket_outlined,
  BlockKind.notes => Icons.sticky_note_2_outlined,
  BlockKind.files => Icons.folder_open_rounded,
  BlockKind.research => Icons.travel_explore_rounded,
  BlockKind.budget => Icons.savings_outlined,
  BlockKind.log => Icons.timeline_rounded,
  BlockKind.ideas => Icons.lightbulb_outline_rounded,
  BlockKind.contacts => Icons.contacts_outlined,
  BlockKind.specs => Icons.straighten_rounded,
  BlockKind.supplies => Icons.inventory_2_outlined,
};

/// A section's name: the list's own name, else its kind.
String blockTitle(TaskStore store, ProjectBlock block) =>
    store.index.list(block.sectionId)?.name ??
    switch (block.kind) {
      BlockKind.tasks => 'Tasks',
      BlockKind.shopping => 'Shopping',
      BlockKind.specs => 'Specs',
      BlockKind.supplies => supplyTitle(block),
      final k => blockKindLabel(k),
    };

/// How many entries a section has (open ones for tasks and research).
int blockCount(TaskStore store, int projectId, ProjectBlock block) {
  final x = ProjectExtras(store, projectId);
  return switch (block.kind) {
    BlockKind.tasks ||
    BlockKind.shopping => store.index.openCount(block.sectionId ?? projectId),
    BlockKind.notes => store.notesFor(projectId).length,
    BlockKind.files => store.filesFor(projectId).length,
    BlockKind.research => x.research.where((r) => !r.done).length,
    BlockKind.budget => x.expenses.length,
    BlockKind.log => x.log.length,
    BlockKind.ideas ||
    BlockKind.contacts ||
    BlockKind.specs => x.entries(block.kind.name).length,
    BlockKind.supplies =>
      ShoppingList.of(store)
          .supplies(projectId, block.role ?? SupplyRole.materials)
          .where((i) => !i.done)
          .length,
  };
}

/// The sections [projectId] shows, in order.
/// The header, in the page's theme if it has one (build 237).
Widget _themed(PageTheme? theme, Widget child) => theme == null
    ? child
    : ThemedHeader(theme: theme, onPage: true, child: child);

List<ProjectBlock> blocksOf(TaskStore store, int projectId) => resolveBlocks(
  parseBlocks(store.pref('blocks.$projectId')),
  sectionIds: [for (final s in store.index.sectionsOf(projectId)) s.id],
  hasLooseTasks: store.index
      .tasksInList(projectId, store.now, showDone: true)
      .isNotEmpty,
);

class _BlockHeader extends StatelessWidget {
  const _BlockHeader({
    required this.block,
    required this.project,
    required this.first,
    required this.last,
    required this.onToggle,
    required this.onMenu,
  });

  final ProjectBlock block;
  final TaskList project;
  final bool first;
  final bool last;
  final VoidCallback onToggle;
  final ValueChanged<String> onMenu;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final color = Color(project.color);
    final section = store.index.list(block.sectionId);
    final title = section?.name ?? blockTitle(store, block);
    final count = blockCount(store, project.id, block);
    final block_ = block;
    return DropToSection(
      listId: block_.backedBySection ? block_.sectionId! : project.id,
      child: InkWell(
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 4, 2),
          child: Row(
            children: [
              BubbleIcon(icon: blockIcon(block.kind), color: color, size: 32),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  title,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (count > 0)
                Text(
                  '$count',
                  style: text.titleSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              AnimatedRotation(
                turns: block.collapsed ? -0.25 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              // A drag bar: opens Rearrange (dragging only works there,
              // by the bar, so nothing moves by accident).
              IconButton(
                key: ValueKey('arrange-${block.key}'),
                tooltip: 'Rearrange sections',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.drag_handle_rounded,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                onPressed: () => onMenu('arrange'),
              ),
              PopupMenuButton<String>(
                tooltip: '$title options',
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: scheme.onSurfaceVariant,
                ),
                onSelected: onMenu,
                itemBuilder: (_) => [
                  if (section != null || block.kind == BlockKind.supplies)
                    const PopupMenuItem(value: 'rename', child: Text('Rename')),
                  const PopupMenuItem(
                    value: 'arrange',
                    child: Text('Rearrange sections'),
                  ),
                  if (!first)
                    const PopupMenuItem(value: 'up', child: Text('Move up')),
                  if (!last)
                    const PopupMenuItem(
                      value: 'down',
                      child: Text('Move down'),
                    ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(switch (block.kind) {
                      BlockKind.notes => 'Hide notes',
                      BlockKind.files => 'Hide files',
                      BlockKind.research => 'Hide research',
                      BlockKind.budget => 'Hide budget',
                      BlockKind.log => 'Hide progress log',
                      BlockKind.ideas => 'Hide ideas',
                      BlockKind.contacts => 'Hide contacts',
                      BlockKind.specs => 'Hide specs',
                      BlockKind.supplies => 'Hide ${title.toLowerCase()}',
                      _ when section != null => 'Delete list',
                      _ => 'Delete these tasks',
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rearrange a project's sections: drag a row by its bar (≡) only, so a
/// scroll or tap never moves anything. Saved as you drop.
Future<void> showArrangeSections(BuildContext context, int projectId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ArrangeSheet(projectId: projectId),
    );

class _ArrangeSheet extends StatelessWidget {
  const _ArrangeSheet({required this.projectId});
  final int projectId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final blocks = blocksOf(store, projectId);
    final color = Color(store.index.list(projectId)?.color ?? 0xFF5C9468);
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'Rearrange sections',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Hold the ⋮⋮ bar a moment, then drag.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                itemCount: blocks.length,
                proxyDecorator: (child, _, a) => AnimatedBuilder(
                  animation: a,
                  builder: (_, c) => Transform.scale(
                    scale: 1 + 0.03 * Curves.easeOut.transform(a.value),
                    child: Material(
                      elevation: 6 * a.value,
                      borderRadius: BorderRadius.circular(16),
                      child: c,
                    ),
                  ),
                  child: child,
                ),
                onReorderItem: (from, to) {
                  final l = [...blocks];
                  l.insert(to, l.removeAt(from));
                  HapticFeedback.selectionClick();
                  store.setPref('blocks.$projectId', encodeBlocks(l));
                },
                itemBuilder: (context, i) {
                  final b = blocks[i];
                  final section = store.index.list(b.sectionId);
                  return Card(
                    key: ValueKey('arrange-row-${b.key}'),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: BubbleIcon(
                        icon: blockIcon(b.kind),
                        color: color,
                        size: 30,
                      ),
                      title: Text(section?.name ?? blockTitle(store, b)),
                      trailing: DragBar(
                        key: ValueKey('arrange-bar-${b.key}'),
                        index: i,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Move to another area": the areas (top-level folders), or none.
Future<void> moveToArea(BuildContext context, TaskList project) async {
  final store = StoreScope.read(context);
  final areas = [
    for (final l in store.index.subLists(null))
      if (l.isFolder && !l.archived) l,
  ];
  final picked = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final a in areas)
            ListTile(
              leading: Icon(Icons.circle, color: Color(a.color), size: 16),
              title: Text(a.name),
              trailing: a.id == project.parentId
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, a.id),
            ),
          ListTile(
            leading: const Icon(Icons.remove_circle_outline_rounded),
            title: const Text('No hobby'),
            onTap: () => Navigator.pop(context, -1),
          ),
        ],
      ),
    ),
  );
  if (picked == null) return;
  await store.updateList(
    picked == -1
        ? project.copyWith(parentId: null)
        : project.copyWith(parentId: picked),
  );
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({
    required this.done,
    required this.total,
    required this.color,
    this.logo,
    this.icon,
  });

  static const size = 56.0;
  final String? logo;
  final IconData? icon;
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
          ProjectLogo(
            path: logo,
            size: size * 0.62,
            fallback: Icon(
              icon ?? Icons.rocket_launch_outlined,
              size: size * 0.4,
              color: icon == null ? scheme.onSurfaceVariant : color,
            ),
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

class _TaskSliver extends StatelessWidget {
  const _TaskSliver({required this.tasks, required this.listId});
  final List<TaskItem> tasks;

  /// The section (or the project, for tasks outside sections).
  final int listId;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    sliver: SliverList.separated(
      itemCount: tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) => DropToSection(
        listId: listId,
        child: TaskTile(
          key: ValueKey(tasks[i].id),
          task: tasks[i],
          showList: false,
          draggable: true,
        ),
      ),
    ),
  );
}

/// Somewhere a dragged task can land: it moves into [listId] (with its
/// subtasks). Glows while a task from elsewhere hovers over it.
class DropToSection extends StatelessWidget {
  const DropToSection({super.key, required this.listId, required this.child});

  final int listId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) =>
          store.index.task(d.data)?.listId != listId,
      onAcceptWithDetails: (d) async {
        final t = store.index.task(d.data);
        if (t == null) return;
        HapticFeedback.mediumImpact();
        await store.updateTask(t.copyWith(listId: listId));
      },
      builder: (context, hovering, _) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            width: 2,
            color: hovering.isEmpty ? Colors.transparent : scheme.primary,
          ),
          color: hovering.isEmpty
              ? Colors.transparent
              : scheme.primary.withValues(alpha: 0.08),
        ),
        child: child,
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

class _NotesSliver extends StatelessWidget {
  const _NotesSliver({required this.notes, required this.onNew});

  final List<ProjectNote> notes;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final now = StoreScope.of(context).now;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      sliver: SliverList.list(
        children: [
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BubbleCard(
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
                        if ((n.locked ? '🔒 Locked' : n.body.trim())
                            case final preview when preview.isNotEmpty) ...[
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
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onNew,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('New note'),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ files

class _FilesSliver extends StatelessWidget {
  const _FilesSliver({
    required this.files,
    required this.vault,
    required this.busy,
    required this.onAttach,
  });

  final List<Attachment> files;
  final FileVault vault;
  final bool busy;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      sliver: SliverList.list(
        children: [
          for (final f in files)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FileTile(
                file: f,
                vault: vault,
                onTask: f.taskId == null
                    ? null
                    : store.index.task(f.taskId!)?.title,
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: busy ? null : onAttach,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(Icons.attach_file_rounded),
              label: const Text('Attach files'),
            ),
          ),
        ],
      ),
    );
  }
}

/// A one-field dialog for a name.
Future<String?> _askName(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = 'e.g. Tests to run',
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, initial: initial, hint: hint),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.hint,
  });

  final String title;
  final String initial;
  final String hint;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(hintText: widget.hint),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Save'),
      ),
    ],
  );
}

/// Turns [kind] on in the project (if it isn't shown yet), so what was
/// just added from outside shows up there.
Future<void> ensureBlock(TaskStore store, int listId, BlockKind kind) async {
  final key = 'blocks.$listId';
  final blocks = blocksOf(store, listId);
  if (blocks.any((b) => b.kind == kind)) return;
  await store.setPref(key, encodeBlocks([...blocks, ProjectBlock(kind)]));
}

/// Today's project card +: add anything to [project], in bubbles.
Future<void> addToProject(BuildContext context, TaskList project) {
  final store = StoreScope.read(context);
  final id = project.id;
  return showAddMenu(
    context,
    title: 'Add to ${project.name}',
    choices: [
      AddChoice(
        Icons.check_circle_outline_rounded,
        'Task',
        const Color(0xFF4A7FC1),
        (c) => newTask(c, listId: id, someday: true),
      ),
      AddChoice(Icons.sticky_note_2_outlined, 'Note', const Color(0xFFD9962B), (
        c,
      ) async {
        final nav = Navigator.of(c);
        await ensureBlock(store, id, BlockKind.notes);
        final n = await store.addNote(id);
        nav.push(NoteEditorScreen.route(n.id, isNew: true));
      }),
      AddChoice(
        Icons.travel_explore_rounded,
        'Research',
        const Color(0xFF2F8FBF),
        (c) async {
          await ensureBlock(store, id, BlockKind.research);
          if (c.mounted) await addResearchTo(c, id);
        },
      ),
      AddChoice(
        Icons.lightbulb_outline_rounded,
        'Idea',
        const Color(0xFFE0A526),
        (c) async {
          await ensureBlock(store, id, BlockKind.ideas);
          if (c.mounted) await addEntryTo(c, id, 'ideas');
        },
      ),
      AddChoice(Icons.contacts_outlined, 'Contact', const Color(0xFFC0607A), (
        c,
      ) async {
        await ensureBlock(store, id, BlockKind.contacts);
        if (c.mounted) await addEntryTo(c, id, 'contacts');
      }),
      AddChoice(Icons.straighten_rounded, 'Spec', const Color(0xFF5E7C8C), (
        c,
      ) async {
        await ensureBlock(store, id, BlockKind.specs);
        if (c.mounted) await addEntryTo(c, id, 'specs');
      }),
      AddChoice(Icons.savings_outlined, 'Cost', const Color(0xFF3F9A5B), (
        c,
      ) async {
        await ensureBlock(store, id, BlockKind.budget);
        if (c.mounted) await addExpenseTo(c, id);
      }),
      AddChoice(Icons.timeline_rounded, 'Update', const Color(0xFF8A6BBE), (
        c,
      ) async {
        await ensureBlock(store, id, BlockKind.log);
        if (c.mounted) await addLogTo(c, id);
      }),
      AddChoice(
        Icons.open_in_new_rounded,
        'Open project',
        Color(project.color),
        (c) => Navigator.of(c).push(ProjectScreen.route(id)),
      ),
    ],
  );
}

/// On a project inside a hobby with its own page: a link to that page
/// (build 261), e.g. "🎮 Gaming · devices, Emulation and Modern".
class _PanelLink extends StatelessWidget {
  const _PanelLink({required this.home});
  final int home;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final l = store.index.list(home);
    if (l == null) return const SizedBox.shrink();
    final what = switch (pageThemeOf(store, home)?.motif) {
      PageMotif.pixels => '🎮 devices, Retro and Modern',
      PageMotif.clay ||
      PageMotif.wheel => '🧸 pieces, bake timer and clay stash',
      PageMotif.printer => '🖨️ prints, filament and printer',
      PageMotif.terrarium => '🌿 terrariums and houseplants',
      _ => '',
    };
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: Color(l.color).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          key: ValueKey('panel-link-$home'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            '${l.name} page',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(what),
          trailing: Icon(
            Icons.arrow_forward_ios_rounded,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          onTap: () => Navigator.of(context).push(ProjectScreen.route(home)),
        ),
      ),
    );
  }
}
