import 'package:material_ui/material_ui.dart';

import '../vault/vault_screen.dart';

import '../../data/plants.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../../platform/parcel_tracker.dart';
import '../app_nav.dart';
import '../calendar/calendar_screen.dart';
import '../focus/focus_screen.dart';
import '../food/food_journal_screen.dart';
import '../food/food_style.dart';
import '../habits/edit_habit_screen.dart';
import '../habits/habits_screen.dart';
import '../home/home_screen.dart' show newProject;
import '../lists/list_detail_screen.dart';
import '../money/money_screen.dart';
import '../notes/notes_screen.dart';
import '../plants/plants_screen.dart';
import '../projects/project_screen.dart';
import '../search/search_screen.dart';
import '../settings/test_run_screen.dart';
import '../store_scope.dart';
import '../tools/packages_screen.dart';
import '../tools/shopping_screen.dart';
import '../widgets/add_menu.dart' show addForView;
import '../widgets/bouncy.dart';
import '../widgets/bubble_card.dart';
import 'all_tasks_screen.dart';
import 'home_tools.dart';
import 'all_projects_screen.dart';

/// One tool on the Tools page.
class ToolDef {
  const ToolDef(this.id, this.label, this.icon, this.color, this.open);
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final void Function(BuildContext) open;
}

/// A tab page (Calendar, Notes, Habits) opened from Tools: back button
/// on top and its own + for adding what it shows.
class ToolPage extends StatelessWidget {
  const ToolPage({
    super.key,
    required this.title,
    required this.child,
    this.onAdd,
  });
  final String title;
  final Widget child;
  final void Function(BuildContext)? onAdd;

  static Route<void> route(
    String title,
    Widget child, {
    void Function(BuildContext)? onAdd,
  }) => MaterialPageRoute(
    builder: (_) => ToolPage(title: title, onAdd: onAdd, child: child),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 44,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    extendBodyBehindAppBar: false,
    floatingActionButton: onAdd == null
        ? null
        : Builder(
            builder: (c) => FloatingActionButton(
              key: ValueKey('tool-add-$title'),
              onPressed: () => onAdd!(c),
              child: const Icon(Icons.add_rounded),
            ),
          ),
    body: MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: child,
    ),
  );
}

/// The day the Calendar tool opens on (widgets and links set it).
final calendarDay = ValueNotifier<DateTime>(DateTime.now());

void openCalendar(BuildContext context, {DateTime? day}) {
  if (day != null) calendarDay.value = day;
  Navigator.of(context).push(
    ToolPage.route(
      'Calendar',
      CalendarScreen(selected: calendarDay),
      onAdd: (c) => addForView(c, 1, day: calendarDay.value),
    ),
  );
}

void openHabits(BuildContext context) => Navigator.of(context).push(
  ToolPage.route(
    'Habits',
    const HabitsScreen(),
    onAdd: (c) => Navigator.of(c).push(EditHabitScreen.route()),
  ),
);

void openNotes(BuildContext context) =>
    Navigator.of(context)
        .push(ToolPage.route('Notes', const NotesScreen(), onAdd: newNote));

/// Every tool, in the Tools page's order.
final List<ToolDef> allTools = [
  ToolDef(
    'tasks',
    'Tasks',
    Icons.check_circle_outline_rounded,
    const Color(0xFF4A7BB7),
    (c) => Navigator.of(c).push(AllTasksScreen.route()),
  ),
  ToolDef(
    'calendar',
    'Calendar',
    Icons.calendar_month_rounded,
    const Color(0xFFE0734F),
    (c) => openCalendar(c),
  ),
  ToolDef(
    'notes',
    'Notes',
    Icons.sticky_note_2_rounded,
    const Color(0xFFC98A2E),
    openNotes,
  ),
  ToolDef(
    'habits',
    'Habits & goals',
    Icons.eco_rounded,
    const Color(0xFF2E8B6E),
    openHabits,
  ),
  ToolDef(
    'projects',
    'Projects',
    Icons.work_rounded,
    const Color(0xFF5C9468),
    (c) => Navigator.of(c).push(AllProjectsScreen.route()),
  ),
  ToolDef(
    'shopping',
    'Shopping',
    Icons.shopping_basket_rounded,
    const Color(0xFF0071DC),
    (c) => Navigator.of(c).push(ShoppingScreen.route()),
  ),
  ToolDef(
    'packages',
    'Packages',
    Icons.local_shipping_rounded,
    const Color(0xFF8A6BBE),
    (c) => Navigator.of(c).push(PackagesScreen.route()),
  ),
  ToolDef(
    'money',
    'Money',
    Icons.account_balance_wallet_rounded,
    moneyGreen,
    MoneyScreen.open,
  ),
  ToolDef(
    'vault',
    'Vault',
    Icons.lock_rounded,
    const Color(0xFF2F6BFF),
    VaultScreen.open,
  ),
  ToolDef(
    'food',
    'Food journal',
    Icons.restaurant_rounded,
    foodColor,
    (c) => Navigator.of(c).push(FoodJournalScreen.route()),
  ),
  ToolDef(
    'plants',
    'Plants',
    Icons.local_florist_rounded,
    const Color(0xFF4CAF50),
    (c) => Navigator.of(c).push(PlantsScreen.route()),
  ),
  ToolDef(
    'focus',
    'Focus timer',
    Icons.timer_rounded,
    const Color(0xFF5B6CC9),
    (c) => Navigator.of(c).push(FocusScreen.route()),
  ),
  ToolDef(
    'testrun',
    'Test Run',
    Icons.fact_check_rounded,
    const Color(0xFFCC8A2E),
    (c) => Navigator.of(c).push(TestRunScreen.route()),
  ),
  ToolDef(
    'search',
    'Search',
    Icons.search_rounded,
    const Color(0xFF607D8B),
    (c) => Navigator.of(c).push(SearchScreen.route()),
  ),
];

