import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/drafts.dart';
import '../drafts/drafts.dart';

import '../../core/dates.dart';
import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../platform/file_vault.dart';
import '../../platform/links.dart';
import '../../core/models.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import '../projects/project_logo.dart';
import '../store_scope.dart';
import '../widgets/big_add_button.dart';
import '../widgets/bubble_card.dart';
import 'test_run_bits.dart';
import '../trash/trash_screen.dart';
import '../../core/trash.dart';
import 'test_run_player.dart';
import 'test_run_home.dart';
import 'run_theme.dart';
import '../voice.dart';

const _ok = Color(0xFF2F8F5B);
const _meh = Color(0xFFE0A21E);

/// Settings › Test run: your case log. Ideas (#testrun anywhere, or typed
/// here) go to Claude in batches; each build's test cases get ✓ / ✗ and
/// notes, and the report goes to Claude too (Android's share sheet).
class TestRunScreen extends StatelessWidget {
  const TestRunScreen({
    super.key,
    this.tab = 0,
    this.focus,
    this.failed = false,
  });
  final int tab;

  /// A case to show first, open (after testing it from the checklist).
  final String? focus;

  /// It failed: its note box opens for what went wrong.
  final bool failed;

  static Route<void> route({int tab = 0, String? focus, bool failed = false}) =>
      MaterialPageRoute(
        builder: (_) => TestRunScreen(tab: tab, focus: focus, failed: failed),
      );

  @override
  Widget build(BuildContext context) {
    final t = TestRun.shown(StoreScope.of(context));
    // Which build is next comes from GitHub's runs list; what was saved
    // for it moves into the cart.
    refreshNextBuild();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => t.promoteDue(nextBuildNumber(t)),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([t, buildsFromRuns]),
      builder: (context, _) => RunTheme(
        run: t,
        child: DefaultTabController(
          length: 3,
          // Shown as Suggestions · Home · Testing; [tab] stays 0 = Home,
          // 1 = Suggestions, 2 = Testing.
          initialIndex: switch (tab) {
            0 => 1,
            1 => 0,
            _ => 2,
          },
          child: Scaffold(
            appBar: AppBar(
              title: ProjectSwitcher(run: t),
              actions: [
                RefreshCasesButton(run: t),
                SortButton(run: t),
                // Finished, deleted and sent things live here, out of the way.
                const DraftsButton(),
                const TrashButton(section: TrashSection.testRun),
                const SizedBox(width: 4),
              ],
              bottom: TabBar(
                tabs: [
                  Tab(
                    text: 'Suggestions${t.unsent == 0 ? '' : ' · ${t.unsent}'}',
                  ),
                  Tab(
                    key: const ValueKey('tab-home'),
                    child: _HomeTab(
                      text:
                          'Home${t.batch.isEmpty ? '' : ' · ${t.batchItems.ideas.length + t.batchItems.cases.length}'}',
                    ),
                  ),
                  Tab(text: 'Testing · ${t.toTest.length}'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _Ideas(run: t),
                TestRunHome(run: t),
                _Cases(run: t, focus: focus, failed: failed),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Home tab: a filled pill with a house, so it stands out between
/// Suggestions and Testing.
class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.home_rounded, size: 18, color: scheme.onPrimary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Test Run's title: which project you're testing. Tap to switch between
/// Calm Tasks and your Vibe code projects.
class ProjectSwitcher extends StatelessWidget {
  const ProjectSwitcher({super.key, required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final projects = testRunProjects(store);
    final scheme = Theme.of(context).colorScheme;
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Test Run'),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                run.appName,
                key: const ValueKey('testrun-project'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (projects.isNotEmpty)
              Icon(Icons.expand_more_rounded, size: 18, color: scheme.primary),
          ],
        ),
      ],
    );
    final withIcon = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: const ValueKey('testrun-icon'),
          child: runIcon(store, run.projectId, size: 30),
        ),
        const SizedBox(width: 10),
        Flexible(child: title),
      ],
    );
    if (projects.isEmpty) return withIcon;
    return InkWell(
      key: const ValueKey('testrun-switch'),
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final pick = await pickTestRunProject(context, current: run.projectId);
        if (pick == null) return;
        await TestRun.setActive(store, pick < 0 ? null : pick);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: withIcon,
      ),
    );
  }
}

/// A Test Run's project icon (Calm Tasks: its own project's logo).
Widget runIcon(TaskStore store, int? projectId, {double size = 22}) {
  final id = projectId ?? VibeSync.of(store).links[ownRepo];
  final l = id == null ? null : store.index.list(id);
  return ProjectLogo(
    path: id == null ? null : logoPathOf(store, id),
    size: size,
    fallback: Icon(
      projectId == null ? Icons.spa_rounded : Icons.code_rounded,
      size: size * 0.8,
      color: l == null ? null : Color(l.color),
    ),
  );
}

/// Your Vibe code projects that have their own Test Run (not this app).
List<TaskList> testRunProjects(TaskStore store) {
  final sync = VibeSync.of(store);
  return [
    for (final e in sync.links.entries)
      if (e.key != ownRepo)
        if (store.index.list(e.value) case final l? when !l.archived) l,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Calm Tasks (-1) or one of your Vibe code projects; null = cancelled.
Future<int?> pickTestRunProject(
  BuildContext context, {
  int? current,
  String title = 'Test Run for…',
}) {
  final store = StoreScope.read(context);
  final projects = testRunProjects(store);
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: Theme.of(c).textTheme.titleMedium),
          ListTile(
            key: const ValueKey('pick-run-calm'),
            leading: runIcon(store, null, size: 28),
            title: const Text('Calm Tasks'),
            trailing: current == null ? const Icon(Icons.check_rounded) : null,
            onTap: () => Navigator.pop(c, -1),
          ),
          for (final l in projects)
            ListTile(
              key: ValueKey('pick-run-${l.id}'),
              leading: runIcon(store, l.id, size: 28),
              title: Text(l.name),
              trailing: current == l.id
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(c, l.id),
            ),
        ],
      ),
    ),
  );
}

/// Opens the share sheet (pick Claude); copies instead if it can't.
/// The Claude chat a run's reports go to: the project's session link
/// (yours, else the one in its `.calm/status.json`); Calm Tasks uses its
/// own project's. Empty if none is known.
String claudeChatFor(TaskStore store, TestRun run) {
  final sync = VibeSync.of(store);
  final id = run.projectId ?? sync.links[ownRepo];
  return id == null ? '' : sync.sessionOf(id);
}

/// Sends [text] to that project's own Claude chat: copies it and opens
/// the chat to paste it in. With [files], or with no chat known, it uses
/// the share sheet (pick Claude) as before; copies if that fails too.
Future<bool> sendToClaude(
  BuildContext context,
  String text, {
  List<String> files = const [],
  TestRun? run,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final store = StoreScope.read(context);
  final r = run ?? TestRun.shown(store);
  var chat = claudeChatFor(store, r);
  // Build 253: a project whose chat isn't known yet asks for it once,
  // instead of the share sheet (which landed in the Calm Tasks chat).
  if (chat.isEmpty && r.projectId != null && context.mounted) {
    final url = await askProjectChat(context, r.appName);
    if (url == null) return false;
    if (url.isNotEmpty) {
      await VibeSync.of(store).setSession(r.projectId!, url);
      chat = url;
    }
  }
  if (!context.mounted) return false;
  final uri = Uri.tryParse(chat);
  if (uri != null && chat.isNotEmpty) {
    var direct = files.isEmpty;
    if (!direct) {
      final pick = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('send-chat'),
                leading: const Icon(Icons.forum_rounded),
                title: Text('Open the ${r.appName} chat'),
                subtitle: Text(
                  'Text copied; ${files.length == 1 ? 'the picture goes' : 'the pictures go'} '
                  'to the top of your photos to attach',
                ),
                onTap: () => Navigator.pop(c, true),
              ),
              ListTile(
                key: const ValueKey('send-share'),
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share with the files'),
                subtitle: const Text('Pick Claude (starts a new chat)'),
                onTap: () => Navigator.pop(c, false),
              ),
            ],
          ),
        ),
      );
      if (pick == null) return false;
      direct = pick;
    }
    if (direct) {
      await Clipboard.setData(ClipboardData(text: text));
      lastSentTo = chat;
      // Build 312: a chat link can't carry files, so the pictures go to
      // the top of the phone's photos: tap + in the chat and they're first.
      final saved = await Links.toPhotos(files);
      await Links.open(uri);
      messenger.showSnackBar(
        SnackBar(
          duration: Duration(seconds: saved > 0 ? 8 : 4),
          content: Text(
            saved > 0
                ? 'Copied. Paste it into the ${r.appName} chat, then tap ＋ '
                      '→ Photos: your ${saved == 1 ? 'screenshot is' : '$saved screenshots are'} first.'
                : 'Copied. Paste it into the ${r.appName} chat.',
          ),
        ),
      );
      return true;
    }
  }
  final ok = await Links.share(text, files: files);
  if (!ok) {
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          files.isEmpty
              ? 'Copied. Paste it to Claude.'
              : 'Copied. Paste it to Claude and attach the files.',
        ),
      ),
    );
  }
  return true;
}

