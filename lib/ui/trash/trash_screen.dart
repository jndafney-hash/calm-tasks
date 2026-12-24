import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/testrun.dart';
import '../../core/trash.dart';
import '../../data/plants.dart';
import '../../data/shopping_list.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../../platform/file_vault.dart';
import '../../platform/parcel_tracker.dart';
import '../drafts/drafts.dart';
import '../store_scope.dart';
import '../settings/test_run_link.dart';

/// Each section's color and icon in the Trash can.
(Color, IconData) trashStyle(TrashSection s) => switch (s) {
  TrashSection.tasks => (
    const Color(0xFF4A7FC1),
    Icons.check_circle_outline_rounded,
  ),
  TrashSection.appointments => (const Color(0xFFE07B5F), Icons.event_rounded),
  TrashSection.projects => (
    const Color(0xFF4E8F5B),
    Icons.work_outline_rounded,
  ),
  TrashSection.notes => (const Color(0xFFD9962B), Icons.sticky_note_2_outlined),
  TrashSection.habits => (const Color(0xFF2F8FBF), Icons.repeat_rounded),
  TrashSection.shopping => (
    const Color(0xFF0071DC),
    Icons.shopping_cart_outlined,
  ),
  TrashSection.packages => (
    const Color(0xFF8A6BBE),
    Icons.local_shipping_outlined,
  ),
  TrashSection.plants => (
    const Color(0xFF3F9A5B),
    Icons.local_florist_outlined,
  ),
  TrashSection.testRun => (const Color(0xFFCC8A2E), Icons.fact_check_outlined),
};

/// The trash can icon for a section's top bar: opens the one Trash can,
/// filtered to [section].
class TrashButton extends StatelessWidget {
  const TrashButton({
    super.key,
    this.section,
    this.tab = 0,
    this.tonal = false,
  });
  final TrashSection? section;
  final int tab;

  /// The round tonal style of the main screens' header (next to Search).
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    void open() =>
        Navigator.of(context)
            .push(TrashCanScreen.route(section: section, tab: tab));
    const icon = Icon(Icons.delete_outline_rounded);
    if (!tonal) {
      return IconButton(tooltip: 'Trash can', icon: icon, onPressed: open);
    }
    final scheme = Theme.of(context).colorScheme;
    return IconButton.filledTonal(
      tooltip: 'Trash can',
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerLowest,
        foregroundColor: scheme.primary,
        minimumSize: const Size(48, 48),
      ),
      onPressed: open,
      icon: icon,
    );
  }
}

/// One row in the Trash can, whatever it came from.
class _Row {
  _Row({
    required this.key,
    required this.section,
    required this.title,
    this.detail = '',
    this.at,
    required this.restore,
    this.forever,
    this.daysLeft,
  });

  final String key;
  final TrashSection section;
  final String title;
  final String detail;
  final DateTime? at;
  final Future<void> Function() restore;
  final Future<void> Function()? forever;
  final int? daysLeft;
}

/// The one Trash can: Deleted (back for [trashDays] days) and Finished
/// (done tasks, archived projects and habits, bought shopping, tested
/// cases), grouped by where they came from, with search.
class TrashCanScreen extends StatefulWidget {
  const TrashCanScreen({super.key, this.section, this.tab = 0});

  /// Shown first (a section's own trash button); "All" shows everything.
  final TrashSection? section;
  final int tab;

  static Route<void> route({TrashSection? section, int tab = 0}) =>
      MaterialPageRoute(
        builder: (_) => TrashCanScreen(section: section, tab: tab),
      );

  @override
  State<TrashCanScreen> createState() => _TrashCanScreenState();
}

class _TrashCanScreenState extends State<TrashCanScreen> {
  late TrashSection? _section = widget.section;
  final _search = TextEditingController();
  String _query = '';

  /// When it was deleted or finished.
  var _when = _WhenFilter.any;
  var _oldestFirst = false;

  /// One day picked on the calendar (instead of [_when]).
  DateTime? _day;

  /// Days that have something, the only ones the calendar lets you pick.
  Set<DateTime> _days = {};

