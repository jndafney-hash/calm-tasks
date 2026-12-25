import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../data/task_store.dart';
import '../../data/test_run.dart';
import '../settings/test_run_screen.dart' show IdeaEditor, TestRunScreen;
import '../store_scope.dart';
import 'project_test_run.dart' show ProjectTestRunCard;
import 'question_box.dart';
import 'render_review.dart';
import 'vibe_hobby.dart' show isVibeHobby, VibeRingKey;
import 'vibe_look.dart';
import 'build_rings.dart';
import 'vibe_history.dart';
import 'vibe_panel.dart';

/// Build 336: an app's page in Vibe Coding has four tabs (render
/// r-vibe-merge-v4): Current (Decide now, then the builds), Queue (going
/// to Claude next, still editable), Entries (every bug and idea not in
/// the Queue) and Tests. Pref `vibe.tab.<listId>` remembers the tab.
const vibeTabNames = ['current', 'queue', 'entries', 'tests', 'history'];

int vibeTabOf(TaskStore store, int listId) =>
    (int.tryParse(store.pref('vibe.tab.$listId') ?? '') ?? 0).clamp(0, 4);

Future<void> setVibeTab(TaskStore store, int listId, int tab) =>
    store.setQuietPref('vibe.tab.$listId', '$tab');

/// The look of the Vibe Coding page this app sits in.
VibeLook vibeLookFor(TaskStore store, int listId) {
  for (final l in store.index.listPath(listId).reversed) {
    if (l.id != listId && isVibeHobby(store, l.id)) {
      return vibeLookOf(store, l.id);
    }
  }
  return const VibeLook(VibeStyle.terminal);
}

/// The ideas and bugs going to Claude next (the cart), in order.
List<Suggestion> queueOf(TestRun run) => run.batchItems.ideas;

/// Every unsent idea and bug that isn't in the Queue or saved for later.
List<Suggestion> entriesOf(TestRun run) => [
  for (final s in run.suggestions)
    if (s.sentAt == null && !run.isTrashed(s.key) && !run.isPlanned(s.key)) s,
];

class VibeTabs extends StatefulWidget {
  const VibeTabs({super.key, required this.listId});
  final int listId;

  @override
  State<VibeTabs> createState() => _VibeTabsState();
}

