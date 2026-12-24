import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/build_progress.dart';
import '../../platform/build_watch.dart';
import '../update_scope.dart';

import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../../core/update_info.dart';
import '../widgets/bubble_card.dart';
import 'test_run_bits.dart';
import 'test_run_screen.dart';
import '../search/search_screen.dart';
import '../projects/vibe_panel.dart' show VibePanel;
import '../projects/app_standards_ui.dart';
import '../../data/vibe_sync.dart';
import '../store_scope.dart';
import 'build_verdict.dart';
import '../widgets/update_controls.dart';

const _ok = Color(0xFF3DA35D);
const _bad = Color(0xFFD9534F);
const _meh = Color(0xFFE0A21E);

/// The next build's number for labels ("build 111"), or "the next build".
/// The next build as GitHub's runs show it (0 until they're fetched).
final buildsFromRuns = ValueNotifier<int>(0);
DateTime? _runsAt;

/// Fetches the runs list (at most every 2 minutes) to know which build
/// is next.
Future<void> refreshNextBuild() async {
  final f = BuildTracker.fetch ?? (appBuild > 0 ? fetchBuildRuns : null);
  final now = DateTime.now();
  if (f == null ||
      (_runsAt != null && now.difference(_runsAt!).inMinutes < 2)) {
    return;
  }
  _runsAt = now;
  final r = await f();
  if (r != null) buildsFromRuns.value = nextBuildFromRuns(r);
}

/// Tests set this to act like an installed build.
@visibleForTesting
int? debugAppBuild;

/// The build the cart will come in.
int nextBuildNumber(TestRun run) => run.projectId != null
    ? run.currentBuild + 1
    : run.nextBuild(debugAppBuild ?? appBuild, fromRuns: buildsFromRuns.value);

String nextBuildLabel(TestRun run) {
  final n = nextBuildNumber(run);
  return n == 0 ? 'the next build' : 'build $n';
}

/// Sends the whole cart (or [only] these keys) in one message, marks
/// them sent and empties them out of the cart, with Undo.
Future<void> checkout(
  BuildContext context,
  TestRun run, {
  Set<String>? only,
}) async {
  final items = run.batchItems;
  final ideas = [
    for (final s in items.ideas)
      if (only == null || only.contains(s.key)) s,
  ];
  final cases = [
    for (final c in items.cases)
      if (only == null || only.contains(c.id)) c,
  ];
  if (ideas.isEmpty && cases.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final results = run.results;
  final text = batchReport(
    ideas: ideas,
    cases: cases,
    results: results,
    app: run.appName,
    build: run.currentBuild,
    next: nextBuildNumber(run),
    isBug: run.isBugIdea,
    about: (x) => [
      'Source: ${run.ideaSection(x)}',
      'Priority: ${priorityName(run.ideaPriority(x))}',
      if (run.tagsOf(x.key).isNotEmpty)
        'Tags: ${[for (final t in run.tagsOf(x.key)) '#$t'].join(' ')}',
    ].join(' · '),
  );
  final files = [for (final s in ideas) ...s.brief.files];
  await sendToClaude(context, text, files: files, run: run);
  await run.noteSentFor(nextBuildNumber(run));
  final ideaKeys = [for (final s in ideas) s.key];
  final caseIds = [for (final c in cases) c.id];
  // Logged under its build with the time, so it's never lost.
  final record = await run.recordSend(
    build: nextBuildNumber(run),
    ideas: ideaKeys,
    cases: caseIds,
    text: text,
    files: files,
  );
  final all = [...ideaKeys, ...caseIds];
  await run.markSent(ideaKeys);
  final moved = await run.markReportSent(only: caseIds.toSet());
  await run.dropFromBatch(all);
  final n = all.length;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text('Sent $n item${n == 1 ? '' : 's'} to Claude ✓'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await run.markSent(ideaKeys, sent: false);
            await run.unsend(moved);
            await run.addToBatch(all);
            await run.forgetSend(record);
          },
        ),
      ),
    );
}

/// Under every idea and case card: put it in the next build, or send
/// The next build and the three after it (builds go up by two).
List<int> buildChoices(TestRun run) {
  final n = nextBuildNumber(run);
  return n == 0 ? const [] : [n, n + 2, n + 4, n + 6];
}

/// Under every idea and case card: put it in the next build (or a later
/// one, from ▾), or send it now. [onDecided] runs after either.
class BatchButtons extends StatelessWidget {
  const BatchButtons({
    super.key,
    required this.run,
    required this.itemKey,
    required this.onSendNow,
    this.sent = false,
    this.onDecided,
  });
  final TestRun run;
  final String itemKey;
  final VoidCallback onSendNow;
  final void Function(String where)? onDecided;

  /// Already sent: Send now becomes "Sent · unsend".
  final bool sent;