  bool _inTime(_Row r) {
    final at = r.at;
    if (_day != null) {
      return at != null &&
          at.year == _day!.year &&
          at.month == _day!.month &&
          at.day == _day!.day;
    }
    if (_when == _WhenFilter.any) return true;
    if (at == null) return _when == _WhenFilter.older;
    final today = DateTime(store.now.year, store.now.month, store.now.day);
    return switch (_when) {
      _WhenFilter.today => !at.isBefore(today),
      _WhenFilter.week => !at.isBefore(today.subtract(const Duration(days: 6))),
      _WhenFilter.month => !at.isBefore(
        today.subtract(const Duration(days: 29)),
      ),
      _WhenFilter.older => at.isBefore(
        today.subtract(const Duration(days: 29)),
      ),
      _WhenFilter.any => true,
    };
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Row> _deleted(TaskStore store, TestRun run) {
    final now = store.now;
    return [
      for (final t in store.trash)
        _Row(
          key: t.key,
          section: t.section,
          title: t.title,
          detail: t.detail,
          at: t.at,
          daysLeft: trashDaysLeft(t, now),
          restore: () => _restore(store, t),
          forever: () => store.purgeTrash([t.key]),
        ),
      for (final c in run.deletedCases)
        _Row(
          key: c.id,
          section: TrashSection.testRun,
          title: '${c.area} › ${c.title}',
          detail: 'Test case',
          at: run.trashed[c.id],
          restore: () => run.restore(c.id),
          forever: c.mine ? () => run.deleteForever(c.id) : null,
        ),
      for (final s in run.deletedIdeas)
        _Row(
          key: s.key,
          section: TrashSection.testRun,
          title: s.text.split('\n').first,
          detail: 'Idea · ${s.from}',
          at: run.trashed[s.key],
          restore: () => run.restore(s.key),
          forever: s.key.startsWith('idea:')
              ? () async {
                  await FileVault().deleteAll(run.brief(s.key).files);
                  await run.deleteForever(s.key);
                }
              : null,
        ),
    ]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
  }

  Future<void> _restore(TaskStore store, TrashItem t) async {
    if (await store.restoreTrash(t)) return;
    switch (t.kind) {
      case 'plant':
        await PlantStore.of(store).restoreFromTrash(t);
      case 'shop':
        await ShoppingList.of(store).restoreFromTrash(t);
      case 'parcel':
        await ParcelTracker.of(store).restoreFromTrash(t);
      case 'buildreport':
        final p = (t.data['project'] as num?)?.toInt();
        final run = p == null
            ? TestRun.of(store)
            : TestRun.forProject(store, p);
        await run.restoreBuildReport(
          (t.data['build'] as num?)?.toInt() ?? 0,
          BuildVerdict.fromJson(t.data['v']),
        );
      case 'buildtest':
        await VibeSync.of(store).undismissBuild(
          (t.data['list'] as num?)?.toInt() ?? 0,
          (t.data['build'] as num?)?.toInt() ?? 0,
          (t.data['before'] as num?)?.toInt() ?? 0,
        );
      default:
        await store.dropTrash(t.key);
    }
  }

  List<_Row> _finished(TaskStore store, TestRun run) {
    final index = store.index;
    final results = run.results;
    return [
      for (final t in index.tasks)
        if (t.isDone && t.parentId == null && t.title.trim().isNotEmpty)
          _Row(
            key: 'done:${t.id}',
            section: store.sectionOfTask(t),
            title: t.title,
            detail: index.list(t.listId)?.name ?? '',
            at: t.completedAt,
            restore: () => store.toggleDone(t.id),
          ),
      // Ticked subtasks of tasks still open (a finished task's subtasks
      // come back with it).
      for (final t in index.tasks)
        if (t.isDone &&
            t.parentId != null &&
            t.title.trim().isNotEmpty &&
            !(index.task(t.parentId!)?.isDone ?? true))
          _Row(
            key: 'done:${t.id}',
            section: store.sectionOfTask(t),
            title: t.title,
            detail: 'Subtask of ${index.task(t.parentId!)!.title}',
            at: t.completedAt,
            restore: () => store.toggleDone(t.id),
          ),
      for (final l in index.lists)
        if (l.archived)
          _Row(
            key: 'archived:${l.id}',
            section: TrashSection.projects,
            title: l.name,
            detail: 'Archived',
            restore: () => store.setArchived(l.id, false),
          ),
      for (final h in store.habits.habits)
        if (h.archived)
          _Row(
            key: 'habit:${h.id}',
            section: TrashSection.habits,
            title: h.name,
            detail: 'Archived',
            restore: () => store.updateHabit(h.copyWith(archived: false)),
          ),
      for (final i in ShoppingList.of(store).items)
        if (i.done)
          _Row(
            key: 'bought:${i.id}',
            section: TrashSection.shopping,
            title: i.name,
            detail: 'Bought',
            restore: () => ShoppingList.of(store).toggle(i.id),
          ),
      for (final c in run.finished)
        _Row(
          key: 'case:${c.id}',
          section: TrashSection.testRun,
          title: '${c.area} › ${c.title}',
          detail: [
            switch (results[c.id]?.verdict) {
              Verdict.works => '✓ Works',
              Verdict.partly => '− Not quite',
              _ => '✗ Problem',
            },
            if (results[c.id]?.sentAt != null) 'sent' else 'not sent yet',
            if ((results[c.id]?.note ?? '').trim().isNotEmpty)
              results[c.id]!.note.trim(),
          ].join(' · '),
          at: results[c.id]?.sentAt ?? results[c.id]?.at,
          restore: () => run.testAgain(c.id),
        ),
    ]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final run = TestRun.of(store);
    return ListenableBuilder(
      listenable: Listenable.merge([
        store,
        run,
        ShoppingList.of(store),
        PlantStore.of(store),
        ParcelTracker.of(store),
      ]),
      builder: (context, _) {
        final deleted = _deleted(store, run);
        final finished = _finished(store, run);
        _days = {
          for (final r in [...deleted, ...finished])
            if (r.at != null) DateUtils.dateOnly(r.at!),
        };
        return DefaultTabController(
          length: 2,
          initialIndex: widget.tab,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Trash can'),
              actions: [
                const DraftsButton(),
                Builder(
                  builder: (context) => PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (_) => _emptyDeleted(context, deleted),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'empty',
                        enabled: deleted.any(
                          (r) =>
                              r.forever != null &&
                              (_section == null || r.section == _section),
                        ),
                        child: Text(
                          _section == null
                              ? 'Empty deleted'
                              : 'Empty deleted ${_section!.label}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              bottom: TabBar(
                tabs: [
                  Tab(text: 'Deleted · ${_count(deleted)}'),
                  Tab(text: 'Finished · ${_count(finished)}'),
                ],
              ),
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search the trash',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(28)),
                      ),
                      isDense: true,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: FilterChip(
                                  key: const ValueKey('trash-day'),
                                  selected: _day != null,
                                  showCheckmark: false,
                                  avatar: const Icon(
                                    Icons.calendar_month_rounded,
                                    size: 16,
                                  ),
                                  label: Text(
                                    _day == null
                                        ? 'Pick a day'
                                        : '${monthShort(_day!)} ${_day!.day}',
                                  ),
                                  onSelected: (_) => _pickDay(context),
                                ),
                              ),
                              for (final w in _WhenFilter.values)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(w.label),
                                    selected: _day == null && _when == w,
                                    onSelected: (_) => setState(() {
                                      _day = null;
                                      _when = w;
                                    }),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _oldestFirst ? 'Oldest first' : 'Newest first',
                        onPressed: () =>
                            setState(() => _oldestFirst = !_oldestFirst),
                        icon: Icon(
                          _oldestFirst
                              ? Icons.arrow_upward_rounded
                              : Icons.arrow_downward_rounded,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _list(context, deleted, deleted: true),
                      _list(context, finished, deleted: false),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A calendar: see what you deleted or finished on one day.
  Future<void> _pickDay(BuildContext context) async {
    final now = store.now;
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      helpText: 'Deleted or finished on',
      selectableDayPredicate: (d) =>
          _days.contains(DateUtils.dateOnly(d)) ||
          DateUtils.isSameDay(d, _day ?? now),
    );
    if (d != null) setState(() => _day = d);
  }

  bool _matches(_Row r) =>
      _inTime(r) &&
      (_query.isEmpty ||
          trashMatches(_query, r.title, r.detail, r.section.label));

  int _count(List<_Row> rows) => rows
      .where((r) => (_section == null || r.section == _section) && _matches(r))
      .length;

  Future<void> _emptyDeleted(BuildContext context, List<_Row> rows) async {
    final gone = [
      for (final r in rows)
        if (r.forever != null && (_section == null || r.section == _section)) r,
    ];
    if (gone.isEmpty) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Empty the trash?'),
        content: Text(
          'Deletes ${gone.length} thing${gone.length == 1 ? '' : 's'} '
          'for good. This can’t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    for (final r in gone) {
      await r.forever!();
    }
  }

  Widget _list(BuildContext context, List<_Row> all, {required bool deleted}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final matching = all.where(_matches).toList();
    final counts = <TrashSection, int>{};
    for (final r in matching) {
      counts[r.section] = (counts[r.section] ?? 0) + 1;
    }
    final shown = [
      for (final r in _oldestFirst ? matching.reversed : matching)
        if (_section == null || r.section == _section) r,
    ];
    final groups = <TrashSection, List<_Row>>{};
    for (final s in TrashSection.values) {
      final l = [
        for (final r in shown)
          if (r.section == s) r,
      ];
      if (l.isNotEmpty) groups[s] = l;
    }
    // Long Finished lists: the newest 100 per section unless searching.
    const cap = 100;
    Widget chip(TrashSection? s) {
      final on = _section == s;
      final color = s == null ? scheme.primary : trashStyle(s).$1;
      final n = s == null ? matching.length : (counts[s] ?? 0);
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: FilterChip(
          selected: on,
          showCheckmark: false,
          avatar: s == null
              ? null
              : Icon(
                  trashStyle(s).$2,
                  size: 16,
                  color: on ? Colors.white : color,
                ),
          label: Text('${s?.label ?? 'All'} · $n'),
          labelStyle: TextStyle(
            color: on ? Colors.white : scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
          selectedColor: color,
          backgroundColor: Color.alphaBlend(
            color.withValues(alpha: 0.08),
            scheme.surface,
          ),
          shape: StadiumBorder(
            side: BorderSide(color: color.withValues(alpha: 0.35)),
          ),
          onSelected: (_) => setState(() => _section = on ? null : s),
        ),
      );
    }

    String when(DateTime d) =>
        '${monthShort(d)} ${d.day}${d.year == store.now.year ? '' : ', ${d.year}'}';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              chip(null),
              for (final s in TrashSection.values)
                if ((counts[s] ?? 0) > 0 || _section == s) chip(s),
            ],
          ),
        ),
        if (deleted)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Text(
              'Deleted things stay $trashDays days, then go for good.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.all(40),
            child: Text(
              _query.isNotEmpty
                  ? 'Nothing matches “$_query”.'
                  : deleted
                  ? 'Nothing deleted. Things you delete wait here.'
                  : 'Nothing finished yet. Done tasks, archived projects, '
                        'bought shopping and tested cases show here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
            child: Row(
              children: [
                Icon(
                  trashStyle(e.key).$2,
                  size: 18,
                  color: trashStyle(e.key).$1,
                ),
                const SizedBox(width: 8),
                Text(
                  '${e.key.label} · ${e.value.length}',
                  style: text.titleMedium?.copyWith(
                    color: trashStyle(e.key).$1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final r in _query.isEmpty ? e.value.take(cap) : e.value)
                  ListTile(
                    key: ValueKey('trash-${r.key}'),
                    leading: CircleAvatar(
                      backgroundColor: trashStyle(r.section).$1
                          .withValues(alpha: 0.15),
                      child: Icon(
                        trashStyle(r.section).$2,
                        size: 20,
                        color: trashStyle(r.section).$1,
                      ),
                    ),
                    title: Text(
                      r.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        if (r.detail.isNotEmpty) r.detail,
                        if (r.at != null)
                          '${deleted ? 'Deleted' : 'Done'} ${when(r.at!)}',
                        if (r.daysLeft != null)
                          '${r.daysLeft} day${r.daysLeft == 1 ? '' : 's'} left',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Restore',
                          style: IconButton.styleFrom(
                            backgroundColor: trashStyle(r.section).$1
                                .withValues(alpha: 0.15),
                            foregroundColor: trashStyle(r.section).$1,
                          ),
                          onPressed: r.restore,
                          icon: const Icon(Icons.restore_rounded),
                        ),
                        if (deleted && r.forever != null)
                          IconButton(
                            tooltip: 'Delete forever',
                            onPressed: () => _forever(context, r),
                            icon: Icon(
                              Icons.delete_forever_rounded,
                              color: scheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_query.isEmpty && e.value.length > cap)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '${e.value.length - cap} older · search to find them',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ],
        TestRunLink(page: 'Trash can'),
      ],
    );
  }

  TaskStore get store => StoreScope.read(context);

  Future<void> _forever(BuildContext context, _Row r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text('“${r.title}” can’t be brought back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) await r.forever!();
  }
}

enum _WhenFilter {
  any('Any time'),
  today('Today'),
  week('Past 7 days'),
  month('Past 30 days'),
  older('Older');

  const _WhenFilter(this.label);
  final String label;
}
