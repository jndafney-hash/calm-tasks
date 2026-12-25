import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../core/parcels.dart';
import '../../data/money_store.dart';
import '../../data/nutrition_store.dart';
import '../../data/plants.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../platform/parcel_tracker.dart';
import '../habits/habit_widgets.dart' show firstWeekdayOf;
import '../store_scope.dart';
import '../widgets/bouncy.dart';
import '../money/money_screen.dart' show cash;
import '../widgets/bubble_card.dart';
import '../../data/vault_store.dart';
import 'tools_hub.dart';

/// How a tool shows on Home: a pill in the row, a card, or not at all.
enum HomeShow { pill, card, off }

/// Tools that were pills before build 179 stay pills.
const _pillsByDefault = {
  'focus',
  'shopping',
  'money',
  'packages',
  'food',
  'plants',
  'testrun',
};

/// Search has nothing to show on a card.
bool canBeCard(String id) => id != 'search';

HomeShow homeShowOf(TaskStore store, String id) {
  final v = store.pref('home.$id');
  return HomeShow.values.firstWhere(
    (s) => s.name == v,
    orElse: () => _pillsByDefault.contains(id) ? HomeShow.pill : HomeShow.off,
  );
}

Future<void> setHomeShow(TaskStore store, String id, HomeShow s) =>
    store.setPref('home.$id', s.name);

/// Pill / Card / Off, for a tool's hold menu.
class HomeShowPicker extends StatelessWidget {
  const HomeShowPicker({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final now = homeShowOf(store, id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          const Icon(Icons.home_outlined),
          const SizedBox(width: 16),
          const Expanded(child: Text('On Home')),
          SegmentedButton<HomeShow>(
            key: const ValueKey('home-show'),
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(
                value: HomeShow.pill,
                label: Text('Pill', key: ValueKey('home-show-pill')),
              ),
              if (canBeCard(id))
                const ButtonSegment(
                  value: HomeShow.card,
                  label: Text('Card', key: ValueKey('home-show-card')),
                ),
              const ButtonSegment(
                value: HomeShow.off,
                label: Text('Off', key: ValueKey('home-show-off')),
              ),
            ],
            selected: {now},
            onSelectionChanged: (s) => setHomeShow(store, id, s.first),
          ),
        ],
      ),
    );
  }
}

/// What a tool's Home card says: a headline and a few lines.
(String, List<String>) cardLines(
  BuildContext context,
  TaskStore store,
  String id,
) {
  final now = store.now;
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  switch (id) {
    case 'tasks':
      final due = store.index.tasks
          .where(
            (t) =>
                !t.isDone &&
                t.parentId == null &&
                t.due != null &&
                t.due!.isBefore(tomorrow),
          )
          .toList();
      return (
        due.isEmpty ? 'Nothing due today' : '${due.length} due today',
        [for (final t in due.take(3)) t.title],
      );
    case 'calendar':
      final next =
          store.index.tasks
              .where(
                (t) => !t.isDone && t.due != null && !t.due!.isBefore(today),
              )
              .toList()
            ..sort((a, b) => a.due!.compareTo(b.due!));
      String when(DateTime d) {
        final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
        return days == 0
            ? 'Today'
            : days == 1
            ? 'Tomorrow'
            : MaterialLocalizations.of(context).formatShortMonthDay(d);
      }
      return (
        next.isEmpty ? 'Nothing coming up' : 'Coming up',
        [for (final t in next.take(3)) '${when(t.due!)} · ${t.title}'],
      );
    case 'notes':
      final notes = [...store.allNotes]
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return (
        notes.isEmpty ? 'No notes yet' : '${notes.length} notes',
        [for (final n in notes.take(3)) n.title.isEmpty ? 'Untitled' : n.title],
      );
    case 'habits':
      final (done, due) = store.habits.dayProgress(
        today,
        firstWeekday: firstWeekdayOf(context),
      );
      return (due == 0 ? 'No habits due' : '$done of $due done today', []);
    case 'projects':
      final ps = store.index.lists
          .where((l) => l.isProject && !l.archived)
          .toList();
      return (
        ps.isEmpty ? 'No projects yet' : '${ps.length} projects',
        [
          for (final p in ps.take(3))
            '${p.name} · ${(store.index.summaryOf(p, now).progress * 100).round()}%',
        ],
      );
    case 'shopping':
      final left = ShoppingList.of(store).items.where((i) => !i.done).toList();
      return (
        left.isEmpty ? 'All bought' : '${left.length} to buy',
        [for (final i in left.take(3)) i.name],
      );
    case 'packages':
      final a = ParcelTracker.of(store).active;
      return (
        a.isEmpty ? 'Nothing on the way' : '${a.length} on the way',
        [for (final p in a.take(3)) '${p.title} · ${stageLabel(p.stage)}'],
      );
    case 'vault':
      // Build 332: never what's inside, not even how many.
      return (
        VaultStore.of(store).exists ? '🔒 Locked' : 'Set up your Vault',
        [],
      );
    case 'money':
      final m = MoneyStore.of(store);
      if (m.locked) return ('Locked', []);
      final s = monthSums(m.ledger, now.year, now.month);
      return ('${cash(s.spent)} spent this month', []);
    case 'food':
      final f = NutritionStore.of(store);
      final k = f.loaded ? f.totalsOn(now)['kcal'] ?? 0 : 0.0;
      return (k == 0 ? 'Nothing logged today' : '${k.round()} kcal today', []);
    case 'plants':
      final p = PlantStore.of(store);
      final thirsty = p.plants.where((x) => x.thirsty(now)).toList();
      return (
        p.plants.isEmpty
            ? 'No plants yet'
            : thirsty.isEmpty
            ? 'All watered'
            : '${thirsty.length} thirsty',
        [for (final x in thirsty.take(3)) x.name],
      );
    case 'focus':
      final m = store.focusOnDay(now);
      return (m == 0 ? 'Start a focus session' : '$m min focused today', []);
    case 'testrun':
      final r = TestRun.of(store);
      return ('${r.toTest.length} to test · ${r.unsent} ideas to send', []);
  }
  return ('', []);
}

/// Home cards for the tools you set to Card, in the Tools page's order.
class HomeToolCards extends StatelessWidget {
  const HomeToolCards({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final tools = [
      for (final t in allTools)
        if (canBeCard(t.id) && homeShowOf(store, t.id) == HomeShow.card) t,
    ];
    if (tools.isEmpty) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([
        ShoppingList.of(store),
        ParcelTracker.of(store),
        PlantStore.of(store),
        MoneyStore.of(store),
        NutritionStore.of(store),
      ]),
      builder: (context, _) => Column(
        children: [for (final t in tools) _ToolCard(tool: t, store: store)],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.store});
  final ToolDef tool;
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (head, lines) = cardLines(context, store, tool.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Bouncy(
        child: BubbleCard(
          tint: tool.color,
          child: InkWell(
            key: ValueKey('home-card-${tool.id}'),
            borderRadius: BorderRadius.circular(22),
            onTap: () => tool.open(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tool.color.withValues(alpha: 0.16),
                    ),
                    child: Icon(tool.icon, color: tool.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tool.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11.5,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w800,
                            color: tool.color,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          head,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        for (final l in lines)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '• $l',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