ToolDef? toolById(String id) => allTools.where((t) => t.id == id).firstOrNull;

/// A small live number on a tool's tile ("3 to buy").
String? toolBadge(TaskStore store, String id) {
  final now = store.now;
  switch (id) {
    case 'tasks':
      final today = DateTime(now.year, now.month, now.day + 1);
      final n = store.index.tasks
          .where(
            (t) =>
                !t.isDone &&
                t.parentId == null &&
                t.due != null &&
                t.due!.isBefore(today),
          )
          .length;
      return n == 0 ? null : '$n today';
    case 'shopping':
      final n = ShoppingList.of(store).left;
      return n == 0 ? null : '$n to buy';
    case 'packages':
      final n = ParcelTracker.of(store).active.length;
      return n == 0 ? null : '$n coming';
    case 'plants':
      final n = PlantStore.of(store).thirsty;
      return n == 0 ? null : '$n thirsty';
    case 'projects':
      final n = store.index.lists
          .where((l) => l.isProject && !l.archived)
          .length;
      return n == 0 ? null : '$n';
  }
  return null;
}

// ------------------------------------------------------------ shortcuts

/// A shortcut: `tool:<id>`, `project:<listId>` or `list:<listId>`.
class Shortcut {
  const Shortcut(this.key, this.label, this.icon, this.color);
  final String key;
  final String label;
  final IconData icon;
  final Color color;

  void open(BuildContext context) => openShortcut(context, key);
}

Shortcut? shortcutOf(TaskStore store, String key) {
  final i = key.indexOf(':');
  if (i < 0) return null;
  final kind = key.substring(0, i), arg = key.substring(i + 1);
  switch (kind) {
    case 'tool':
      final t = toolById(arg);
      return t == null ? null : Shortcut(key, t.label, t.icon, t.color);
    case 'project':
    case 'list':
      final l = store.index.list(int.tryParse(arg));
      if (l == null || l.archived) return null;
      return Shortcut(
        key,
        l.name,
        l.isProject ? Icons.work_rounded : Icons.list_rounded,
        Color(l.color),
      );
  }
  return null;
}

void openShortcut(BuildContext context, String key) {
  final i = key.indexOf(':');
  if (i < 0) return;
  final kind = key.substring(0, i), arg = key.substring(i + 1);
  final nav = Navigator.of(context);
  switch (kind) {
    case 'tool':
      toolById(arg)?.open(context);
    case 'project':
      final id = int.tryParse(arg);
      if (id != null) nav.push(ProjectScreen.route(id));
    case 'list':
      final id = int.tryParse(arg);
      if (id != null) nav.push(ListDetailScreen.route(id));
  }
}

/// Your shortcuts (pref `shortcuts`, comma-separated keys).
List<String> shortcutKeys(TaskStore store) => (store.pref('shortcuts') ?? '')
    .split(',')
    .where((s) => s.contains(':'))
    .toList();

Future<void> setShortcutKeys(TaskStore store, List<String> keys) =>
    store.setPref('shortcuts', keys.join(','));

/// The bar's own slot (pref `bar_slot`), Calendar unless you change it.
String barSlot(TaskStore store) {
  final k = store.pref('bar_slot') ?? '';
  return shortcutOf(store, k) == null ? 'tool:calendar' : k;
}