class _VibeTabsState extends State<VibeTabs> {
  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final id = widget.listId;
    final run = runFor(store, id);
    final look = vibeLookFor(store, id);
    return VibeLookScope(
      look: look,
      child: ListenableBuilder(
        listenable: run,
        builder: (context, _) {
          final tab = vibeTabOf(store, id);
          final decide =
              (asksYou(context, id) ? 1 : 0) +
              rendersWaiting(context, id).length;
          final counts = [
            decide,
            queueOf(run).length + run.batchItems.cases.length,
            entriesOf(run).length,
            run.toTest.length,
            0,
          ];
          return Column(
            key: ValueKey('vibe-tabs-$id'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TabBar(
                look: look,
                tab: tab,
                counts: counts,
                listId: id,
                onTap: (i) async {
                  await setVibeTab(store, id, i);
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.03),
                      end: Offset.zero,
                    ).animate(a),
                    child: c,
                  ),
                ),
                child: KeyedSubtree(
                  key: ValueKey('vibe-tab-body-$tab'),
                  child: switch (tab) {
                    1 => _QueueTab(listId: id, run: run),
                    2 => _EntriesTab(listId: id, run: run),
                    3 => _TestsTab(listId: id, run: run),
                    // Build 342: every build, what changed, revert.
                    4 => BuildHistoryTab(listId: id, run: run),
                    _ => _CurrentTab(listId: id, decide: decide, run: run),
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.look,
    required this.tab,
    required this.counts,
    required this.listId,
    required this.onTap,
  });
  final VibeLook look;
  final int tab;
  final List<int> counts;
  final int listId;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final labels = look.terminal
        ? vibeTabNames
        : ['Current', 'Queue', 'Entries', 'Tests', 'History'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: look.top,
        border: Border.all(color: look.border),
        borderRadius: BorderRadius.circular(look.radius),
      ),
      child: Row(
        children: [
          for (final (i, l) in labels.indexed)
            Expanded(
              child: InkWell(
                key: ValueKey('vibe-tab-$listId-${vibeTabNames[i]}'),
                borderRadius: BorderRadius.circular(look.radius - 3),
                onTap: () => onTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: i == tab ? look.ink : Colors.transparent,
                    borderRadius: BorderRadius.circular(look.radius - 3),
                    boxShadow: i == tab && !look.classic
                        ? [
                            BoxShadow(
                              color: look.ink.withValues(alpha: 0.45),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l,
                          style: TextStyle(
                            fontFamily: look.statusFont,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: i == tab ? look.top : look.sub,
                          ),
                        ),
                        if (counts[i] > 0) ...[
                          const SizedBox(width: 4),
                          // Current's count is what waits for you: yellow.
                          i == 0
                              ? Container(
                                  key: ValueKey('vibe-decide-count-$listId'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFD166),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${counts[i]}',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF06110C),
                                    ),
                                  ),
                                )
                              : Text(
                                  '${counts[i]}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: i == tab ? look.top : look.sub,
                                  ),
                                ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "// decide now · 3" in Terminal, "Decide now · 3" otherwise.
Widget _label(BuildContext context, String text) {
  final look = VibeLookScope.of(context);
  return Padding(
    padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
    child: Text(
      look.terminal ? '// ${text.toLowerCase()}' : text,
      style: TextStyle(
        fontFamily: look.statusFont,
        fontWeight: FontWeight.w700,
        fontSize: 11.5,
        letterSpacing: 0.3,
        color: look.sub,
      ),
    ),
  );
}

class _CurrentTab extends StatelessWidget {
  const _CurrentTab({
    required this.listId,
    required this.decide,
    required this.run,
  });
  final int listId;
  final int decide;
  final TestRun run;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Renders and questions first, so they're dealt with right away.
      if (decide > 0) ...[
        KeyedSubtree(
          key: ValueKey('vibe-decide-$listId'),
          child: _label(context, 'Decide now · $decide'),
        ),
        if (asksYou(context, listId)) ...[
          QuestionBox(listId: listId),
          const SizedBox(height: 8),
        ],
        if (rendersWaiting(context, listId).isNotEmpty) ...[
          RenderPeek(listId: listId),
          const SizedBox(height: 8),
        ],
      ],
      _label(context, 'Builds'),
      // Build 342: rings; tap one for its steps and changelog.
      VibePanel(
        listId: listId,
        // Build 344: the same faint key as the Today card's rings.
        builds: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BuildRings(listId: listId, run: run),
            const VibeRingKey(),
          ],
        ),
      ),
    ],
  );
}

/// A row in Queue / Entries: color, bug or idea, the words, actions.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    super.key,
    required this.run,
    required this.s,
    this.trailing,
    this.lead,
  });
  final TestRun run;
  final Suggestion s;
  final Widget? trailing;
  final Widget? lead;

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    final bug = run.isBugIdea(s);
    final title = s.brief.title.isNotEmpty ? s.brief.title : s.text;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => openIdea(context, run, s.key, bug),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(
          children: [
            ?lead,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(
                  color:
                      (bug ? const Color(0xFFFF7B7B) : const Color(0xFFFFD166))
                          .withValues(alpha: 0.6),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                bug ? 'bug' : 'idea',
                style: TextStyle(
                  fontFamily: look.statusFont,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: bug
                      ? const Color(0xFFFF7B7B)
                      : const Color(0xFFFFD166),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: look.readFont,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: look.text,
                    ),
                  ),
                  Text(
                    [
                      s.from,
                      if (run.tagsOf(s.key).isNotEmpty)
                        run.tagsOf(s.key).map((t) => '#$t').join(' '),
                      if (s.brief.files.isNotEmpty)
                        '${s.brief.files.length} '
                            '${s.brief.files.length == 1 ? 'file' : 'files'}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: look.readFont,
                      fontSize: 11.5,
                      color: look.sub,
                    ),
                  ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// Opens an idea (or a new one) in this app's Test Run.
Future<void> openIdea(
  BuildContext context,
  TestRun run,
  String? key,
  bool bug,
) async {
  final nav = Navigator.of(context);
  await TestRun.setActive(StoreScope.read(context), run.projectId);
  nav.push(IdeaEditor.route(key, bug));
}

Widget _panel(BuildContext context, List<Widget> children, {Key? key}) {
  final look = VibeLookScope.of(context);
  return Container(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: look.panel,
      border: Border.all(color: look.border),
      borderRadius: BorderRadius.circular(look.radius),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

Widget _empty(BuildContext context, String text) {
  final look = VibeLookScope.of(context);
  return Padding(
    padding: const EdgeInsets.all(14),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontFamily: look.readFont, color: look.sub),
    ),
  );
}

ButtonStyle _bigButton(VibeLook look) => FilledButton.styleFrom(
  backgroundColor: look.ink.withValues(alpha: 0.16),
  foregroundColor: look.ink,
  side: BorderSide(color: look.ink, width: 1.5),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(look.radius - 2),
  ),
  padding: const EdgeInsets.symmetric(vertical: 14),
  textStyle: TextStyle(
    fontFamily: look.statusFont,
    fontWeight: FontWeight.w700,
  ),
);

Future<void> openVibeRun(
  BuildContext context,
  TestRun run,
  int listId,
  int tab, {
  String? focus,
}) async {
  final nav = Navigator.of(context);
  await TestRun.setActive(StoreScope.read(context), run.projectId);
  nav.push(TestRunScreen.route(tab: tab, focus: focus));
}

class _QueueTab extends StatelessWidget {
  const _QueueTab({required this.listId, required this.run});
  final int listId;
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    final items = queueOf(run);
    final cases = run.batchItems.cases;
    final later = run.later;
    final n = items.length + cases.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label(context, 'Next build · $n'),
        _panel(context, key: ValueKey('vibe-queue-$listId'), [
          if (n == 0)
            _empty(
              context,
              'Nothing queued yet. Add bugs and ideas from Entries with '
              '"+ queue".',
            ),
          if (items.isNotEmpty)
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (from, to) {
                final keys = [for (final s in items) s.key];
                final k = keys.removeAt(from);
                keys.insert(to.clamp(0, keys.length), k);
                run.setBatchOrder(keys);
              },
              children: [
                for (final (i, s) in items.indexed)
                  Dismissible(
                    key: ValueKey('vibe-q-${s.key}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 16),
                      color: const Color(0xFFFF7B7B).withValues(alpha: 0.15),
                      child: const Text(
                        'Back to Entries',
                        style: TextStyle(
                          color: Color(0xFFFF7B7B),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    onDismissed: (_) => run.dropFromBatch([s.key]),
                    child: _ItemRow(
                      run: run,
                      s: s,
                      lead: ReorderableDragStartListener(
                        index: i,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            size: 20,
                            color: look.sub,
                          ),
                        ),
                      ),
                      trailing: IconButton(
                        key: ValueKey('vibe-q-edit-${s.key}'),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Edit',
                        icon: Icon(
                          Icons.edit_rounded,
                          size: 18,
                          color: look.sub,
                        ),
                        onPressed: () =>
                            openIdea(context, run, s.key, run.isBugIdea(s)),
                      ),
                    ),
                  ),
              ],
            ),
          for (final c in cases)
            ListTile(
              dense: true,
              leading: Icon(Icons.fact_check_rounded, color: look.sub),
              title: Text(
                c.title,
                style: TextStyle(fontFamily: look.readFont, color: look.text),
              ),
              subtitle: Text(
                'Test result for build ${c.build}',
                style: TextStyle(color: look.sub),
              ),
            ),
        ]),
        if (items.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Drag ⠿ to reorder · swipe left to put one back in Entries',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: look.sub),
            ),
          ),
        for (final e in later.entries) ...[
          _label(context, 'Build ${e.key}'),
          _panel(context, [
            for (final s in e.value.ideas) _ItemRow(run: run, s: s),
            for (final c in e.value.cases)
              ListTile(
                dense: true,
                title: Text(c.title, style: TextStyle(color: look.text)),
              ),
          ]),
        ],
        if (n > 0) ...[
          const SizedBox(height: 12),
          FilledButton(
            key: ValueKey('vibe-queue-send-$listId'),
            style: _bigButton(look),
            // The cart's checkout: review, then send to Claude.
            onPressed: () => openVibeRun(context, run, listId, 0),
            child: Text(
              look.terminal ? '\$ send-$n-to-claude' : 'Send $n to Claude',
            ),
          ),
        ],
      ],
    );
  }
}