  Future<void> _put(int? build, {bool next = false}) async {
    if (next) {
      await run.setInBatch(itemKey, true);
    } else {
      await run.planFor(itemKey, build);
      if (build == null) await run.setInBatch(itemKey, false);
    }
    if (build != null || next) {
      onDecided?.call(next ? nextBuildLabel(run) : 'build $build');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final inIt = run.inBatch(itemKey);
    final later = run.plannedFor(itemKey);
    final label = nextBuildLabel(run).replaceFirst('the ', '');
    final choices = buildChoices(run);
    final small = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: const StadiumBorder(),
    );
    final main = sent
        ? const SizedBox.shrink()
        : inIt || later != null
        ? FilledButton.tonalIcon(
            key: ValueKey('in-$later'),
            style: small,
            onPressed: () => _put(null),
            icon: Icon(
              later == null
                  ? Icons.playlist_add_check_rounded
                  : Icons.event_repeat_rounded,
            ),
            label: Text(
              later == null ? 'In $label' : 'For build $later',
              overflow: TextOverflow.ellipsis,
            ),
          )
        : OutlinedButton.icon(
            key: const ValueKey('out'),
            style: small,
            onPressed: () => _put(null, next: true),
            icon: const Icon(Icons.playlist_add_rounded),
            label: Text('Add to $label', overflow: TextOverflow.ellipsis),
          );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => ScaleTransition(
                scale: Tween(begin: 0.92, end: 1.0).animate(a),
                child: FadeTransition(opacity: a, child: c),
              ),
              child: main,
            ),
          ),
          if (!sent && choices.length > 1)
            PopupMenuButton<int>(
              key: ValueKey('later-$itemKey'),
              tooltip: 'Pick a build',
              icon: const Icon(Icons.arrow_drop_down_rounded),
              onSelected: (b) => b == 0
                  ? _put(null)
                  : b == choices.first
                  ? _put(null, next: true)
                  : _put(b),
              itemBuilder: (_) => [
                for (final (i, b) in choices.indexed)
                  CheckedPopupMenuItem(
                    value: b,
                    checked: i == 0 ? inIt : later == b,
                    child: Text(i == 0 ? 'Build $b · next' : 'Build $b'),
                  ),
                if (inIt || later != null) ...[
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 0, child: Text('Take it out')),
                ],
              ],
            ),
          const SizedBox(width: 4),
          sent
              ? TextButton.icon(
                  style: small,
                  onPressed: onSendNow,
                  icon: const Icon(Icons.mark_email_read_rounded, color: _ok),
                  label: const Text('Sent · unsend'),
                )
              : TextButton.icon(
                  style: small.copyWith(
                    foregroundColor: WidgetStatePropertyAll(scheme.primary),
                  ),
                  onPressed: onSendNow,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('Send now'),
                ),
        ],
      ),
    );
  }
}