/// Pick a tool, project or list. Null = cancelled.
Future<String?> pickShortcut(
  BuildContext context, {
  String title = 'Add a shortcut',
}) {
  final store = StoreScope.read(context);
  final lists = store.index.lists
      .where((l) => !l.archived && !l.isSection && !l.isFolder)
      .toList();
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(title, style: Theme.of(c).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text('Tools', style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in allTools)
                  ActionChip(
                    key: ValueKey('pick-tool:${t.id}'),
                    shape: const StadiumBorder(),
                    avatar: Icon(t.icon, size: 18, color: t.color),
                    label: Text(t.label),
                    onPressed: () => Navigator.pop(c, 'tool:${t.id}'),
                  ),
              ],
            ),
            if (lists.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Projects and lists',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final l in lists)
                ListTile(
                  key: ValueKey(
                    'pick-${l.isProject ? 'project' : 'list'}:${l.id}',
                  ),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    l.isProject ? Icons.work_rounded : Icons.list_rounded,
                    color: Color(l.color),
                  ),
                  title: Text(l.name),
                  onTap: () => Navigator.pop(
                    c,
                    '${l.isProject ? 'project' : 'list'}:${l.id}',
                  ),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------ the page

/// The Tools tab: your shortcuts, then every tool. Hold a tool to pin it
/// or put it on the bar.
class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final keys = shortcutKeys(store);
    final shortcuts = [for (final k in keys) ?shortcutOf(store, k)];
    return ListenableBuilder(
      listenable: Listenable.merge([
        ShoppingList.of(store),
        ParcelTracker.of(store),
        PlantStore.of(store),
      ]),
      builder: (context, _) => CustomScrollView(
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(child: Text('Tools', style: text.headlineMedium)),
                    IconButton(
                      tooltip: 'Search everything',
                      onPressed: () =>
                          Navigator.of(context).push(SearchScreen.route()),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Shortcuts', style: text.titleMedium),
                      const Spacer(),
                      TextButton.icon(
                        key: const ValueKey('shortcut-add'),
                        onPressed: () async {
                          final k = await pickShortcut(context);
                          if (k == null || keys.contains(k)) return;
                          await setShortcutKeys(store, [...keys, k]);
                        },
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  if (shortcuts.isEmpty)
                    Text(
                      'Pin tools, projects or lists here: tap Add, or hold a '
                      'tool below.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in shortcuts)
                          Bouncy(
                            child: InputChip(
                              key: ValueKey('shortcut-${s.key}'),
                              shape: const StadiumBorder(),
                              avatar: Icon(s.icon, color: s.color, size: 18),
                              label: Text(s.label),
                              backgroundColor: s.color.withValues(alpha: 0.10),
                              side: BorderSide(
                                color: s.color.withValues(alpha: 0.35),
                              ),
                              onPressed: () => s.open(context),
                              onDeleted: () => setShortcutKeys(store, [
                                for (final k in keys)
                                  if (k != s.key) k,
                              ]),
                              deleteButtonTooltipMessage: 'Remove shortcut',
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 18),
                  Text('All tools', style: text.titleMedium),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            sliver: SliverGrid.count(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.88,
              children: [
                for (final (i, t) in allTools.indexed)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 280 + 30 * i),
                    curve: Curves.easeOutBack,
                    builder: (_, v, child) => Transform.scale(
                      scale: 0.85 + 0.15 * v,
                      child: Opacity(opacity: v.clamp(0, 1), child: child),
                    ),
                    child: _ToolTile(
                      tool: t,
                      badge: toolBadge(store, t.id),
                      onHold: () => _toolMenu(context, t),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toolMenu(BuildContext context, ToolDef t) async {
    final store = StoreScope.read(context);
    final keys = shortcutKeys(store);
    final pinned = keys.contains('tool:${t.id}');
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(t.icon, color: t.color),
              title: Text(t.label, style: Theme.of(c).textTheme.titleMedium),
            ),
            ListTile(
              key: const ValueKey('tool-pin'),
              leading: Icon(
                pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              ),
              title: Text(
                pinned ? 'Remove from shortcuts' : 'Add to shortcuts',
              ),
              onTap: () => Navigator.pop(c, 'pin'),
            ),
            HomeShowPicker(id: t.id),
            ListTile(
              key: const ValueKey('tool-bar'),
              leading: const Icon(Icons.space_bar_rounded),
              title: const Text('Put on the bar'),
              subtitle: const Text('Replaces the bar’s shortcut button'),
              onTap: () => Navigator.pop(c, 'bar'),
            ),
          ],
        ),
      ),
    );
    if (v == 'pin') {
      await setShortcutKeys(
        store,
        pinned
            ? [
                for (final k in keys)
                  if (k != 'tool:${t.id}') k,
              ]
            : [...keys, 'tool:${t.id}'],
      );
    } else if (v == 'bar') {
      await store.setPref('bar_slot', 'tool:${t.id}');
    }
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.tool,
    required this.badge,
    required this.onHold,
  });
  final ToolDef tool;
  final String? badge;
  final VoidCallback onHold;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Bouncy(
      child: BubbleCard(
        tint: tool.color,
        strength: 0.7,
        child: InkWell(
          key: ValueKey('tool-${tool.id}'),
          borderRadius: BorderRadius.circular(22),
          onTap: () => tool.open(context),
          onLongPress: onHold,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 96,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tool.color.withValues(alpha: 0.16),
                      ),
                      child: Icon(tool.icon, color: tool.color, size: 26),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tool.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    if (badge != null)
                      Text(
                        badge!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the Projects page's "new project" (for the + menu).
Future<void> addProject(BuildContext context) => newProject(context);

/// Asks the shell to show a tab (0 Home, 1 Tools, 2 Settings).
void showRootTab(int i) {
  rootTabRequest.value = null;
  rootTabRequest.value = i;
}