/// Asks for [app]'s Claude chat link. Null = cancelled; '' = use the
/// share sheet this time.
Future<String?> askProjectChat(BuildContext context, String app) {
  final c = TextEditingController();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(s).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Which chat is $app?', style: Theme.of(s).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Paste the link to $app’s Claude chat (Share › Copy link). '
            'It’s remembered, so Send now always goes there.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('chat-link'),
            controller: c,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              hintText: 'https://claude.ai/code/…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('chat-link-save'),
            onPressed: () {
              final u = Uri.tryParse(c.text.trim());
              if (u == null || !u.hasScheme || u.host.isEmpty) return;
              Navigator.pop(s, c.text.trim());
            },
            child: Text('Save and open $app’s chat'),
          ),
          TextButton(
            key: const ValueKey('chat-link-share'),
            onPressed: () => Navigator.pop(s, ''),
            child: const Text('Not now, use the share sheet'),
          ),
        ],
      ),
    ),
  );
}

/// The chat the last report was opened in (for tests).
String? lastSentTo;

/// Sends ideas to Claude now (share sheet), marks them sent, with Undo.
Future<void> sendIdeas(
  BuildContext context,
  TestRun run,
  List<Suggestion> batch,
) async {
  final text = suggestionReport(
    batch,
    app: reportApp(StoreScope.read(context), run),
    build: run.currentBuild,
    isBug: run.isBugIdea,
    about: (x) => [
      'Source: ${run.ideaSection(x)}',
      'Priority: ${ideaLevelName(run.ideaPriority(x))}',
      if (run.tagsOf(x.key).isNotEmpty)
        'Tags: ${[for (final t in run.tagsOf(x.key)) '#$t'].join(' ')}',
    ].join(' · '),
  );
  // Taken now: coming back from sharing can rebuild the page that sent
  // it, and the idea must still leave the queue (build 141).
  final messenger = ScaffoldMessenger.maybeOf(context);
  final files = [for (final s in batch) ...s.brief.files];
  await sendToClaude(context, text, files: files, run: run);
  final keys = batch.map((s) => s.key).toList();
  await run.noteSentFor(nextBuildNumber(run));
  final record = await run.recordSend(
    build: nextBuildNumber(run),
    ideas: keys,
    cases: const [],
    text: text,
    files: files,
  );
  await run.markSent(keys);
  await run.dropFromBatch(keys);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text(
          'Sent ✓ ${keys.length == 1 ? ideaTitle(batch.single) : '${keys.length} ideas'}',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await run.markSent(keys, sent: false);
            await run.forgetSend(record);
          },
        ),
      ),
    );
}

class _Ideas extends StatefulWidget {
  const _Ideas({required this.run});
  final TestRun run;

  @override
  State<_Ideas> createState() => _IdeasState();
}