/// Test Run › Home: the next build's cart (what goes to Claude, sorted
/// into features, bug fixes, problems and what worked) and the changelog.
class TestRunHome extends StatelessWidget {
  const TestRunHome({super.key, required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = run.batchItems;
    final results = run.results;
    bool bug(Suggestion s) => s.bug || run.ideaPriority(s) == 4;
    Verdict? v(TestCase c) => results[c.id]?.verdict;
    final features = [
      for (final s in items.ideas)
        if (!bug(s)) s,
    ];
    final bugs = [
      for (final s in items.ideas)
        if (bug(s)) s,
    ];
    final bad = [
      for (final c in items.cases)
        if (v(c)?.bad == true) c,
    ];
    final ok = [
      for (final c in items.cases)
        if (v(c) == Verdict.works) c,
    ];
    final again = [
      for (final c in items.cases)
        if (v(c) == null) c,
    ];
    final total = items.ideas.length + items.cases.length;
    final next = nextBuildNumber(run);
    final store = StoreScope.of(context);
    final ownId = VibeSync.of(store).links[ownRepo];
    final panelId =
        run.projectId ??
        (ownId != null && store.index.list(ownId) != null ? ownId : null);

    Widget ideaRow(Suggestion s) => _CartRow(
      color: priorityColor(run.ideaPriority(s)),
      title: ideaTitle(s),
      sub: [
        run.ideaSection(s),
        if (s.brief.stepList.isNotEmpty) '${s.brief.stepList.length} steps',
        if (s.brief.files.isNotEmpty)
          '${s.brief.files.length} file${s.brief.files.length == 1 ? '' : 's'}',
      ].join(' · '),
      onTap: () => Navigator.of(context).push(IdeaEditor.route(s.key)),
      onRemove: () => run.setInBatch(s.key, false),
    );
    Widget caseRow(TestCase c, {bool note = false}) {
      final n = results[c.id]?.note.trim() ?? '';
      return _CartRow(
        color: priorityColor(run.priorityOf(c)),
        title: c.title,
        sub: note && n.isNotEmpty
            ? '“$n”'
            : [c.area, if (c.build > 0) 'build ${c.build}'].join(' · '),
        onTap: () =>
            Navigator.of(context)
                .push(TestRunScreen.route(tab: 2, focus: c.id)),
        onRemove: () => run.setInBatch(c.id, false),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      children: [
        // Calm Tasks: your build and the same update controls as
        // Settings (build 213).
        if (run.projectId == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: UpdateControls(key: ValueKey('testrun-update')),
          ),
        // The upcoming build and the checkout.
        BubbleCard(
          tint: scheme.primary,
          strength: 0.9,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'NEXT BUILD',
                  style: theme.textTheme.labelMedium?.copyWith(
                    letterSpacing: 1.2,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      next == 0 ? 'Next' : '#$next',
                      key: const ValueKey('next-build'),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          run.projectId != null
                              ? (run.currentBuild == 0
                                    ? 'No builds published yet'
                                    : 'Newest: build ${run.currentBuild}')
                              : appBuild == 0
                              ? 'Development build'
                              : "You're on build $appBuild",
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                ),
                // Calm Tasks gets the same GitHub panel as your other
                // projects once its project is linked (build 213).
                if (panelId == null)
                  const BuildTracker()
                else ...[
                  VibePanel(listId: panelId, dense: true),
                  if (run.currentBuild > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Builder(
                        builder: (context) {
                          final b = run.currentBuild;
                          final v = run.buildVerdict(b);
                          return OutlinedButton.icon(
                            key: const ValueKey('project-build-verdict'),
                            onPressed: () => showBuildVerdict(
                              context,
                              run: run,
                              build: b,
                              listId: panelId,
                            ),
                            icon: v == null
                                ? const Icon(Icons.fact_check_outlined)
                                : buildVerdictMark(v),
                            label: Text(
                              v == null
                                  ? 'How did build $b go?'
                                  : 'Build $b: ${switch (v.verdict) {
                                      Verdict.works => 'works',
                                      Verdict.partly => 'not quite',
                                      Verdict.problem => 'failed',
                                    }}${v.tags.isEmpty ? '' : ' · ${v.tags.join(', ')}'}',
                            ),
                          );
                        },
                      ),
                    ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Count(
                      Icons.auto_awesome_rounded,
                      features.length,
                      'features',
                      one: 'feature',
                    ),
                    _Count(
                      Icons.bug_report_rounded,
                      bugs.length,
                      'bug fixes',
                      one: 'bug fix',
                    ),
                    _Count(
                      Icons.close_rounded,
                      bad.length,
                      'to fix',
                      color: _bad,
                    ),
                    _Count(
                      Icons.check_rounded,
                      ok.length,
                      'worked',
                      color: _ok,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('checkout'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: total == 0 ? null : () => checkout(context, run),
                  icon: const Icon(Icons.send_rounded),
                  label: Text(
                    total == 0
                        ? 'Nothing to send yet'
                        : 'Send $total to Claude',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (total == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 4),
            child: Text(
              'Tap “Add to ${nextBuildLabel(run).replaceFirst('the ', '')}” on an '
              'idea or case to put it here. Your Works and Problem answers '
              'come here by themselves.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        _CartSection(
          icon: Icons.auto_awesome_rounded,
          title: 'New features',
          rows: [for (final s in features) ideaRow(s)],
        ),
        _CartSection(
          icon: Icons.bug_report_rounded,
          title: 'Bug fixes',
          color: priorityColor(4),
          rows: [for (final s in bugs) ideaRow(s)],
        ),
        _CartSection(
          icon: Icons.close_rounded,
          title: 'Problems to fix',
          color: _bad,
          rows: [for (final c in bad) caseRow(c, note: true)],
        ),
        _CartSection(
          icon: Icons.replay_rounded,
          title: 'Look at again',
          rows: [for (final c in again) caseRow(c, note: true)],
        ),
        _CartSection(
          icon: Icons.check_rounded,
          title: 'Worked',
          color: _ok,
          rows: [for (final c in ok) caseRow(c, note: true)],
        ),
        if (run.later.isNotEmpty) ...[
          const SizedBox(height: 22),
          _Later(run: run),
        ],
        if (run.sends.isNotEmpty) ...[
          const SizedBox(height: 22),
          SentLog(run: run),
        ],
        const SizedBox(height: 22),
        const StandardsAcrossApps(),
        const SizedBox(height: 22),
        _Queue(run: run),
        const SizedBox(height: 22),
        _Changelog(run: run),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.icon, this.n, this.label, {this.color, this.one});
  final String? one;
  final IconData icon;
  final int n;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: n == 0 ? 0.45 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: c),
            const SizedBox(width: 4),
            Text(
              '$n ${n == 1 ? (one ?? label) : label}',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartSection extends StatelessWidget {
  const _CartSection({
    required this.icon,
    required this.title,
    required this.rows,
    this.color,
  });
  final IconData icon;
  final String title;
  final List<Widget> rows;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: c),
                const SizedBox(width: 6),
                Text(
                  '${title.toUpperCase()} · ${rows.length}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          BubbleCard(
            tint: c,
            strength: 0.4,
            child: Column(children: rows),
          ),
        ],
      ),
    );
  }
}

/// LATER BUILDS: what's saved for the builds after the next one, one
/// small folding group per build. Each joins the cart when its build is
/// next.
class _Later extends StatelessWidget {
  const _Later({required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final later = run.later;
    return Column(
      key: const ValueKey('later-builds'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Icon(Icons.event_repeat_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'LATER BUILDS',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        for (final e in later.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: BubbleCard(
              tint: scheme.primary,
              strength: 0.3,
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: ValueKey('later-${e.key}'),
                  shape: const Border(),
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: scheme.primaryContainer,
                    child: Text(
                      '${e.key}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  title: Text(
                    'Build ${e.key}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    [
                      if (e.value.ideas.isNotEmpty)
                        '${e.value.ideas.length} suggestion${e.value.ideas.length == 1 ? '' : 's'}',
                      if (e.value.cases.isNotEmpty)
                        '${e.value.cases.length} case${e.value.cases.length == 1 ? '' : 's'}',
                    ].join(' · '),
                  ),
                  childrenPadding: const EdgeInsets.only(bottom: 6),
                  children: [
                    for (final s in e.value.ideas)
                      _CartRow(
                        color: priorityColor(run.ideaPriority(s)),
                        title: ideaTitle(s),
                        sub: run.ideaSection(s),
                        onTap: () =>
                            Navigator.of(context).push(IdeaEditor.route(s.key)),
                        onRemove: () => run.planFor(s.key, null),
                      ),
                    for (final c in e.value.cases)
                      _CartRow(
                        color: priorityColor(run.priorityOf(c)),
                        title: c.title,
                        sub: [
                          c.area,
                          if ((run.results[c.id]?.note ?? '').trim().isNotEmpty)
                            '“${run.results[c.id]!.note.trim()}”',
                        ].join(' · '),
                        onTap: () =>
                            Navigator.of(context)
                                .push(TestRunScreen.route(tab: 2, focus: c.id)),
                        onRemove: () => run.planFor(c.id, null),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.color,
    required this.title,
    required this.sub,
    required this.onTap,
    required this.onRemove,
  });
  final Color color;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outlineVariant),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Take out of this build',
              onPressed: onRemove,
              icon: Icon(
                Icons.remove_circle_outline_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What each build changed (its cases), with how your testing went:
/// ✓ worked, ✗ try again, ○ not tested yet. "Try again" lists every ✗.
class _Changelog extends StatelessWidget {
  const _Changelog({required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final results = run.results;
    final byBuild = <int, List<TestCase>>{};
    for (final c in run.cases) {
      if (c.build > 0) (byBuild[c.build] ??= []).add(c);
    }
    final builds = byBuild.keys.toList()..sort((a, b) => b.compareTo(a));
    final retry = [
      for (final c in run.cases)
        if (results[c.id]?.verdict?.bad == true) c,
    ];
    void open(TestCase c) =>
        Navigator.of(context).push(TestRunScreen.route(tab: 2, focus: c.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'CHANGELOG',
                  style: theme.textTheme.labelLarge?.copyWith(
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              // Same search as everywhere, only the changelog (#changelog).
              IconButton(
                key: const ValueKey('changelog-search'),
                tooltip: 'Search the changelog',
                icon: const Icon(Icons.search_rounded),
                onPressed: () =>
                    Navigator.of(context)
                        .push(SearchScreen.route(initial: '#changelog ')),
              ),
            ],
          ),
        ),
        if (retry.isNotEmpty) ...[
          _Fold(
            run: run,
            id: 'retry',
            icon: Icons.replay_rounded,
            color: _bad,
            title: 'Try again',
            count: retry.length,
            child: BubbleCard(
              tint: _bad,
              strength: 0.6,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in retry)
                      _LogLine(
                        v: run.results[c.id]?.verdict ?? Verdict.problem,
                        title: c.title,
                        sub: [
                          if (run.inBatch(c.id))
                            'in ${nextBuildLabel(run)}'
                          else if (run.plannedFor(c.id) != null)
                            'for build ${run.plannedFor(c.id)}',
                          if (c.build > 0) 'from build ${c.build}',
                          if ((results[c.id]?.note.trim() ?? '').isNotEmpty)
                            '“${results[c.id]!.note.trim()}”',
                        ].join(' · '),
                        onTap: () => open(c),
                        trailing: _RetryMenu(run: run, c: c),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (builds.isEmpty)
          Text(
            'Builds show here with what changed in each.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          )
        else
          _Fold(
            run: run,
            id: 'builds',
            icon: Icons.inventory_2_rounded,
            color: scheme.primary,
            title: 'Builds',
            count: builds.length,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, b) in builds.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _BuildLog(
                      number: b,
                      cases: byBuild[b]!,
                      results: results,
                      current: b == appBuild,
                      open: i == 0,
                      onCase: open,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A group inside the changelog (Try again, Builds) that folds away with
/// its arrow; remembered.
class _Fold extends StatelessWidget {
  const _Fold({
    required this.run,
    required this.id,
    required this.icon,
    required this.color,
    required this.title,
    required this.count,
    required this.child,
  });
  final TestRun run;
  final String id;
  final IconData icon;
  final Color color;
  final String title;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final open = !run.isFolded(id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ValueKey('fold-$id'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => run.setFolded(id, open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$title · $count',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 220),
                  child: const Icon(Icons.expand_more_rounded),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open ? child : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _BuildLog extends StatelessWidget {
  const _BuildLog({
    required this.number,
    required this.cases,
    required this.results,
    required this.current,
    required this.open,
    required this.onCase,
  });
  final int number;
  final List<TestCase> cases;
  final Map<String, CaseResult> results;
  final bool current;
  final bool open;
  final void Function(TestCase) onCase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Verdict? v(TestCase c) => results[c.id]?.verdict;
    final ok = cases.where((c) => v(c) == Verdict.works).length;
    final bad = cases.where((c) => v(c)?.bad == true).length;
    final left = cases.length - ok - bad;
    // Problems first, then not tested, then what worked.
    int rank(TestCase c) => switch (v(c)) {
      Verdict.problem => 0,
      Verdict.partly => 0,
      null => 1,
      Verdict.works => 2,
    };
    final sorted = [...cases]..sort((a, b) => rank(a).compareTo(rank(b)));
    return BubbleCard(
      tint: bad > 0 ? _bad : (left == 0 ? _ok : scheme.primary),
      strength: 0.35,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: open,
          shape: const Border(),
          title: Text(
            'Build $number${current ? ' · on your phone' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            [
              '${cases.length} change${cases.length == 1 ? '' : 's'}',
              if (ok > 0) '✓ $ok',
              if (bad > 0) '✗ $bad',
              if (left > 0) '○ $left to test',
            ].join('  ·  '),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          children: [
            for (final c in sorted)
              _LogLine(
                v: v(c),
                title: c.title,
                sub: c.area,
                onTap: () => onCase(c),
              ),
          ],
        ),
      ),
    );
  }
}

class _LogLine extends StatelessWidget {
  const _LogLine({
    required this.v,
    required this.title,
    required this.sub,
    required this.onTap,
    this.trailing,
  });
  final Verdict? v;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (v) {
      Verdict.works => (Icons.check_circle_rounded, _ok),
      Verdict.partly => (Icons.remove_circle_rounded, _meh),
      Verdict.problem => (Icons.cancel_rounded, _bad),
      null => (Icons.radio_button_unchecked_rounded, scheme.onSurfaceVariant),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (sub.isNotEmpty)
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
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

/// Try again: put a problem in the next build, a later one, or send it
/// now.
class _RetryMenu extends StatelessWidget {
  const _RetryMenu({required this.run, required this.c});
  final TestRun run;
  final TestCase c;

  @override
  Widget build(BuildContext context) {
    final choices = buildChoices(run);
    return PopupMenuButton<int>(
      key: ValueKey('retry-${c.id}'),
      tooltip: 'Try again',
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (b) async {
        // Back from Sent, so it can go again.
        await run.unsend([c.id]);
        if (b == -1) {
          await run.addToBatch([c.id]);
          if (!context.mounted) return;
          await checkout(context, run, only: {c.id});
        } else if (choices.isEmpty || b == choices.first) {
          await run.setInBatch(c.id, true);
        } else {
          await run.planFor(c.id, b);
        }
      },
      itemBuilder: (_) => [
        if (choices.isEmpty)
          const PopupMenuItem(value: 0, child: Text('Add to the next build'))
        else
          for (final (i, b) in choices.indexed)
            PopupMenuItem(
              value: b,
              child: Text(
                i == 0 ? 'Add to build $b (next)' : 'Queue for build $b',
              ),
            ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: -1,
          child: Row(
            children: [
              Icon(Icons.send_rounded, size: 18),
              SizedBox(width: 10),
              Text('Send now'),
            ],
          ),
        ),
      ],
    );
  }
}

/// Every idea still to send, in your queue order (#1 goes first), folded
/// away until opened. Tap + to put one in the next build.
class _Queue extends StatelessWidget {
  const _Queue({required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ideas = run.inQueue(
      [
        for (final s in run.suggestions)
          if (s.sentAt == null && s.caseId == null && !run.isTrashed(s.key)) s,
      ],
      key: (s) => s.key,
      priority: run.ideaPriority,
    );
    final keys = [for (final s in ideas) s.key];
    return BubbleCard(
      tint: scheme.primary,
      strength: 0.35,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: const ValueKey('queue'),
          shape: const Border(),
          leading: const Icon(Icons.format_list_numbered_rounded),
          title: Text(
            'Queued suggestions · ${ideas.length}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: const Text('Drag, or tap a number, to change the order'),
          childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          children: [
            if (ideas.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No ideas waiting.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            if (ideas.isNotEmpty)
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: liftWhileDragging,
                onReorderItem: (from, to) {
                  final l = [...keys];
                  l.insert(to, l.removeAt(from));
                  run.setOrder(l);
                },
                children: [
                  for (final (i, s) in ideas.indexed)
                    ReorderableDelayedDragStartListener(
                      key: ValueKey('qd-${s.key}'),
                      index: i,
                      child: ListTile(
                        key: ValueKey('q-${s.key}'),
                        dense: true,
                        contentPadding: const EdgeInsets.only(left: 8),
                        leading: RankBadge(
                          number: i + 1,
                          priority: run.ideaPriority(s),
                          dragIndex: i,
                          onEdit: () =>
                              editQueuePlace(context, run, s.key, keys),
                        ),
                        title: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: priorityColor(run.ideaPriority(s)),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                ideaTitle(s),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        onTap: () =>
                            Navigator.of(context).push(IdeaEditor.route(s.key)),
                        trailing: IconButton(
                          tooltip: run.inBatch(s.key)
                              ? 'In ${nextBuildLabel(run)} · tap to take out'
                              : 'Add to ${nextBuildLabel(run)}',
                          onPressed: () =>
                              run.setInBatch(s.key, !run.inBatch(s.key)),
                          icon: Icon(
                            run.inBatch(s.key)
                                ? Icons.playlist_add_check_rounded
                                : Icons.playlist_add_rounded,
                            color: run.inBatch(s.key) ? scheme.primary : null,
                          ),
                        ),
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

/// A live bar for the build on its way: checking → building → ready,
/// with minutes left from how long recent builds took. Asks GitHub every
/// 30 s, only while it's on screen and a build is running.
class BuildTracker extends StatefulWidget {
  const BuildTracker({super.key});

  /// Tests swap this; null in a development build = hidden.
  static Future<List<RunInfo>?> Function()? fetch;

  @override
  State<BuildTracker> createState() => _BuildTrackerState();
}

class _BuildTrackerState extends State<BuildTracker> {
  List<RunInfo>? _runs;
  Timer? _poll, _tick;

  Future<List<RunInfo>?> Function()? get _fetch =>
      BuildTracker.fetch ?? (appBuild > 0 ? fetchBuildRuns : null);

  /// The app's Test Run (null when shown on its own, as in tests).
  TestRun? get _run {
    final scope = context.getInheritedWidgetOfExactType<StoreScope>();
    return scope?.notifier == null ? null : TestRun.shown(scope!.notifier!);
  }

  BuildProgress get _p {
    final run = _run;
    final last = run?.sends.firstOrNull;
    return buildProgress(
      _runs ?? const [],
      current: appBuild,
      now: DateTime.now().toUtc(),
      sentAt: last?.at.toUtc(),
      sentFor: last?.build ?? 0,
      turnaround: usualTurnaround(run?.turnarounds ?? const []),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = _fetch;
    if (f == null) return;
    final r = await f();
    if (r != null) buildsFromRuns.value = nextBuildFromRuns(r);
    if (!mounted || r == null) return;
    setState(() => _runs = r);
    // A send's build is ready: learn how long it took, for next time.
    final main = r.where((x) => x.isMain && x.done && x.ok).firstOrNull;
    if (main?.updated != null) {
      unawaited(_run?.learnTurnaround(main!.number, main.updated!));
    }
    _schedule();
  }

  void _schedule() {
    _poll?.cancel();
    _tick?.cancel();
    if (!_p.running) return;
    // While Claude writes the code, look for the CI run less often.
    _poll = Timer(
      Duration(seconds: _p.stage == BuildStage.working ? 60 : 30),
      _load,
    );
    // Moves the bar between checks, without the network.
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_runs == null) return const SizedBox.shrink();
    final p = _p;
    if (p.stage == BuildStage.idle) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final mins = p.left.inMinutes < 1 ? 1 : p.left.inMinutes;
    final at = clockTime(p.eta(DateTime.now()));
    final left = mins >= 60 ? '${mins ~/ 60} h ${mins % 60} min' : '$mins min';
    final (label, color) = switch (p.stage) {
      BuildStage.working => (
        'Claude is working on ${p.build} · ready around $at',
        scheme.tertiary,
      ),
      BuildStage.checking => (
        'Checking build ${p.build} · ready around $at',
        scheme.primary,
      ),
      BuildStage.building => (
        'Building ${p.build} · ready around $at',
        scheme.primary,
      ),
      BuildStage.ready => ('Build ${p.build} is ready', _ok),
      _ => ('Build ${p.build} didn’t finish · I’ll fix it', _bad),
    };
    final updater = context
        .dependOnInheritedWidgetOfExactType<UpdateScope>()
        ?.notifier;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  key: const ValueKey('build-progress'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (p.running)
                Text(
                  p.stage == BuildStage.working
                      ? '~$left'
                      : '$left · ${(p.fraction * 100).round()}%',
                  key: const ValueKey('build-eta-left'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween(end: p.fraction),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: v,
                minHeight: 8,
                color: color,
                backgroundColor: scheme.surfaceContainerHigh,
              ),
            ),
          ),
          // The other builds on their way (Claude often has a few going).
          for (final o in buildsInFlight(
            _runs!,
            current: appBuild,
            now: DateTime.now().toUtc(),
          ))
            if (o.build != p.build) _OtherBuild(p: o),
          if (p.stage == BuildStage.ready && updater != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                onPressed: () async {
                  await updater.check(force: true);
                  if (updater.hasUpdate) await updater.downloadAndInstall();
                },
                icon: const Icon(Icons.system_update_rounded),
                label: Text('Update to ${p.build}'),
              ),
            ),
        ],
      ),
    );
  }
}

/// How a new suggestion is finished: put in a build (▾ picks which),
/// sent to Claude now, or just saved. [onBuild] gets null for the next
/// build, else a later build number.
class IdeaFinishButtons extends StatelessWidget {
  const IdeaFinishButtons({
    super.key,
    required this.run,
    required this.enabled,
    required this.onBuild,
    required this.onSend,
    required this.onSave,
    this.color,
  });
  final TestRun run;
  final bool enabled;
  final void Function(int? build) onBuild;
  final VoidCallback onSend;
  final VoidCallback onSave;

  /// The Save button's color (green for bug reports).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final choices = buildChoices(run);
    final style = OutlinedButton.styleFrom(
      shape: const StadiumBorder(),
      minimumSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    Widget fit(String s) => FittedBox(fit: BoxFit.scaleDown, child: Text(s));
    return Row(
      children: [
        Expanded(
          child: PopupMenuButton<int>(
            key: const ValueKey('finish-build'),
            enabled: enabled,
            tooltip: 'Add to a build',
            position: PopupMenuPosition.under,
            onSelected: (i) =>
                onBuild(i == 0 || choices.isEmpty ? null : choices[i]),
            itemBuilder: (_) => [
              if (choices.isEmpty)
                const PopupMenuItem(value: 0, child: Text('Next build'))
              else
                for (final (i, b) in choices.indexed)
                  PopupMenuItem(
                    key: ValueKey('finish-build-$b'),
                    value: i,
                    child: Text(i == 0 ? 'Next build ($b)' : 'Build $b'),
                  ),
            ],
            child: IgnorePointer(
              child: OutlinedButton.icon(
                style: style,
                onPressed: enabled ? () {} : null,
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: fit('Add to build ▾'),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey('finish-send'),
            style: style,
            onPressed: enabled ? onSend : null,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: fit('Send now'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey('finish-save'),
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              minimumSize: const Size.fromHeight(48),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              backgroundColor: color,
              foregroundColor: color == null ? null : Colors.white,
            ),
            onPressed: enabled ? onSave : null,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: fit('Save'),
          ),
        ),
      ],
    );
  }
}

/// SENT: every send to Claude, grouped under the build it's for, with the
/// time and what was in it. Tap one to see the exact text, copy it or
/// send it again, so a batch is never lost.
class SentLog extends StatelessWidget {
  const SentLog({super.key, required this.run});
  final TestRun run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final byBuild = <int, List<SendRecord>>{};
    for (final r in run.sends) {
      (byBuild[r.build] ??= []).add(r);
    }
    final builds = byBuild.keys.toList()..sort((a, b) => b.compareTo(a));
    return Column(
      key: const ValueKey('sent-log'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Icon(Icons.outbox_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'SENT',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        for (final (i, b) in builds.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: BubbleCard(
              tint: b == appBuild ? _ok : scheme.primary,
              strength: 0.3,
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: ValueKey('sent-build-$b'),
                  initiallyExpanded: i == 0,
                  shape: const Border(),
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(
                      b > 0 && appBuild >= b
                          ? Icons.check_rounded
                          : Icons.schedule_send_rounded,
                      size: 16,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    b == 0 ? 'Next build' : 'For build $b',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    [
                      '${byBuild[b]!.length} send${byBuild[b]!.length == 1 ? '' : 's'}',
                      if (b > 0 && appBuild >= b)
                        'on your phone'
                      else if (b > 0)
                        'coming',
                    ].join(' · '),
                  ),
                  childrenPadding: const EdgeInsets.only(bottom: 6),
                  children: [
                    for (final r in byBuild[b]!) _SendRow(run: run, r: r),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

String sentStamp(DateTime t) {
  const m = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final mm = t.minute.toString().padLeft(2, '0');
  return '${m[t.month - 1]} ${t.day}, $h:$mm ${t.hour < 12 ? 'AM' : 'PM'}';
}

class _SendRow extends StatelessWidget {
  const _SendRow({required this.run, required this.r});
  final TestRun run;
  final SendRecord r;

  List<String> _titles() => [
    for (final k in r.ideas)
      if (run.ideaByKey(k) case final s?) ideaTitle(s),
    for (final id in r.cases)
      if (run.cases.where((c) => c.id == id).firstOrNull case final c?) c.title,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titles = _titles();
    return ListTile(
      key: ValueKey('sent-${r.at.millisecondsSinceEpoch}'),
      dense: true,
      leading: Icon(Icons.send_rounded, size: 18, color: scheme.primary),
      title: Text(
        sentStamp(r.at),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        [
          '${r.count} item${r.count == 1 ? '' : 's'}',
          ...titles.take(3),
          if (titles.length > 3) '+${titles.length - 3} more',
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => showSendDetails(context, run, r),
    );
  }
}

/// What was sent: the items, the exact text, Copy and Send again.
Future<void> showSendDetails(BuildContext context, TestRun run, SendRecord r) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) {
      final scheme = Theme.of(sheet).colorScheme;
      final ideas = [for (final k in r.ideas) ?run.ideaByKey(k)];
      final cases = [
        for (final id in r.cases)
          ?run.cases.where((c) => c.id == id).firstOrNull,
      ];
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Text(
              r.build == 0 ? 'Sent' : 'Sent for build ${r.build}',
              style: Theme.of(sheet).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              sentStamp(r.at),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (final s in ideas)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  s.bug ? Icons.bug_report_rounded : Icons.auto_awesome_rounded,
                  color: priorityColor(run.ideaPriority(s)),
                ),
                title: Text(ideaTitle(s)),
                onTap: () {
                  Navigator.of(sheet).pop();
                  Navigator.of(context).push(IdeaEditor.route(s.key));
                },
              ),
            for (final c in cases)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  switch (run.results[c.id]?.verdict) {
                    Verdict.partly => Icons.remove_rounded,
                    Verdict.problem => Icons.close_rounded,
                    _ => Icons.check_rounded,
                  },
                  color: switch (run.results[c.id]?.verdict) {
                    Verdict.partly => _meh,
                    Verdict.problem => _bad,
                    _ => _ok,
                  },
                ),
                title: Text(c.title),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('sent-copy'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: r.text));
                      if (sheet.mounted) {
                        ScaffoldMessenger.of(sheet).showSnackBar(
                          const SnackBar(
                            persist: false,
                            content: Text('Copied'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('sent-again'),
                    onPressed: () =>
                        sendToClaude(sheet, r.text, files: r.files),
                    icon: const Icon(Icons.send_rounded),
                    label: const Text(
                      'Send again',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SelectableText(
                r.text,
                style: const TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 3:42 PM.
String clockTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// One more build on its way, smaller, under the main bar.
class _OtherBuild extends StatelessWidget {
  const _OtherBuild({required this.p});
  final BuildProgress p;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mins = p.left.inMinutes < 1 ? 1 : p.left.inMinutes;
    final (label, color) = switch (p.stage) {
      BuildStage.checking => (
        'Checking ${p.build} · ~$mins min',
        scheme.primary,
      ),
      BuildStage.building => (
        'Building ${p.build} · ~$mins min',
        scheme.primary,
      ),
      BuildStage.ready => ('Build ${p.build} is ready', _ok),
      _ => ('Build ${p.build} didn’t finish', _bad),
    };
    return Padding(
      key: ValueKey('other-build-${p.build}'),
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: p.fraction,
                minHeight: 5,
                color: color,
                backgroundColor: scheme.surfaceContainerHigh,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
