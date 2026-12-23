import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/habits.dart';
import '../habits/habit_detail_screen.dart';
import '../lists/list_detail_screen.dart';
import '../projects/project_screen.dart';
import '../habits/habit_style.dart';
import '../habits/habit_widgets.dart';
import '../notes/note_editor_screen.dart';
import '../../data/task_store.dart';
import '../plants/plants_screen.dart';
import '../store_scope.dart';
import '../tools/packages_screen.dart';
import '../tools/shopping_screen.dart';
import '../widgets/color_picker.dart';
import '../widgets/task_tile.dart';
import 'tag_text.dart';
import '../widgets/keep_place.dart';
import '../settings/test_run_link.dart';

/// Every #tag in use, with how many things have it.
class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const TagsScreen());

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final tags = store.tags;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text('Tags', style: text.titleLarge)),
      body: tags.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tag_rounded, size: 48, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text('No tags yet', style: text.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      'Type # and a word in a task, note, habit or log, '
                      'like #gym or #work. It becomes a tag you can tap.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                  child: Text(
                    'Type # and a word anywhere to make a tag. Tap one to see '
                    'everything with it.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (t, n) in tags) TagChip(tag: t, count: n),
                  ],
                ),
                TestRunLink(page: 'Tags'),
              ],
            ),
    );
  }
}

/// Everything tagged #[tag]: tasks, habits, habit logs, notes.
class TagScreen extends StatelessWidget with PlaceId {
  @override
  String get placeId => 'tag.$tag';

  const TagScreen({super.key, required this.tag});

  final String tag;

  static Route<void> route(String tag) =>
      MaterialPageRoute(builder: (_) => TagScreen(tag: tag.toLowerCase()));

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final hits = store.tagged(tag);
    final color = Color(store.tagColor(tag));
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    Widget section(String title, int n) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text('${title.toUpperCase()}  $n', style: text.titleSmall),
    );

    final open = hits.tasks.where((t) => !t.isDone).toList();
    final done = hits.tasks.where((t) => t.isDone).toList();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              '#',
              style: text.titleLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 2),
            Flexible(child: Text(tag, style: text.titleLarge)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Tag color',
            icon: Icon(Icons.palette_outlined, color: color),
            onPressed: () => _pickColor(context),
          ),
        ],
      ),
      body: hits.isEmpty
          ? Center(
              child: Text(
                'Nothing has #$tag any more.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: [
                if (hits.lists.isNotEmpty) ...[
                  section('Projects and lists', hits.lists.length),
                  Card(
                    child: Column(
                      children: [
                        for (final l in hits.lists)
                          ListTile(
                            leading: Icon(
                              l.isProject
                                  ? Icons.rocket_launch_outlined
                                  : Icons.checklist_rounded,
                              color: Color(l.color),
                            ),
                            title: Text(l.name),
                            onTap: () => Navigator.of(context).push(
                              l.isProject
                                  ? ProjectScreen.route(l.id)
                                  : ListDetailScreen.route(l.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (hits.habits.isNotEmpty) ...[
                  section('Habits', hits.habits.length),
                  Wrap(
                    spacing: 6,
                    runSpacing: 10,
                    children: [
                      for (final h in hits.habits)
                        HabitButton(habit: h, day: dayOf(store.now)),
                    ],
                  ),
                ],
                if (open.isNotEmpty) ...[
                  section('Tasks', open.length),
                  for (final t in open)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TaskTile(task: t),
                    ),
                ],
                if (hits.entries.isNotEmpty) ...[
                  section('Habit logs', hits.entries.length),
                  Card(
                    child: Column(
                      children: [
                        for (final e in hits.entries.take(50))
                          if (store.habits.habit(e.habitId) case final Habit h)
                            ListTile(
                              leading: Icon(
                                habitIcon(h),
                                color: Color(h.color),
                              ),
                              title: TagText(e.note),
                              subtitle: Text(
                                '${h.name} · ${headerDate(e.at)}'
                                '${entrySummary(h, e).isEmpty ? '' : ' · ${entrySummary(h, e)}'}',
                              ),
                              onTap: () =>
                                  Navigator.of(context)
                                      .push(HabitDetailScreen.route(h.id)),
                            ),
                      ],
                    ),
                  ),
                ],
                if (hits.notes.isNotEmpty) ...[
                  section('Notes', hits.notes.length),
                  Card(
                    child: Column(
                      children: [
                        for (final n in hits.notes)
                          ListTile(
                            leading: Icon(
                              Icons.sticky_note_2_outlined,
                              color: scheme.primary,
                            ),
                            title: TagText(
                              n.title.isEmpty ? 'Untitled note' : n.title,
                            ),
                            subtitle: n.body.isEmpty
                                ? null
                                : n.locked
                                ? const Text('Locked')
                                : TagText(
                                    n.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                            onTap: () =>
                                Navigator.of(context)
                                    .push(NoteEditorScreen.route(n.id)),
                          ),
                      ],
                    ),
                  ),
                ],
                if (hits.tools.isNotEmpty) ...[
                  section('Plants, shopping, packages', hits.tools.length),
                  Card(
                    child: Column(
                      children: [
                        for (final o in hits.tools)
                          ListTile(
                            leading: Icon(switch (o.kind) {
                              ToolKind.plant => Icons.local_florist_outlined,
                              ToolKind.shopping => Icons.shopping_cart_outlined,
                              ToolKind.package => Icons.local_shipping_outlined,
                            }, color: scheme.primary),
                            title: TagText(o.title),
                            subtitle: Text(o.kindLabel),
                            onTap: () => Navigator.of(context).push(
                              switch (o.kind) {
                                ToolKind.plant => PlantDetailScreen.route(o.id),
                                ToolKind.shopping => ShoppingScreen.route(),
                                ToolKind.package => PackagesScreen.route(),
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (done.isNotEmpty) ...[
                  section('Done', done.length),
                  for (final t in done)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TaskTile(task: t),
                    ),
                ],
                TestRunLink(page: 'Tags'),
              ],
            ),
    );
  }

  Future<void> _pickColor(BuildContext context) async {
    final store = StoreScope.read(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Color for #$tag',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            ColorPicker(
              color: store.tagColor(tag),
              onChanged: (c) {
                store.setTagColor(tag, c);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}