class _EntriesTab extends StatefulWidget {
  const _EntriesTab({required this.listId, required this.run});
  final int listId;
  final TestRun run;

  @override
  State<_EntriesTab> createState() => _EntriesTabState();
}

class _EntriesTabState extends State<_EntriesTab> {
  String _q = '';
  String _kind = 'all';
  bool _newest = false;

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    final run = widget.run;
    final all = entriesOf(run);
    final bugs = all.where(run.isBugIdea).length;
    var shown = [
      for (final s in all)
        if ((_kind == 'all' || (_kind == 'bug') == run.isBugIdea(s)) &&
            (_q.isEmpty ||
                '${s.text}\n${s.brief.title}\n${s.brief.details}\n'
                        '${run.tagsOf(s.key).join(' ')}'
                    .toLowerCase()
                    .contains(_q.toLowerCase())))
          s,
    ];
    shown = _newest
        ? shown.reversed.toList()
        : run.inQueue(shown, key: (s) => s.key, priority: run.ideaPriority);
    Widget chip(String key, String label, bool on, VoidCallback f) => Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: ChoiceChip(
        key: ValueKey('vibe-entries-$key'),
        label: Text(label, style: TextStyle(fontFamily: look.readFont)),
        selected: on,
        onSelected: (_) => f(),
        showCheckmark: false,
        selectedColor: look.ink.withValues(alpha: 0.18),
        side: BorderSide(color: on ? look.ink : look.border),
        labelStyle: TextStyle(color: on ? look.ink : look.sub),
        backgroundColor: Colors.transparent,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: ValueKey('vibe-entries-search-${widget.listId}'),
          onChanged: (v) => setState(() => _q = v.trim()),
          style: TextStyle(fontFamily: look.readFont, color: look.text),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Search entries',
            hintStyle: TextStyle(color: look.sub),
            prefixIcon: Icon(Icons.search_rounded, color: look.sub),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(color: look.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: BorderSide(color: look.ink),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          children: [
            chip(
              'all',
              'All ${all.length}',
              _kind == 'all',
              () => setState(() => _kind = 'all'),
            ),
            chip(
              'bug',
              '🐞 Bugs $bugs',
              _kind == 'bug',
              () => setState(() => _kind = 'bug'),
            ),
            chip(
              'idea',
              '💡 Ideas ${all.length - bugs}',
              _kind == 'idea',
              () => setState(() => _kind = 'idea'),
            ),
            chip(
              'sort',
              _newest ? 'Newest ▾' : 'Most important ▾',
              false,
              () => setState(() => _newest = !_newest),
            ),
          ],
        ),
        _panel(context, key: ValueKey('vibe-entries-${widget.listId}'), [
          if (shown.isEmpty)
            _empty(
              context,
              all.isEmpty
                  ? 'No bugs or ideas waiting. Hold the + bubble › 🐞 to '
                        'report one.'
                  : 'Nothing matches.',
            ),
          for (final s in shown)
            _ItemRow(
              key: ValueKey('vibe-entry-${s.key}'),
              run: run,
              s: s,
              trailing: TextButton(
                key: ValueKey('vibe-entry-queue-${s.key}'),
                style: TextButton.styleFrom(
                  foregroundColor: look.ink,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => run.addToBatch([s.key]),
                child: Text(
                  '+ queue',
                  style: TextStyle(fontFamily: look.statusFont, fontSize: 12),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: ValueKey('vibe-entries-new-${widget.listId}'),
          style: OutlinedButton.styleFrom(
            foregroundColor: look.ink,
            side: BorderSide(color: look.border),
          ),
          onPressed: () => openIdea(context, run, null, false),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New bug or idea'),
        ),
      ],
    );
  }
}

enum _TestsBy { build, name, area }

class _TestsTab extends StatefulWidget {
  const _TestsTab({required this.listId, required this.run});
  final int listId;
  final TestRun run;

  @override
  State<_TestsTab> createState() => _TestsTabState();
}

class _TestsTabState extends State<_TestsTab> {
  _TestsBy _by = _TestsBy.build;
  String _show = 'todo';

  Verdict? _v(TestCase c) => widget.run.resultOf(c.id).verdict;

  @override
  Widget build(BuildContext context) {
    final look = VibeLookScope.of(context);
    final run = widget.run;
    final all = run.active;
    final passed = all.where((c) => _v(c) == Verdict.works).length;
    final failed = all
        .where((c) => _v(c) == Verdict.problem || _v(c) == Verdict.partly)
        .length;
    final shown = [
      for (final c in all)
        if (switch (_show) {
          'todo' => _v(c) == null,
          'passed' => _v(c) == Verdict.works,
          'failed' => _v(c) == Verdict.problem || _v(c) == Verdict.partly,
          _ => true,
        })
          c,
    ];
    final groups = <String, List<TestCase>>{};
    switch (_by) {
      case _TestsBy.build:
        final s = [...shown]..sort((a, b) => b.build.compareTo(a.build));
        for (final c in s) {
          (groups[c.build > 0 ? 'Build ${c.build}' : 'Yours'] ??= []).add(c);
        }
      case _TestsBy.area:
        for (final c in shown) {
          (groups[run.sectionOfCase(c)] ??= []).add(c);
        }
      case _TestsBy.name:
        groups[''] = [...shown]
          ..sort(
            (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          );
    }
    Widget seg(_TestsBy b, String label) => Expanded(
      child: InkWell(
        key: ValueKey('vibe-tests-by-${b.name}'),
        onTap: () => setState(() => _by = b),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: _by == b ? look.ink.withValues(alpha: 0.16) : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: look.statusFont,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: _by == b ? look.ink : look.sub,
            ),
          ),
        ),
      ),
    );
    Widget chip(String key, String label) => Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 6),
      child: ChoiceChip(
        key: ValueKey('vibe-tests-$key'),
        label: Text(label),
        selected: _show == key,
        onSelected: (_) => setState(() => _show = key),
        showCheckmark: false,
        selectedColor: look.ink.withValues(alpha: 0.18),
        side: BorderSide(color: _show == key ? look.ink : look.border),
        labelStyle: TextStyle(
          fontFamily: look.readFont,
          color: _show == key ? look.ink : look.sub,
        ),
        backgroundColor: Colors.transparent,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The app's Test Run card (refresh, build, Home / Ideas / Testing).
        ProjectTestRunCard(listId: widget.listId),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: look.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              seg(_TestsBy.build, look.terminal ? 'by build' : 'By build'),
              seg(_TestsBy.name, look.terminal ? 'by name' : 'By name'),
              seg(_TestsBy.area, look.terminal ? 'by area' : 'By area'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          children: [
            chip('todo', 'To test ${run.toTest.length}'),
            chip('passed', 'Passed $passed'),
            chip('failed', 'Failed $failed'),
            chip('all', 'All ${all.length}'),
          ],
        ),
        if (shown.isEmpty) _panel(context, [_empty(context, 'Nothing here.')]),
        for (final g in groups.entries) ...[
          if (g.key.isNotEmpty)
            InkWell(
              key: ValueKey('vibe-tests-fold-${g.key}'),
              onTap: () =>
                  run.setFolded('vt:${g.key}', !run.isFolded('vt:${g.key}')),
              child: _label(
                context,
                '${run.isFolded('vt:${g.key}') ? '▸' : '▾'} ${g.key} · ${g.value.length}',
              ),
            ),
          if (!run.isFolded('vt:${g.key}'))
            _panel(context, [
              for (final c in g.value)
                InkWell(
                  key: ValueKey('vibe-test-${c.id}'),
                  onTap: () =>
                      openVibeRun(context, run, widget.listId, 2, focus: c.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 6,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.title,
                            style: TextStyle(
                              fontFamily: look.readFont,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: look.text,
                            ),
                          ),
                        ),
                        Text(
                          switch (_v(c)) {
                            Verdict.works => '✓',
                            Verdict.partly => '−',
                            Verdict.problem => '✕',
                            null => '○',
                          },
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: switch (_v(c)) {
                              Verdict.works => look.ink,
                              Verdict.partly => const Color(0xFFFFD166),
                              Verdict.problem => const Color(0xFFFF7B7B),
                              null => look.sub,
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ]),
        ],
        if (run.toTest.isNotEmpty) ...[
          const SizedBox(height: 12),
          FilledButton(
            key: ValueKey('vibe-tests-start-${widget.listId}'),
            style: _bigButton(look),
            onPressed: () => openVibeRun(
              context,
              run,
              widget.listId,
              2,
              focus: run.toTest.first.id,
            ),
            child: Text(
              look.terminal
                  ? '▶ start-test-run (${run.toTest.length})'
                  : '▶ Start testing (${run.toTest.length})',
            ),
          ),
        ],
      ],
    );
  }
}
