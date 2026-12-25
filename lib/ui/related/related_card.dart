import 'package:material_ui/material_ui.dart';

import '../../core/notes.dart';
import '../../core/related.dart';
import '../../data/shopping_list.dart';
import '../notes/note_editor_screen.dart';
import '../tools/shopping_screen.dart';
import '../../data/task_store.dart';
import '../appointments/appointments.dart';
import '../hub/all_projects_screen.dart';
import '../hub/all_tasks_screen.dart';
import '../lists/list_detail_screen.dart';
import '../lists/lists_screen.dart';
import '../notes/notes_screen.dart';
import '../home/home_screen.dart';
import '../projects/project_screen.dart';
import '../store_scope.dart';
import '../task/task_detail_screen.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';

/// What an entry is, for the Related card.
enum RelatedKind {
  task('Task', Icons.check_circle_outline_rounded),
  appointment('Appointment', Icons.event_rounded),
  project('Project', Icons.rocket_launch_outlined),
  list('List', Icons.checklist_rounded),
  note('Note', Icons.sticky_note_2_outlined),
  shopping('To buy', Icons.shopping_basket_outlined);

  /// The kinds the card can make new, linked.
  static const makeable = [task, appointment, project];

  const RelatedKind(this.label, this.icon);
  final String label;
  final IconData icon;

  Color get color => switch (this) {
    RelatedKind.task => todayModeColor('tasks'),
    RelatedKind.appointment => appointmentColor,
    RelatedKind.project => todayModeColor('projects'),
    RelatedKind.list => const Color(0xFF5C7CFA),
    RelatedKind.note => const Color(0xFFE0A526),
    RelatedKind.shopping => const Color(0xFF0071DC),
  };
}

RelatedKind? kindOfRef(TaskStore store, String ref) {
  if (shopIdOf(ref) case final id?) {
    return ShoppingList.of(store).items.any((i) => i.id == id)
        ? RelatedKind.shopping
        : null;
  }
  switch (parseRef(ref)) {
    case ('note', final id):
      return store.note(id) == null ? null : RelatedKind.note;
    case ('task', final id):
      final t = store.index.task(id);
      if (t == null) return null;
      if (t.listId == appointmentListId(store)) return RelatedKind.appointment;
      return RelatedKind.task;
    case ('list', final id):
      final l = store.index.list(id);
      if (l == null) return null;
      return l.isProject ? RelatedKind.project : RelatedKind.list;
  }
  return null;
}

String titleOfRef(TaskStore store, String ref) {
  if (shopIdOf(ref) case final id?) {
    return ShoppingList.of(store).items
            .where((i) => i.id == id)
            .firstOrNull
            ?.name ??
        'Untitled';
  }
  final title = switch (parseRef(ref)) {
    ('note', final id) => store.note(id)?.displayTitle,
    ('task', final id) => store.index.task(id)?.title,
    ('list', final id) => store.index.list(id)?.name,
    _ => null,
  };
  return (title == null || title.trim().isEmpty) ? 'Untitled' : title.trim();
}

void openRef(BuildContext context, String ref) {
  final nav = Navigator.of(context);
  if (shopIdOf(ref) case final id?) {
    nav.push(ShoppingScreen.route());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = nav.context;
      if (c.mounted) showShopItem(c, id);
    });
    return;
  }
  switch (parseRef(ref)) {
    case ('note', final id):
      nav.push(NoteEditorScreen.route(id));
    case ('task', final id):
      nav.push(TaskDetailScreen.route(id));
    case ('list', final id):
      nav.push(ProjectScreen.route(id));
  }
}

/// At the bottom of a task, appointment or project: what's linked to it
/// (tap to open), and two buttons that make the other kinds, linked.
class RelatedCard extends StatelessWidget {
  const RelatedCard({super.key, required this.ref, this.counts = false});

  /// This entry (`task:12`, `list:4`).
  final String ref;

  /// Build 344 (Vibe Code page and app pages): a count per kind; tapping
  /// one opens just that kind.
  final bool counts;