class _IdeasState extends State<_Ideas> {
  bool _showMade = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _send(List<Suggestion> batch) =>
      sendIdeas(context, widget.run, batch);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = widget.run.suggestions;
    final run = widget.run;
    final newOnes = [
      for (final s in all)
        if (s.sentAt == null && s.caseId == null) s,
    ];
    final sections = <String, int>{};
    for (final s in newOnes) {
      final x = run.ideaSection(s);
      sections[x] = (sections[x] ?? 0) + 1;
    }
    final section = run.sectionFilter;
    final prio = run.priorityFilter;
    final tag = run.tagFilter;
    final q = _search.text.trim().toLowerCase();
    bool matches(Suggestion s) =>
        q.isEmpty ||
        '${s.text}\n${s.from}\n${s.brief.details}\n${s.brief.steps}'
            .toLowerCase()
            .contains(q) ||
        run.tagsOf(s.key).any((t) => t.contains(q.replaceAll('#', '')));
    final sentOnes = [
      for (final s in all)
        if (s.sentAt != null && s.caseId == null) s,
    ];
    final pool = switch (run.ideaShow) {
      'sent' => sentOnes,
      'all' => [...newOnes, ...sentOnes],
      _ => newOnes,
    };
    bool ideaBug(Suggestion s) => run.isBugIdea(s);
    final ideaCounts = (
      pool.where((s) => !ideaBug(s)).length,
      pool.where(ideaBug).length,
    );
    final fresh = run.ordered(
      [
        for (final s in pool)
          if (run.kindFits(bug: ideaBug(s)))
            if ((section.isEmpty || run.ideaSection(s) == section) &&
                (prio == 0 ||
                    run.ideaPriority(s) == levelForFilter(prio)) &&
                (tag.isEmpty || run.tagsOf(s.key).contains(tag)) &&
                matches(s))
              s,
      ],
      key: (s) => s.key,
      text: ideaTitle,
      added: (s) => s.key.startsWith('idea:')
          ? DateTime.fromMicrosecondsSinceEpoch(
              int.tryParse(s.key.substring(5)) ?? 0,
            )
          : null,
      priority: run.ideaPriority,
      source: run.ideaSection,
    );
    final made = [
      for (final s in all)
        if (s.caseId != null) s,
    ];
    // One queue: #1 is sent first. No number repeats.
    final queued = run.inQueue(
      [
        for (final s in pool)
          if (s.sentAt == null) s,
      ],
      key: (s) => s.key,
      priority: run.ideaPriority,
    );
    final number = <String, int>{
      for (final (i, s) in queued.indexed) s.key: i + 1,
    };
    Widget tile(Suggestion s, int? n, {int? index}) => _IdeaTile(
      key: ValueKey(s.key),
      run: run,
      s: s,
      number: n,
      dragIndex: index,
      queueKeys: [for (final x in queued) x.key],
      onSend: () =>
          s.sentAt == null ? _send([s]) : run.markSent([s.key], sent: false),
      onRemove: () async {
        final messenger = ScaffoldMessenger.of(context);
        await run.trash(s.key);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 10),
              content: const Text('Moved to the Trash can'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => run.restore(s.key),
              ),
            ),
          );
      },
    );
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          TestRunFilterBar(
            run: run,
            search: _search,
            onSearch: () => setState(() {}),
            sections: sections,
            hint: 'Search ideas (words or #tags)',
            top: KindPill(run: run, counts: ideaCounts),
            chips: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  selected: run.ideaShow == 'new',
                  label: Text('Not sent · ${newOnes.length}'),
                  onSelected: (_) => run.setIdeaShow('new'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  selected: run.ideaShow == 'sent',
                  label: Text('Sent · ${sentOnes.length}'),
                  onSelected: (_) => run.setIdeaShow('sent'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  shape: const StadiumBorder(),
                  selected: run.ideaShow == 'all',
                  label: const Text('All'),
                  onSelected: (_) => run.setIdeaShow('all'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Two kinds, so features and bugs stay apart.
          Row(
            children: [
              Expanded(
                child: BigAddButton(
                  key: const ValueKey('new-feature'),
                  icon: Icons.lightbulb_outline_rounded,
                  label: 'New feature',
                  onPressed: () =>
                      Navigator.of(context).push(IdeaEditor.route()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: BigAddButton(
                  key: const ValueKey('new-bug'),
                  icon: Icons.bug_report_outlined,
                  label: 'Bug report',
                  color: bugGreen,
                  onPressed: () =>
                      Navigator.of(context).push(IdeaEditor.route(null, true)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (run.sort == TestRunSort.priority)
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              proxyDecorator: liftWhileDragging,
              onReorderItem: (from, to) {
                final l = run.inQueue(
                  fresh,
                  key: (s) => s.key,
                  priority: run.ideaPriority,
                );
                l.insert(to, l.removeAt(from));
                run.moveInQueue(
                  [for (final s in queued) s.key],
                  [for (final s in l) s.key],
                );
              },
              children: [
                for (final (i, s)
                    in run
                        .inQueue(
                          fresh,
                          key: (s) => s.key,
                          priority: run.ideaPriority,
                        )
                        .indexed)
                  ReorderableDelayedDragStartListener(
                    key: ValueKey(s.key),
                    index: i,
                    child: tile(s, number[s.key], index: i),
                  ),
              ],
            )
          else
            for (final (i, s) in fresh.indexed) ...[
              if (run.sort == TestRunSort.source &&
                  (i == 0 ||
                      run.ideaSection(fresh[i - 1]) != run.ideaSection(s)))
                _GroupLabel(run.ideaSection(s)),
              tile(s, number[s.key]),
            ],
          if (fresh.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                newOnes.isEmpty
                    ? 'No new ideas. Tap New idea, or use the link at the '
                          'bottom of any page.'
                    : 'No ideas match these filters.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          if (made.isNotEmpty) ...[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: const Icon(Icons.task_alt_rounded, color: _ok),
              title: Text('Now test cases · ${made.length}'),
              trailing: Icon(
                _showMade
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              ),
              onTap: () => setState(() => _showMade = !_showMade),
            ),
            if (_showMade)
              for (final s in made) _IdeaTile(run: run, s: s, faded: true),
          ],
        ],
      ),
    );
  }
}

/// An idea's card, laid out like a case card: color number, bold title,
/// its steps, section and tags, where it came from, linked cases, and a
/// Send button (sent or not).
class _IdeaTile extends StatelessWidget {
  const _IdeaTile({
    super.key,
    this.number,
    this.dragIndex,
    required this.run,
    required this.s,
    this.onSend,
    this.onRemove,
    this.faded = false,
    this.queueKeys,
  });

  final TestRun run;
  final Suggestion s;

  /// The ideas' queue, in order, for its "#N in queue" pill.
  final List<String>? queueKeys;

  /// Its place in its color (#1, #2…), and where it is for dragging.
  final int? number;
  final int? dragIndex;
  final VoidCallback? onSend;
  final VoidCallback? onRemove;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final b = s.brief;
    final p = run.ideaPriority(s);
    final title = ideaTitle(s);
    final body = s.text.trim();
    final steps = b.stepList;
    final sent = s.sentAt != null;
    final bits = [
      if (b.details.trim().isNotEmpty) 'details',
      if (b.files.isNotEmpty)
        '${b.files.length} file${b.files.length == 1 ? '' : 's'}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BubbleCard(
        tint: ideaColor(p),
        strength: faded ? 0.3 : 0.7,
        child: InkWell(
          onTap: () => Navigator.of(context).push(IdeaEditor.route(s.key)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (number != null) ...[
                      RankBadge(
                        number: number!,
                        priority: p,
                        dragIndex: dragIndex,
                        onEdit: queueKeys == null || faded
                            ? null
                            : () => editQueuePlace(
                                context,
                                run,
                                s.key,
                                queueKeys!,
                              ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (b.files.isNotEmpty && _isImage(b.files.first))
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(b.files.first),
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    if (onRemove != null)
                      IconButton(
                        tooltip: 'Delete idea',
                        onPressed: onRemove,
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                  ],
                ),
                if (body != title && body.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final (i, st) in steps.take(4).indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.check_box_outline_blank_rounded,
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${i + 1}. $st',
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (steps.length > 4)
                    Text(
                      '+${steps.length - 4} more steps',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                MetaRow(
                  run: run,
                  itemKey: s.key,
                  priority: p,
                  section: run.ideaSection(s),
                  queue: queueKeys == null || number == null
                      ? null
                      : (place: number!, keys: queueKeys!),
                  extra: [
                    if (run.isBugIdea(s)) 'Bug report',
                    if (sent) 'Sent ${monthShort(s.sentAt!)} ${s.sentAt!.day}',
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SourceLink(
                      store: StoreScope.of(context),
                      ideaKey: s.key,
                      label: s.from,
                    ),
                    if (bits.isNotEmpty)
                      Text(
                        bits.join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                LinkedItems.idea(run: run, idea: s),
                if (onSend != null)
                  BatchButtons(
                    run: run,
                    itemKey: s.key,
                    sent: sent,
                    onSendNow: onSend!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Related" links between ideas and test cases, both ways, with
/// "+ Link a case / idea".
class LinkedItems extends StatelessWidget {
  const LinkedItems.idea({super.key, required this.run, required this.idea})
    : testCase = null;
  const LinkedItems.forCase({
    super.key,
    required this.run,
    required this.testCase,
  }) : idea = null;

  final TestRun run;
  final Suggestion? idea;
  final TestCase? testCase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pills = <Widget>[];
    if (idea case final s?) {
      for (final c in run.casesOf(s)) {
        pills.add(
          _pill(
            context,
            Icons.fact_check_outlined,
            c.title,
            () =>
                Navigator.of(context)
                    .push(TestRunScreen.route(tab: 2, focus: c.id)),
            onUnlink: c.id == s.caseId
                ? null
                : () => run.linkIdea(s.key, c.id, on: false),
          ),
        );
      }
    } else if (testCase case final c?) {
      for (final s in run.ideasOf(c)) {
        pills.add(
          _pill(
            context,
            Icons.lightbulb_outline_rounded,
            ideaTitle(s),
            () => Navigator.of(context).push(IdeaEditor.route(s.key)),
            onUnlink: c.idea == s.key || s.caseId == c.id
                ? null
                : () => run.linkIdea(s.key, c.id, on: false),
          ),
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Related',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          ...pills,
          ActionChip(
            visualDensity: VisualDensity.compact,
            shape: const StadiumBorder(),
            avatar: const Icon(Icons.add_link_rounded, size: 16),
            label: Text(idea != null ? 'Link a case' : 'Link an idea'),
            onPressed: () => _pick(context),
          ),
        ],
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap, {
    VoidCallback? onUnlink,
  }) => InputChip(
    visualDensity: VisualDensity.compact,
    shape: const StadiumBorder(),
    avatar: Icon(icon, size: 16),
    label: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 200),
      child: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(decoration: TextDecoration.underline),
      ),
    ),
    onPressed: onTap,
    onDeleted: onUnlink,
    deleteButtonTooltipMessage: 'Unlink',
  );

  Future<void> _pick(BuildContext context) async {
    final options = idea != null
        ? [for (final c in run.cases) (c.id, c.title, c.section)]
        : [
            for (final s in run.suggestions)
              (s.key, ideaTitle(s), run.ideaSection(s)),
          ];
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _LinkPicker(
        title: idea != null ? 'Link a case' : 'Link an idea',
        options: options,
      ),
    );
    if (picked == null) return;
    if (idea case final s?) {
      await run.linkIdea(s.key, picked);
    } else {
      await run.linkIdea(picked, testCase!.id);
    }
  }
}

class _LinkPicker extends StatefulWidget {
  const _LinkPicker({required this.title, required this.options});
  final String title;
  final List<(String, String, String)> options;

  @override
  State<_LinkPicker> createState() => _LinkPickerState();
}

class _LinkPickerState extends State<_LinkPicker> {
  var _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final shown = [
      for (final o in widget.options)
        if (q.isEmpty || '${o.$2} ${o.$3}'.toLowerCase().contains(q)) o,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Column(
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(
                hintText: 'Search',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(28)),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final o in shown)
                  ListTile(
                    title: Text(
                      o.$2,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(o.$3),
                    onTap: () => Navigator.pop(context, o.$1),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _isImage(String path) => RegExp(
  r'\.(png|jpe?g|webp|gif|heic)$',
  caseSensitive: false,
).hasMatch(path);

class _Cases extends StatefulWidget {
  const _Cases({required this.run, this.focus, this.failed = false});
  final TestRun run;
  final String? focus;
  final bool failed;

  @override
  State<_Cases> createState() => _CasesState();
}

class _CasesState extends State<_Cases> {
  /// A ✗ stays on the list until you've said what went wrong and tapped
  /// File it; a ✓ leaves at once (with Undo).
  final _stay = <String>{};
  Set<String>? _untested;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _filed(String id) => setState(() => _stay.remove(id));

  /// The case you came back to (↗ on the testing card): opened right at it.
  final _focusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _focusKey.currentContext;
        if (c != null && c.mounted) {
          Scrollable.ensureVisible(
            c,
            alignment: 0.02,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final scheme = Theme.of(context).colorScheme;
    final cases = run.active;
    final results = run.results;
    List<TestCase> order(Iterable<TestCase> l) => run.ordered(
      l.toList(),
      key: (c) => c.id,
      text: (c) => c.title,
      source: run.sectionOfCase,
      added: (c) => c.added,
      priority: run.priorityOf,
      build: (c) => c.build,
    );
    final untested = {
      for (final c in cases)
        if (results[c.id]?.verdict == null) c.id,
    };
    if (_untested != null) {
      _stay.addAll(
        _untested!
            .difference(untested)
            .where((id) => results[id]?.verdict?.bad == true),
      );
    }
    _stay.removeWhere((id) => results[id]?.verdict?.bad != true);
    _untested = untested;
    // Problems wait here until sent or put in a build.
    bool waiting(TestCase c) =>
        untested.contains(c.id) ||
        (results[c.id]?.verdict?.bad == true && !run.isPlanned(c.id));

    // Everything not deleted: to test, and answered (Trash can › Finished).
    final everything = [
      for (final c in run.cases)
        if (!run.isTrashed(c.id)) c,
    ];
    final show = run.show;
    final activeIds = {for (final c in cases) c.id};
    bool isBug(TestCase c) => run.priorityOf(c) == 4;
    // Waiting cases; answered ones too only after "show them".
    bool open(TestCase c) =>
        show == CaseFilter.all ? true : activeIds.contains(c.id) && waiting(c);
    bool fits(TestCase c) => open(c) && run.kindFits(bug: isBug(c));
    final kindCounts = (
      everything.where((c) => open(c) && !isBug(c)).length,
      everything.where((c) => open(c) && isBug(c)).length,
    );
    final sections = <String, int>{};
    for (final c in everything.where(fits)) {
      final s = run.sectionOfCase(c);
      sections[s] = (sections[s] ?? 0) + 1;
    }
    final section = run.sectionFilter;
    final prio = run.priorityFilter;
    final tag = run.tagFilter;
    final q = _search.text.trim().toLowerCase();
    bool matches(TestCase c) =>
        q.isEmpty ||
        c.searchText.contains(q) ||
        run.tagsOf(c.id).any((t) => t.contains(q.replaceAll('#', '')));
    final shown = order(
      everything.where(
        (c) =>
            fits(c) &&
            (section.isEmpty || run.sectionOfCase(c) == section) &&
            (prio == 0 || run.priorityOf(c) == prio) &&
            (tag.isEmpty || run.tagsOf(c.id).contains(tag)) &&
            matches(c),
      ),
    );
    // Search finds answered ones too, so you can get back to any card.
    final elsewhere = q.isEmpty || show == CaseFilter.all
        ? 0
        : everything.where((c) => !fits(c) && matches(c)).length;
    final groups = <String, List<TestCase>>{};
    for (final c in shown) {
      final g = switch (run.sort) {
        TestRunSort.source => run.sectionOfCase(c),
        TestRunSort.build => c.build > 0 ? 'Build ${c.build}' : 'No build',
        _ => '',
      };
      (groups[g] ??= []).add(c);
    }
    final ok = cases.where((c) => results[c.id]?.verdict == Verdict.works);
    final toGo = cases.where(waiting).length;
    // The case you just tested, first and open.
    final focused = widget.focus == null
        ? null
        : everything.where((c) => c.id == widget.focus).firstOrNull;
    // Its place in the one queue: 1, 2, 3… (never repeated).
    final queued = run.inQueue(
      everything,
      key: (c) => c.id,
      priority: run.priorityOf,
    );
    final number = <String, int>{
      for (final (i, c) in queued.indexed) c.id: i + 1,
    };
    Widget card(TestCase c, int n, {int? index, bool openNote = false}) =>
        _CaseCard(
          key: ValueKey(c.id),
          c: c,
          r: results[c.id] ?? const CaseResult(),
          run: run,
          number: n,
          dragIndex: index,
          openNote: openNote,
          queueKeys: [for (final x in queued) x.id],
          onFiled: waiting(c) || c.id == focused?.id
              ? () => _filed(c.id)
              : null,
        );
    final soon = run.comingWithUpdate;
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
        children: [
          TestRunFilterBar(
            run: run,
            search: _search,
            onSearch: () => setState(() {}),
            sections: sections,
            hint: 'Search cases (words or #tags)',
            top: KindPill(run: run, counts: kindCounts),
            chips: [
              if (show == CaseFilter.all)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InputChip(
                    shape: const StadiumBorder(),
                    label: const Text('With answered ones'),
                    onDeleted: () => run.setShow(CaseFilter.toTest),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          BigAddButton(
            icon: Icons.add_task_rounded,
            label: 'Write a case',
            onPressed: () => Navigator.of(context).push(CaseEditor.route()),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: ok.length,
                    child: const ColoredBox(color: _ok),
                  ),
                  Expanded(
                    flex: run.problems,
                    child: ColoredBox(color: scheme.error),
                  ),
                  Expanded(
                    flex: cases.length - run.checked,
                    child: ColoredBox(color: scheme.surfaceContainerHigh),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text(
              '${ok.length} worked · ${run.problems} problem'
              '${run.problems == 1 ? '' : 's'} · $toGo to test'
              '${soon == 0 ? '' : ' · $soon more with the next update'}',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                q.isNotEmpty
                    ? 'No cases match “${_search.text.trim()}” here.'
                    : show != CaseFilter.all && cases.isNotEmpty
                    ? 'All tested. Send your answers to Claude, or tap '
                          'Refresh for newer cases.'
                    : 'Nothing here yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          if (elsewhere > 0)
            Center(
              child: TextButton.icon(
                onPressed: () => run.setShow(CaseFilter.all),
                icon: const Icon(Icons.search_rounded),
                label: Text('$elsewhere more in answered ones · show them'),
              ),
            ),
          if (focused != null) ...[
            Padding(
              key: _focusKey,
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
              child: Text(
                widget.failed ? 'Failed: say what went wrong' : 'Working on',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            card(focused, number[focused.id] ?? 1, openNote: widget.failed),
          ],
          if (run.sort == TestRunSort.priority)
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              proxyDecorator: liftWhileDragging,
              onReorderItem: (from, to) {
                final l = run.inQueue(
                  [
                    for (final c in shown)
                      if (c.id != focused?.id) c,
                  ],
                  key: (c) => c.id,
                  priority: run.priorityOf,
                );
                l.insert(to, l.removeAt(from));
                run.moveInQueue(
                  [for (final c in queued) c.id],
                  [for (final c in l) c.id],
                );
              },
              children: [
                for (final (i, c)
                    in run
                        .inQueue(
                          [
                            for (final c in shown)
                              if (c.id != focused?.id) c,
                          ],
                          key: (c) => c.id,
                          priority: run.priorityOf,
                        )
                        .indexed)
                  card(c, number[c.id] ?? i + 1, index: i),
              ],
            )
          else
            for (final e in groups.entries) ...[
              if (e.key.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
                  child: Text(
                    '${e.key} · ${e.value.length}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                )
              else
                const SizedBox(height: 14),
              for (final c in e.value)
                if (c.id != focused?.id) card(c, number[c.id] ?? 1),
            ],
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextButton.icon(
              key: const ValueKey('finished-link'),
              onPressed: () => Navigator.of(context).push(
                TrashCanScreen.route(section: TrashSection.testRun, tab: 1),
              ),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Answered cases · in the Trash can'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaseCard extends StatefulWidget {
  const _CaseCard({
    super.key,
    required this.c,
    required this.r,
    required this.run,
    this.onFiled,
    this.number = 1,
    this.dragIndex,
    this.openNote = false,
    this.queueKeys,
  });
  final List<String>? queueKeys;
  final TestCase c;
  final CaseResult r;
  final TestRun run;

  /// Its place in its color (#1, #2…).
  final int number;

  /// Set when it can be dragged to a new place in its color.
  final int? dragIndex;
  final bool openNote;

  /// A ✗ with its note is done: let it leave the list.
  final VoidCallback? onFiled;

  @override
  State<_CaseCard> createState() => _CaseCardState();
}

/// Long-press [child] to drag its card (when it's in the queue list).
Widget _maybeDrag(int? index, Widget child) => index == null
    ? child
    : ReorderableDelayedDragStartListener(index: index, child: child);

class _CaseCardState extends State<_CaseCard>
    with SingleTickerProviderStateMixin {
  late final _note = TextEditingController(text: widget.r.note);
  late bool _open = widget.r.note.isNotEmpty || widget.openNote;

  /// Leaving: shrinks and fades before it goes to the Trash can.
  late final _leave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  Timer? _noteWait;

  @override
  void dispose() {
    if (_noteWait?.isActive ?? false) {
      _noteWait!.cancel();
      unawaited(widget.run.note(widget.c.id, _note.text));
    }
    _leave.dispose();
    _note.dispose();
    super.dispose();
  }

  /// A problem got a build: it leaves Testing (it's on Home now).
  void _decided(String where) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text('$where · see it on Home'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await widget.run.setInBatch(widget.c.id, false);
              await widget.run.planFor(widget.c.id, null);
            },
          ),
        ),
      );
  }

  Future<void> _file(Verdict v) async {
    final run = widget.run, id = widget.c.id;
    final messenger = ScaffoldMessenger.of(context);
    if (v.bad && widget.r.verdict != v) {
      await run.mark(id, v);
    }
    await _leave.forward();
    if (v == Verdict.works) await run.mark(id, v);
    widget.onFiled?.call();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 10),
          content: Text(
            v == Verdict.works
                ? 'Works ✓ · moved to the Trash can › Finished'
                : v == Verdict.partly
                ? 'Not quite filed · in the Trash can › Finished'
                : 'Problem filed · in the Trash can › Finished',
          ),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => run.mark(id, null),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = widget.c, r = widget.r;
    final list = c.checklist;
    final p = widget.run.priorityOf(c);
    final tint = switch (r.verdict) {
      Verdict.works => _ok,
      Verdict.partly => _meh,
      Verdict.problem => scheme.error,
      null => priorityColor(p),
    };
    Widget mark(Verdict v, IconData icon, String label, Color color) {
      final on = r.verdict == v;
      return Expanded(
        child: on
            ? FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: color),
                onPressed: () => widget.run.mark(c.id, null),
                icon: Icon(icon),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              )
            : OutlinedButton.icon(
                onPressed: () {
                  if (v == Verdict.works && r.verdict == null) {
                    _file(v);
                    return;
                  }
                  widget.run.mark(c.id, v);
                  if (v.bad) setState(() => _open = true);
                },
                icon: Icon(icon, color: color),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              ),
      );
    }

    final curve = CurvedAnimation(parent: _leave, curve: Curves.easeInBack);
    return SizeTransition(
      sizeFactor: ReverseAnimation(curve),
      child: FadeTransition(
        opacity: ReverseAnimation(_leave),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: BubbleCard(
            tint: tint,
            strength: r.verdict == null ? 0.5 : 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _maybeDrag(
                    widget.dragIndex,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Drag by the number to reorder within its color.
                        RankBadge(
                          number: widget.number,
                          priority: p,
                          dragIndex: widget.dragIndex,
                          onEdit: widget.queueKeys == null
                              ? null
                              : () => editQueuePlace(
                                  context,
                                  widget.run,
                                  c.id,
                                  widget.queueKeys!,
                                ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            c.title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton.filledTonal(
                          tooltip: 'Test it now',
                          onPressed: () => playCase(widget.run, c),
                          icon: const Icon(Icons.play_arrow_rounded),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Case options',
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          onSelected: (v) async {
                            if (v == 'edit') {
                              Navigator.of(context).push(CaseEditor.route(c));
                              return;
                            }
                            if (v == 'details') {
                              showDetailsSheet(
                                context,
                                widget.run,
                                itemKey: c.id,
                                priority: widget.run.priorityOf(c),
                                section: widget.run.sectionOfCase(c),
                                queue: widget.queueKeys == null
                                    ? null
                                    : (
                                        place: widget.number,
                                        keys: widget.queueKeys!,
                                      ),
                              );
                              return;
                            }
                            final messenger = ScaffoldMessenger.of(context);
                            final run = widget.run;
                            await run.trash(c.id);
                            messenger
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  persist: false,
                                  duration: const Duration(seconds: 10),
                                  content: const Text('Moved to the Trash can'),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () => run.restore(c.id),
                                  ),
                                ),
                              );
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'details',
                              child: Text('Priority, section, tags, queue'),
                            ),
                            if (c.mine)
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit case'),
                              ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete case'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (c.build > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        key: ValueKey('build-${c.id}'),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inventory_2_outlined,
                              size: 14,
                              color: scheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Build ${c.build}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: MetaRow(
                      run: widget.run,
                      itemKey: c.id,
                      priority: widget.run.priorityOf(c),
                      section: widget.run.sectionOfCase(c),
                      queue: widget.queueKeys == null
                          ? null
                          : (place: widget.number, keys: widget.queueKeys!),
                      extra: [
                        if (c.added != null) 'Added ${_day(c.added!)}',
                        if (c.mine) 'Yours',
                      ],
                    ),
                  ),
                  LinkedItems.forCase(run: widget.run, testCase: c),
                  if (c.why.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 18,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'What this checks: ${c.why}',
                              style: TextStyle(
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (c.idea != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: SourceLink(
                        store: StoreScope.of(context),
                        ideaKey: c.idea!,
                        label:
                            widget.run.suggestions
                                .where((x) => x.key == c.idea)
                                .firstOrNull
                                ?.from ??
                            'your idea',
                      ),
                    ),
                  const SizedBox(height: 4),
                  if (c.what.isNotEmpty && (c.steps.isNotEmpty || list.isEmpty))
                    Text(c.what),
                  if (list.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: r.ticked.length / list.length,
                              minHeight: 6,
                              color: _ok,
                              backgroundColor: scheme.surfaceContainerHigh,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${r.ticked.where((i) => i < list.length).length}/${list.length} steps',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    for (final (i, st) in list.indexed)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            widget.run.tickStep(c.id, i, !r.ticked.contains(i)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 36,
                                height: 32,
                                child: Checkbox(
                                  value: r.ticked.contains(i),
                                  activeColor: _ok,
                                  onChanged: (v) =>
                                      widget.run.tickStep(c.id, i, v ?? false),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    '${i + 1}. $st',
                                    style: TextStyle(
                                      decoration: r.ticked.contains(i)
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: r.ticked.contains(i)
                                          ? scheme.onSurfaceVariant
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 4),
                  if (c.expect.isNotEmpty)
                    Text(
                      'Expect: ${c.expect}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      mark(Verdict.works, Icons.check_rounded, 'Works', _ok),
                      const SizedBox(width: 6),
                      mark(
                        Verdict.partly,
                        Icons.remove_rounded,
                        'Not quite',
                        _meh,
                      ),
                      const SizedBox(width: 6),
                      mark(
                        Verdict.problem,
                        Icons.close_rounded,
                        'Problem',
                        scheme.error,
                      ),
                      IconButton(
                        tooltip: _open ? 'Hide notes' : 'Add notes',
                        onPressed: () => setState(() => _open = !_open),
                        icon: Icon(
                          r.note.isEmpty
                              ? Icons.sticky_note_2_outlined
                              : Icons.sticky_note_2_rounded,
                        ),
                      ),
                    ],
                  ),
                  if (_open)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        key: const ValueKey('case-note'),
                        controller: _note,
                        minLines: 2,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        // Saved once you pause, so typing stays smooth.
                        onChanged: (v) {
                          _noteWait?.cancel();
                          _noteWait = Timer(
                            const Duration(milliseconds: 400),
                            () => widget.run.note(c.id, v),
                          );
                        },
                        decoration: InputDecoration(
                          suffixIcon: micSuffix(context, _note),
                          hintText: r.verdict?.bad == true
                              ? 'What happened? What did you expect?'
                              : 'Notes',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  // A problem waits here until you send it or pick a build.
                  if (r.verdict?.bad == true &&
                      widget.onFiled != null &&
                      r.sentAt == null)
                    Container(
                      key: const ValueKey('problem-decide'),
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
                      decoration: BoxDecoration(
                        color: scheme.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Send it now, or put it in a build',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.error,
                            ),
                          ),
                          BatchButtons(
                            run: widget.run,
                            itemKey: c.id,
                            onDecided: (where) => _decided('In $where'),
                            onSendNow: () async {
                              final run = widget.run;
                              await run.addToBatch([c.id]);
                              if (!context.mounted) return;
                              await checkout(context, run, only: {c.id});
                            },
                          ),
                        ],
                      ),
                    ),
                  if (r.verdict != null && widget.onFiled == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Answered · in the Trash can › Finished. Tap your answer '
                        'again to test it again.',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (r.sentAt != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'In a report sent to Claude',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (!(r.verdict?.bad == true &&
                      widget.onFiled != null &&
                      r.sentAt == null))
                    BatchButtons(
                      run: widget.run,
                      itemKey: c.id,
                      sent: r.sentAt != null && r.verdict != null,
                      onSendNow: () async {
                        final run = widget.run;
                        if (r.sentAt != null && r.verdict != null) {
                          await run.unsend([c.id]);
                          return;
                        }
                        await run.addToBatch([c.id]);
                        if (!context.mounted) return;
                        await checkout(context, run, only: {c.id});
                      },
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

/// Write or edit your own test case: area, name, steps (as many lines as
/// you like), what should happen. A new case's text is kept as a draft
/// if you leave before saving.
class CaseEditor extends StatefulWidget {
  const CaseEditor({super.key, this.existing});
  final TestCase? existing;

  static Route<void> route([TestCase? c]) =>
      MaterialPageRoute(builder: (_) => CaseEditor(existing: c));

  @override
  State<CaseEditor> createState() => _CaseEditorState();
}

class _CaseEditorState extends State<CaseEditor> {
  late final TestRun _run = TestRun.shown(StoreScope.read(context));
  late final _area = _field('area', widget.existing?.area);
  late final _title = _field('title', widget.existing?.title);
  late final _steps = _field('steps', widget.existing?.what);
  late final _expect = _field('expect', widget.existing?.expect);
  final _titleFocus = FocusNode();
  final _stepsFocus = FocusNode();
  final _expectFocus = FocusNode();

  bool get _isNew => widget.existing == null;

  /// Priority, section and tags you pick here.
  late var _meta = widget.existing == null
      ? ItemMeta(
          priority: int.tryParse(_run.draft('case_prio')) ?? 3,
          section: _area.text.trim().isEmpty ? null : sectionOf(_area.text),
        )
      : _run.meta(widget.existing!.id);

  int get _prio => _meta.priority ?? widget.existing?.priority ?? 3;

  TextEditingController _field(String key, String? value) {
    final c = TextEditingController(text: value ?? _run.draft('case_$key'));
    if (_isNew) c.addListener(() => _run.setDraft('case_$key', c.text));
    return c;
  }

  @override
  void dispose() {
    for (final c in [_area, _title, _steps, _expect]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _stepsFocus.dispose();
    _expectFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return;
    final nav = Navigator.of(context);
    await _run.saveCase(
      id: widget.existing?.id,
      area: _area.text,
      title: _title.text,
      what: _steps.text,
      expect: _expect.text,
      meta: _meta.copyWith(priority: _prio),
    );
    if (_isNew) {
      for (final k in ['area', 'title', 'steps', 'expect', 'prio']) {
        await _run.setDraft('case_$k', '');
      }
    }
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New test case' : 'Edit test case'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ListenableBuilder(
              listenable: _title,
              builder: (context, _) => FilledButton(
                onPressed: _title.text.trim().isEmpty ? null : _save,
                child: const Text('Save'),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          if (_isNew)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'What you type is kept if you leave, until you save.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          TextField(
            controller: _title,
            focusNode: _titleFocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _stepsFocus.requestFocus(),
            decoration: InputDecoration(
              suffixIcon: micSuffix(context, _title),
              labelText: 'What to test',
              hintText: 'Scan a barcode with the flashlight on',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text('Priority', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          PriorityPicker(
            value: _prio,
            onChanged: (p) {
              setState(() => _meta = _meta.copyWith(priority: p));
              if (_isNew) _run.setDraft('case_prio', '$p');
            },
          ),
          const SizedBox(height: 14),
          Text('Source', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // The app's sections and yours, like New idea.
              for (final a in {
                if (_meta.section != null) _meta.section!,
                ..._run.allSections,
              })
                ChoiceChip(
                  key: ValueKey('case-section-$a'),
                  shape: const StadiumBorder(),
                  showCheckmark: false,
                  label: Text(a),
                  selected: (_meta.section ?? sectionOf(_area.text)) == a,
                  onSelected: (_) => setState(() {
                    _area.text = a;
                    _meta = _meta.copyWith(section: a);
                    if (_isNew) _run.setDraft('case_area', a);
                  }),
                ),
              ActionChip(
                key: const ValueKey('case-new-section'),
                shape: const StadiumBorder(),
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New source'),
                onPressed: () async {
                  final n = await newSection(context, _run);
                  if (n != null) {
                    setState(() {
                      _area.text = n;
                      _meta = _meta.copyWith(section: n);
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Tags', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in _meta.tags)
                InputChip(
                  shape: const StadiumBorder(),
                  label: Text('#$t'),
                  onDeleted: () => setState(
                    () => _meta = _meta.copyWith(
                      tags: [..._meta.tags]..remove(t),
                    ),
                  ),
                ),
              ActionChip(
                key: const ValueKey('case-add-tag'),
                shape: const StadiumBorder(),
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add a tag'),
                onPressed: () async {
                  final t = await pickTag(context, _run);
                  if (t != null && !_meta.tags.contains(t)) {
                    setState(
                      () => _meta = _meta.copyWith(tags: [..._meta.tags, t]),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SizedBox(height: 12),
          TextField(
            controller: _steps,
            focusNode: _stepsFocus,
            minLines: 5,
            maxLines: 14,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              suffixIcon: micSuffix(context, _steps),
              labelText: 'Steps',
              helperText: 'One per line: they become a checklist.',
              hintText:
                  '1. Open Food journal\n2. Tap + on Breakfast\n3. Tap the '
                  'scan button…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _expect,
            focusNode: _expectFocus,
            minLines: 2,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              suffixIcon: micSuffix(context, _expect),
              labelText: 'What should happen',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

/// One idea's page: the idea, more details, steps for Claude (one per
/// line), and screenshots or files to send with it. A new idea is kept
/// as a draft until added; an existing one saves as you type.
class IdeaEditor extends StatefulWidget {
  const IdeaEditor({
    super.key,
    this.ideaKey,
    this.bug = false,
    this.page,
    this.run,
  });

  /// The project it's for when opened from that project (its card or
  /// page): its builds, its chat (build 253). Null = the shown one.
  final TestRun? run;

  /// A new idea (or [bug]) for [run]'s project.
  static Route<void> forRun(TestRun run, {bool bug = false}) =>
      MaterialPageRoute(
        builder: (_) => IdeaEditor(run: run, bug: bug),
      );

  /// Where a new one was started from ("Shopping"): filed under it.
  final String? page;

  /// `task:12`, `idea:<id>`…; null for a new idea.
  final String? ideaKey;

  /// A new one is a bug report (else a new feature).
  final bool bug;

  static Route<void> route([String? key, bool bug = false]) =>
      MaterialPageRoute(
        builder: (_) => IdeaEditor(ideaKey: key, bug: bug),
      );

  /// A new idea or bug from "Idea or bug? Add it to Test Run" on [page].
  static Route<void> from(String page) =>
      MaterialPageRoute(builder: (_) => IdeaEditor(page: page));

  @override
  State<IdeaEditor> createState() => _IdeaEditorState();
}

class _IdeaEditorState extends State<IdeaEditor> {
  /// From a page's link: Calm Tasks unless you switch (For: …).
  late TestRun _run =
      widget.run ??
      (widget.page != null
          ? TestRun.of(StoreScope.read(context))
          : TestRun.shown(StoreScope.read(context)));

  /// The page it came from, for Calm Tasks only (other projects just
  /// get the suggestion).
  String? get _page => _run.projectId == null ? widget.page : null;

  Future<void> _switchProject() async {
    final store = StoreScope.read(context);
    final pick = await pickTestRunProject(
      context,
      current: _run.projectId,
      title: 'This idea is for…',
    );
    if (pick == null || !mounted) return;
    setState(
      () =>
          _run = pick < 0 ? TestRun.of(store) : TestRun.forProject(store, pick),
    );
  }

  final _vault = FileVault();
  bool get _isNew => widget.ideaKey == null;

  /// A new one can switch between feature and bug.
  late bool _bug = widget.bug;

  Suggestion? get _idea => _isNew
      ? null
      : _run.suggestions.where((s) => s.key == widget.ideaKey).firstOrNull;

  late final IdeaBrief _start = _isNew
      ? IdeaBrief(
          title: _run.draft('newidea_title'),
          details: _run.draft('newidea_details'),
          expect: _run.draft('newidea_expect'),
          now: _run.draft('newidea_now'),
          examples: _run.draft('newidea_examples'),
          areas: [
            for (final a in _run.draft('newidea_areas').split('\n'))
              if (a.isNotEmpty) a,
          ],
          steps: _run.draft('newidea_steps'),
          files: [
            for (final f in _run.draft('newidea_files').split('\n'))
              if (f.isNotEmpty) f,
          ],
        )
      : _run.brief(widget.ideaKey!);
  late List<String> _files = [..._start.files];

  late final _text = TextEditingController(
    text: _isNew ? _run.draft('newidea_text') : (_idea?.text ?? ''),
  );
  late final _details = TextEditingController(text: _start.details);
  late final _expect = TextEditingController(text: _start.expect);
  late final _nowText = TextEditingController(text: _start.now);
  late final _examples = TextEditingController(text: _start.examples);
  late List<String> _areas = [..._start.areas];

  void _setAreas(List<String> a) {
    setState(() => _areas = a);
    _save();
  }

  late final _title = TextEditingController(text: _start.title);
  late final _steps = TextEditingController(text: _start.steps);

  bool get _typed => _isNew || widget.ideaKey!.startsWith('idea:');

  /// The idea as a numbered list, one line each, as many as you like.
  late final List<TextEditingController> _lines = [
    for (final l in _text.text.split('\n')) TextEditingController(text: l),
  ];
  final List<FocusNode> _lineFocus = [];

  FocusNode _focusAt(int i) {
    while (_lineFocus.length <= i) {
      _lineFocus.add(FocusNode());
    }
    return _lineFocus[i];
  }

  void _linesChanged() {
    final v = [
      for (final c in _lines)
        if (c.text.trim().isNotEmpty) c.text.trim(),
    ].join('\n');
    if (v != _text.text) _text.text = v;
    if (!_isNew && v.isNotEmpty) _saveSoon();
  }

  /// Typing saves once you pause (not on every key), so it stays smooth.
  Timer? _wait;
  void _saveSoon() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 400), _flush);
  }

  Future<void> _flush() async {
    _wait?.cancel();
    if (!_isNew && _text.text.trim().isNotEmpty) {
      final now = _run.suggestions
          .where((s) => s.key == widget.ideaKey)
          .firstOrNull;
      if (now != null && now.text != _text.text.trim()) {
        await _run.renameIdea(widget.ideaKey!, _text.text);
      }
    }
    await _save();
  }

  void _addLine([int? after]) {
    final i = after == null ? _lines.length : after + 1;
    setState(() => _lines.insert(i, TextEditingController()));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focusAt(i).requestFocus(),
    );
  }

  void _removeLine(int i) {
    setState(() => _lines.removeAt(i).dispose());
    _linesChanged();
  }

  Widget _lineList(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('The idea', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        for (final (i, c) in _lines.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${i + 1}.',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    key: ValueKey('idea-line-$i'),
                    controller: c,
                    focusNode: _focusAt(i),
                    textCapitalization: TextCapitalization.sentences,
                    // Wraps and grows to show the whole line; Enter
                    // still starts the next one.
                    minLines: 1,
                    maxLines: null,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _linesChanged(),
                    onSubmitted: (_) => _addLine(i),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: i == 0
                          ? (_bug
                                ? 'What goes wrong'
                                : 'Let me sort plants by room')
                          : 'And…',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'Remove line',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => _removeLine(i),
                  ),
              ],
            ),
          ),
        TextButton.icon(
          key: const ValueKey('idea-add-line'),
          onPressed: _addLine,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add another'),
        ),
      ],
    );
  }

  /// Finish it: Add to build ▾ (pick which), Send now, or Save.
  Widget _topButtons() => ListenableBuilder(
    listenable: _text,
    builder: (context, _) => IdeaFinishButtons(
      run: _run,
      enabled: _text.text.trim().isNotEmpty,
      color: _bug ? bugGreen : null,
      onBuild: (b) => _add(build: b, inBuild: b == null),
      onSend: () => _add(send: true),
      onSave: _add,
    ),
  );

  /// A new idea's priority, section, tags, place in the queue and
  /// whether it goes in the next build (kept as a draft).
  late var _meta = ItemMeta.fromJson(
    _isNew ? _decode(_run.draft('newidea_meta')) : null,
  );
  late int? _place = int.tryParse(_run.draft('newidea_place'));
  late final bool _inBuild = _run.draft('newidea_build') == '1';

  static Object? _decode(String s) {
    try {
      return s.isEmpty ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  List<String> get _ideaQueue => [
    for (final x in _run.inQueue(
      [
        for (final x in _run.suggestions)
          if (x.sentAt == null && x.caseId == null && !_run.isTrashed(x.key)) x,
      ],
      key: (x) => x.key,
      priority: _run.ideaPriority,
    ))
      x.key,
  ];

  void _setMeta(ItemMeta m) {
    setState(() => _meta = m);
    _run.setDraft('newidea_meta', jsonEncode(m.toJson()));
  }

  IdeaBrief get _brief => IdeaBrief(
    title: _title.text.trim(),
    details: _details.text,
    steps: _steps.text,
    files: _files,
    expect: _expect.text.trim(),
    now: _nowText.text.trim(),
    examples: _examples.text.trim(),
    areas: _areas,
  );

  Future<void> _save() async {
    if (_isNew) {
      await _run.setDraft('newidea_text', _text.text);
      await _run.setDraft('newidea_title', _title.text);
      await _run.setDraft('newidea_details', _details.text);
      await _run.setDraft('newidea_expect', _expect.text);
      await _run.setDraft('newidea_now', _nowText.text);
      await _run.setDraft('newidea_examples', _examples.text);
      await _run.setDraft('newidea_areas', _areas.join('\n'));
      await _run.setDraft('newidea_steps', _steps.text);
      await _run.setDraft('newidea_files', _files.join('\n'));
    } else {
      await _run.saveBrief(widget.ideaKey!, _brief);
    }
  }

  Future<void> _add({
    bool send = false,
    int? build,
    bool inBuild = false,
  }) async {
    final nav = Navigator.of(context);
    final queue = _ideaQueue;
    final key = await _run.addIdea(
      _text.text,
      brief: _brief,
      bug: _bug,
      page: _page,
    );
    if (key == null) return;
    await _run.setMeta(
      key,
      _page != null && _meta.section == null
          ? _meta.copyWith(section: sectionOf(_page!))
          // Other projects have no Calm Tasks pages: Source is N/A.
          : _run.projectId != null && _meta.section == null
          ? _meta.copyWith(section: naSource)
          : _meta,
    );
    final place = _place ?? queue.length + 1;
    if (place <= queue.length) {
      await _run.moveToPlace(key, place, [...queue, key]);
    }
    if (_inBuild || inBuild) await _run.setInBatch(key, true);
    if (build != null) await _run.planFor(key, build);
    for (final k in [
      'text',
      'title',
      'details',
      'expect',
      'now',
      'examples',
      'areas',
      'steps',
      'files',
      'meta',
      'place',
      'build',
    ]) {
      await _run.setDraft('newidea_$k', '');
    }
    if (send && mounted) {
      final idea = _run.suggestions.where((x) => x.key == key).firstOrNull;
      if (idea != null) await sendIdeas(context, _run, [idea]);
    }
    nav.pop();
  }

  Future<void> _attach({bool photos = false}) async {
    final picked = await _vault.pickTestRunFiles(photos: photos);
    if (picked.isEmpty || !mounted) return;
    setState(() => _files = [..._files, ...picked]);
    await _save();
  }

  /// A picture you copied (a screenshot, an image from the web…).
  Future<void> _paste() async {
    final messenger = ScaffoldMessenger.of(context);
    final p = await _vault.pasteTestRunFile();
    if (!mounted) return;
    if (p == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No picture on the clipboard. Copy one first.'),
        ),
      );
      return;
    }
    setState(() => _files = [..._files, p]);
    await _save();
  }

  Future<void> _detach(String path) async {
    setState(() => _files = [..._files]..remove(path));
    await _save();
    await _vault.deleteAll([path]);
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_details, _steps, _title, _expect, _nowText, _examples]) {
      c.addListener(_saveSoon);
    }
    if (_isNew) _text.addListener(_saveSoon);
    if (_isNew) _offerDraft();
  }

  /// Last time's unsent words: ask before carrying on with them.
  DraftOffer? _offer;
  void _offerDraft() {
    const keys = [
      'newidea_text',
      'newidea_title',
      'newidea_details',
      'newidea_expect',
      'newidea_now',
      'newidea_examples',
    ];
    final parts = {
      for (final k in keys)
        if (_run.draft(k).trim().isNotEmpty) k: _run.draft(k),
    };
    final continued = draftsToFill.remove('newidea_text');
    for (final k in keys) {
      draftsToFill.remove(k);
    }
    if (parts.isEmpty || continued) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _offer = offerDraft(
        context,
        preview: parts.values.map((v) => v.trim()).join(' · '),
        onYes: () {},
        onNo: () async {
          await DraftBox(StoreScope.read(context)).add(parts);
          _wait?.cancel();
          setState(() {
            for (final c in [
              _text,
              _title,
              _details,
              _steps,
              _expect,
              _nowText,
              _examples,
            ]) {
              c.clear();
            }
            _areas = [];
            for (final c in _lines) {
              c.dispose();
            }
            _lines
              ..clear()
              ..add(TextEditingController());
            _files = [];
          });
          await _save();
        },
      );
    });
  }

  List<Widget> _newDetails(BuildContext context) {
    final theme = Theme.of(context);
    final total = _ideaQueue.length + 1;
    final place = (_place ?? total).clamp(1, total);
    final sec =
        _meta.section ??
        (_run.projectId != null
            ? naSource
            : widget.page != null
            ? sectionOf(widget.page!)
            : 'Test Run');
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Text(t, style: theme.textTheme.titleSmall),
    );
    return [
      label('Priority'),
      PriorityPicker(
        value: _meta.level ?? 5,
        idea: true,
        onChanged: (p) => _setMeta(_meta.withLevel(p)),
      ),
      label('Source'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final x in {sec, ..._run.allSections})
            ChoiceChip(
              shape: const StadiumBorder(),
              showCheckmark: false,
              label: Text(x),
              selected: x == sec,
              onSelected: (_) => _setMeta(_meta.copyWith(section: x)),
            ),
          ActionChip(
            key: const ValueKey('idea-new-section'),
            shape: const StadiumBorder(),
            avatar: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New source'),
            onPressed: () async {
              final n = await newSection(context, _run);
              if (n != null) _setMeta(_meta.copyWith(section: n));
            },
          ),
        ],
      ),
      label('Tags'),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final t in _meta.tags)
            InputChip(
              shape: const StadiumBorder(),
              label: Text('#$t'),
              onDeleted: () =>
                  _setMeta(_meta.copyWith(tags: [..._meta.tags]..remove(t))),
            ),
          ActionChip(
            key: const ValueKey('idea-add-tag'),
            shape: const StadiumBorder(),
            avatar: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add a tag'),
            onPressed: () async {
              final t = await pickTag(context, _run);
              if (t != null && !_meta.tags.contains(t)) {
                _setMeta(_meta.copyWith(tags: [..._meta.tags, t]));
              }
            },
          ),
        ],
      ),
      label('Place in queue'),
      QueueStepper(
        place: place,
        total: total,
        onChanged: (n) {
          setState(() => _place = n);
          _run.setDraft('newidea_place', '$n');
        },
      ),
    ];
  }

  @override
  void dispose() {
    _offer?.close();
    if (_wait?.isActive ?? false) unawaited(_flush());
    for (final c in [
      _text,
      _details,
      _steps,
      _title,
      _expect,
      _nowText,
      _examples,
      ..._lines,
    ]) {
      c.dispose();
    }
    for (final f in _lineFocus) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final idea = _idea;
    return RunTheme(
      run: _run,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isNew ? (_bug ? 'Bug report' : 'New feature') : 'Suggestion',
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _isNew
                  ? ListenableBuilder(
                      listenable: _text,
                      // Same look as the button that opened it.
                      builder: (context, _) => FilledButton.icon(
                        key: const ValueKey('idea-add'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _bug ? bugGreen : null,
                          foregroundColor: _bug ? Colors.white : null,
                        ),
                        onPressed: _text.text.trim().isEmpty ? null : _add,
                        icon: Icon(
                          _bug
                              ? Icons.bug_report_outlined
                              : Icons.lightbulb_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Save'),
                      ),
                    )
                  : FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Done'),
                    ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            if (idea?.caseId != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: BubbleCard(
                  tint: _ok,
                  child: const ListTile(
                    leading: Icon(Icons.task_alt_rounded, color: _ok),
                    title: Text('Claude made this a test case'),
                    subtitle: Text('Find it in the Testing tab.'),
                  ),
                ),
              ),
            TextField(
              key: const ValueKey('idea-title'),
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _title),
                labelText: 'Title',
                hintText: 'Places shortcut in address boxes',
                helperText: 'A few words. Shown bold on the card.',
                border: OutlineInputBorder(),
              ),
            ),
            if (_isNew &&
                testRunProjects(StoreScope.of(context)).isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  key: const ValueKey('idea-for'),
                  shape: const StadiumBorder(),
                  avatar: runIcon(
                    StoreScope.of(context),
                    _run.projectId,
                    size: 18,
                  ),
                  label: Text('For: ${_run.appName}'),
                  onPressed: _switchProject,
                ),
              ),
            ],
            if (_isNew && widget.page != null) ...[
              const SizedBox(height: 10),
              if (_page != null)
                Text(
                  'From ${widget.page}',
                  key: const ValueKey('idea-from'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              const SizedBox(height: 8),
              KindToggle(bug: _bug, onChanged: (b) => setState(() => _bug = b)),
            ],
            if (_isNew) ...[const SizedBox(height: 12), _topButtons()],
            if (idea != null)
              ListenableBuilder(
                listenable: _run,
                builder: (context, _) {
                  final i = _idea ?? idea;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      MetaRow(
                        run: _run,
                        itemKey: i.key,
                        priority: _run.ideaPriority(i),
                        section: _run.ideaSection(i),
                        queue: i.sentAt == null && _ideaQueue.contains(i.key)
                            ? (
                                place: _ideaQueue.indexOf(i.key) + 1,
                                keys: _ideaQueue,
                              )
                            : null,
                        extra: const [],
                      ),
                      const SizedBox(height: 10),
                      KindToggle(
                        bug: _run.isBugIdea(i),
                        onChanged: (b) => _run.setIdeaBug(i.key, b),
                      ),
                      LinkedItems.idea(run: _run, idea: i),
                      if (i.caseId == null)
                        BatchButtons(
                          run: _run,
                          itemKey: i.key,
                          sent: i.sentAt != null,
                          onSendNow: () => i.sentAt == null
                              ? sendIdeas(context, _run, [i])
                              : _run.markSent([i.key], sent: false),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 12),
            if (_typed)
              _lineList(context)
            else
              BubbleCard(
                child: ListTile(
                  title: Text(idea?.text ?? ''),
                  subtitle: Text(
                    'From: ${idea?.from ?? ''} · edit it there, or take '
                    '#testrun off to remove it',
                  ),
                ),
              ),
            // A bug: what's happening now. Any idea: what you expect.
            if ((_isNew ? _bug : (idea != null && _run.isBugIdea(idea))) ||
                _nowText.text.isNotEmpty) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('idea-now'),
                controller: _nowText,
                minLines: 2,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  suffixIcon: micSuffix(context, _nowText),
                  labelText: 'What’s happening now',
                  hintText: 'What happens that shouldn’t…',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('idea-expect'),
              controller: _expect,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _expect),
                labelText: 'What I expect',
                hintText: 'How it should work when it’s done…',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('idea-examples'),
              controller: _examples,
              minLines: 2,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _examples),
                labelText: 'Examples',
                hintText: 'Like how another app does it, a case to try…',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            AreasPicker(areas: _areas, onChanged: _setAreas),
            const SizedBox(height: 12),
            TextField(
              controller: _details,
              minLines: 3,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                suffixIcon: micSuffix(context, _details),
                labelText: 'Notes',
                hintText: 'Anything else: why, where, what bugs you now…',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            if (_isNew) ..._newDetails(context),
            const SizedBox(height: 18),
            Text(
              'Screenshots and files',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'They go along when you send this idea to Claude.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 10),
            if (_files.isNotEmpty)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final f in _files)
                    _Attachment(
                      path: f,
                      onOpen: () => _vault.open(f),
                      onRemove: () => _detach(f),
                    ),
                ],
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _attach(photos: true),
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Screenshot'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _attach,
                    icon: const Icon(Icons.attach_file_rounded),
                    label: const Text('File'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('idea-paste'),
                    onPressed: _paste,
                    icon: const Icon(Icons.content_paste_rounded),
                    label: const Text('Paste'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Attachment extends StatelessWidget {
  const _Attachment({
    required this.path,
    required this.onOpen,
    required this.onRemove,
  });

  final String path;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = path.split('/').last.replaceFirst(RegExp(r'^\d+_'), '');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 92,
              height: 92,
              color: scheme.surfaceContainerHigh,
              child: _isImage(path)
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    )
                  : Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.insert_drive_file_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Material(
            color: scheme.inverseSurface,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: Tooltip(
                message: 'Remove $name',
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: scheme.onInverseSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

String _day(DateTime d) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${m[d.month - 1]} ${d.day}';
}

/// Which parts of the app a change should touch: "All relevant areas"
/// (nothing picked) or any pages, as pills.
class AreasPicker extends StatelessWidget {
  const AreasPicker({super.key, required this.areas, required this.onChanged});
  final List<String> areas;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Areas affected', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 2),
        Text(
          'Where this change should apply.',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilterChip(
              key: const ValueKey('area-all'),
              shape: const StadiumBorder(),
              label: const Text('All relevant areas'),
              selected: areas.isEmpty,
              onSelected: (_) => onChanged(const []),
            ),
            for (final a in appSections)
              FilterChip(
                key: ValueKey('area-$a'),
                shape: const StadiumBorder(),
                label: Text(a),
                selected: areas.contains(a),
                onSelected: (on) => onChanged(
                  on ? [...areas, a] : [...areas.where((x) => x != a)],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