  @override
  Widget build(BuildContext context) {
    if (counts) return RelatedCounts(ref: ref);
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final me = kindOfRef(store, ref);
    if (me == null) return const SizedBox.shrink();
    final related = store.relatedOf(ref);
    final day = switch (parseRef(ref)) {
      ('task', final id) => store.index.task(id)?.due,
      _ => null,
    };
    Future<void> add(RelatedKind k) => switch (k) {
      RelatedKind.task => newTask(
        context,
        relatedTo: ref,
        listId: me == RelatedKind.project ? parseRef(ref)!.$2 : null,
      ),
      RelatedKind.appointment => newTask(
        context,
        relatedTo: ref,
        appointment: true,
        day: day,
      ),
      RelatedKind.project => newProject(context, relatedTo: ref),
      _ => Future<void>.value(),
    };
    return BubbleCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.link_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Text('Related', style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            if (related.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Link anything (tasks, notes, things to buy…) or make '
                  'something new from here: they stay linked both ways.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (final r in related)
              if (kindOfRef(store, r) case final k?)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: k.color.withValues(alpha: 0.16),
                    child: Icon(k.icon, size: 18, color: k.color),
                  ),
                  title: Text(
                    titleOfRef(store, r),
                    style: const TextStyle(
                      decoration: TextDecoration.underline,
                    ),
                  ),
                  subtitle: Text(k.label),
                  onTap: () => openRef(context, r),
                  trailing: IconButton(
                    tooltip: 'Unlink',
                    icon: const Icon(Icons.link_off_rounded, size: 20),
                    onPressed: () => store.unlink(ref, r),
                  ),
                ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('related-link'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                final other = await pickRelated(context, except: ref);
                if (other != null) await store.link(ref, other);
              },
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Link something'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (i, k)
                    in RelatedKind.makeable.where((k) => k != me).indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: k.color.withValues(alpha: 0.16),
                        foregroundColor: k.color,
                        minimumSize: const Size.fromHeight(46),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => add(k),
                      icon: const Icon(Icons.add_rounded),
                      label: Text('Add ${k.label.toLowerCase()}'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The full place for a kind ("Open all Notes ›").
Route<void> allOfKind(TaskStore store, RelatedKind k) => switch (k) {
  RelatedKind.task => AllTasksScreen.route(),
  RelatedKind.appointment => ListDetailScreen.route(appointmentListId(store)),
  RelatedKind.project => AllProjectsScreen.route(),
  RelatedKind.list => ListsScreen.route(),
  RelatedKind.note => MaterialPageRoute(builder: (_) => const NotesScreen()),
  RelatedKind.shopping => ShoppingScreen.route(),
};

String _plural(RelatedKind k) => switch (k) {
  RelatedKind.shopping => 'To buy',
  _ => '${k.label}s',
};

/// Build 344: "Tasks 2 · Notes 1 · …" chips (zeros dimmed). Tap one and
/// only that kind opens: its items, "＋ (kind)" and "Open all (kind) ›";
/// tap again to close it.
class RelatedCounts extends StatefulWidget {
  const RelatedCounts({super.key, required this.ref});
  final String ref;

  @override
  State<RelatedCounts> createState() => _RelatedCountsState();
}

class _RelatedCountsState extends State<RelatedCounts> {
  RelatedKind? _open;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ref = widget.ref;
    final me = kindOfRef(store, ref);
    if (me == null) return const SizedBox.shrink();
    final byKind = <RelatedKind, List<String>>{
      for (final k in RelatedKind.values) k: [],
    };
    for (final r in store.relatedOf(ref)) {
      if (kindOfRef(store, r) case final k?) byKind[k]!.add(r);
    }
    final total = byKind.values.fold(0, (a, l) => a + l.length);
    final open = _open;
    Future<void> add(RelatedKind k) => switch (k) {
      RelatedKind.task => newTask(
        context,
        relatedTo: ref,
        listId: me == RelatedKind.project ? parseRef(ref)!.$2 : null,
      ),
      RelatedKind.appointment => newTask(
        context,
        relatedTo: ref,
        appointment: true,
      ),
      RelatedKind.project => newProject(context, relatedTo: ref),
      _ => Future<void>.value(),
    };
    return BubbleCard(
      child: Padding(
        key: ValueKey('related-counts-$ref'),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.link_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Text('Related', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                Text(
                  '$total linked',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in RelatedKind.values)
                  Opacity(
                    opacity: byKind[k]!.isEmpty && open != k ? 0.45 : 1,
                    child: FilterChip(
                      key: ValueKey('related-chip-${k.name}'),
                      shape: const StadiumBorder(),
                      showCheckmark: false,
                      selected: open == k,
                      selectedColor: k.color.withValues(alpha: 0.18),
                      avatar: Icon(k.icon, size: 16, color: k.color),
                      label: Text('${_plural(k)} ${byKind[k]!.length}'),
                      onSelected: (_) =>
                          setState(() => _open = open == k ? null : k),
                    ),
                  ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: open == null
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      key: ValueKey('related-open-${open.name}'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
                        if (byKind[open]!.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              'No ${_plural(open).toLowerCase()} linked yet.',
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        for (final r in byKind[open]!)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: CircleAvatar(
                              radius: 15,
                              backgroundColor: open.color.withValues(
                                alpha: 0.16,
                              ),
                              child: Icon(
                                open.icon,
                                size: 17,
                                color: open.color,
                              ),
                            ),
                            title: Text(titleOfRef(store, r)),
                            onTap: () => openRef(context, r),
                            trailing: IconButton(
                              tooltip: 'Unlink',
                              icon: const Icon(
                                Icons.link_off_rounded,
                                size: 20,
                              ),
                              onPressed: () => store.unlink(ref, r),
                            ),
                          ),
                        Row(
                          children: [
                            if (RelatedKind.makeable.contains(open) &&
                                open != me)
                              TextButton(
                                key: ValueKey('related-add-${open.name}'),
                                onPressed: () => add(open),
                                child: Text('＋ ${open.label}'),
                              ),
                            const Spacer(),
                            TextButton(
                              key: ValueKey('related-all-${open.name}'),
                              onPressed: () =>
                                  Navigator.of(context)
                                      .push(allOfKind(store, open)),
                              child: Text('Open all ${_plural(open)} ›'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              key: const ValueKey('related-link'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(42),
                shape: const StadiumBorder(),
              ),
              onPressed: () async {
                final other = await pickRelated(context, except: ref);
                if (other != null) await store.link(ref, other);
              },
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('Link something'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Search everything (tasks, appointments, projects, lists, notes, things
/// to buy) and pick one to link. Null = cancelled.
Future<String?> pickRelated(BuildContext context, {required String except}) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _RelatedPicker(except: except),
    );

class _RelatedPicker extends StatefulWidget {
  const _RelatedPicker({required this.except});
  final String except;

  @override
  State<_RelatedPicker> createState() => _RelatedPickerState();
}

class _RelatedPickerState extends State<_RelatedPicker> {
  final _q = TextEditingController();
  RelatedKind? _only;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<(String, RelatedKind, String)> _all(TaskStore store) {
    final appt = appointmentListId(store);
    final have = store.relatedOf(widget.except).toSet();
    final out = <(String, RelatedKind, String)>[
      for (final t in store.index.tasks)
        if (!t.isDone && t.parentId == null)
          (
            taskRef(t.id),
            t.listId == appt ? RelatedKind.appointment : RelatedKind.task,
            t.title,
          ),
      for (final l in store.index.lists)
        if (!l.archived && !l.isFolder && !l.isSection)
          (
            listRef(l.id),
            l.isProject ? RelatedKind.project : RelatedKind.list,
            l.name,
          ),
      for (final n in store.allNotes)
        if (!n.locked) (noteRef(n.id), RelatedKind.note, n.displayTitle),
      for (final i in ShoppingList.of(store).items)
        if (!i.done) (shopRef(i.id), RelatedKind.shopping, i.name),
    ];
    return [
      for (final e in out)
        if (e.$1 != widget.except && !have.contains(e.$1)) e,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final q = _q.text.trim().toLowerCase();
    final items = [
      for (final e in _all(store))
        if ((_only == null || e.$2 == _only) &&
            (q.isEmpty || e.$3.toLowerCase().contains(q)))
          e,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              key: const ValueKey('related-search'),
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Find a task, note, thing to buy…',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final k in [null, ...RelatedKind.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      key: ValueKey('related-kind-${k?.name ?? 'all'}'),
                      shape: const StadiumBorder(),
                      showCheckmark: false,
                      avatar: k == null
                          ? null
                          : Icon(k.icon, size: 16, color: k.color),
                      label: Text(k?.label ?? 'All'),
                      selected: _only == k,
                      onSelected: (_) => setState(() => _only = k),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('Nothing found'))
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final (ref, k, title) = items[i];
                      return ListTile(
                        key: ValueKey('related-pick-$ref'),
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: k.color.withValues(alpha: 0.16),
                          child: Icon(k.icon, size: 18, color: k.color),
                        ),
                        title: Text(
                          title.trim().isEmpty ? 'Untitled' : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(k.label),
                        onTap: () => Navigator.pop(context, ref),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
