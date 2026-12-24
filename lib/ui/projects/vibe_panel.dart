import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/build_progress.dart';
import '../../core/update_info.dart' show appBuild;
import '../../core/vibe.dart';
import '../../data/project_extras.dart';
import '../../data/vibe_sync.dart';
import '../../platform/links.dart';
import '../../data/test_run.dart';
import '../settings/settings_screen.dart';
import '../../data/task_store.dart';
import '../settings/build_verdict.dart';
import '../settings/test_run_screen.dart' show IdeaEditor;
import '../settings/test_run_home.dart' show clockTime;
import '../store_scope.dart';
import '../widgets/copy_text.dart';
import 'project_extras_ui.dart';
import 'project_test_run.dart' show RefreshButton;

const vibeColor = Color(0xFF7E57C2);

/// A vibe code project's news from GitHub: the build on its way (with a
/// bar), Claude's question, a build to test or one that failed, and the
/// buttons for each. [dense]: the Today card's one-line version.
class VibePanel extends StatelessWidget {
  const VibePanel({super.key, required this.listId, this.dense = false});
  final int listId;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final repo = sync.repoOf(listId);
    if (repo == null) return const SizedBox.shrink();
    final st = sync.stateOf(listId);
    final session = sync.sessionOf(listId);
    final scheme = Theme.of(context).colorScheme;

    Future<void> openSession() async {
      final ok = await Links.open(
        Uri.parse(session.isEmpty ? 'https://claude.ai/code' : session),
      );
      if (!ok && context.mounted) {
        await copyText(context, session, what: 'the chat link');
      }
    }

    final continueBtn = TextButton.icon(
      key: ValueKey('vibe-continue-$listId'),
      onPressed: openSession,
      icon: const Icon(Icons.forum_outlined, size: 18),
      label: const Text('Continue in Claude'),
    );

    final actions = <Widget>[
      if (st?.kind == VibeKind.question) continueBtn,
      if (st?.kind == VibeKind.failed)
        TextButton.icon(
          key: ValueKey('vibe-tell-$listId'),
          onPressed: () async {
            await copyText(
              context,
              'Build run ${st!.build} of $repo failed: '
              'https://github.com/$repo/actions',
              what: 'the failure',
            );
            await openSession();
          },
          icon: const Icon(Icons.bug_report_outlined, size: 18),
          label: const Text('Tell Claude'),
        ),
      if (st?.kind == VibeKind.ready) ...[
        FilledButton.tonalIcon(
          key: ValueKey('vibe-get-$listId'),
          onPressed: () => repo == ownRepo
              ? Navigator.of(context).push(SettingsScreen.route())
              : Links.open(
                  Uri.parse('https://github.com/$repo/releases/latest'),
                ),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(repo == ownRepo ? 'Update' : 'Download'),
        ),
        TextButton(
          key: ValueKey('vibe-tested-$listId'),
          onPressed: () => showBuildVerdict(
            context,
            run: runFor(store, listId),
            build: st!.build,
            listId: listId,
          ),
          child: const Text('Tested it'),
        ),
      ],
      // Calm Tasks updates itself, so there's no "Tested it": once the
      // new build is in, ask how it went until you answer.
      if (repo == ownRepo &&
          st?.kind != VibeKind.ready &&
          appBuild > 0 &&
          TestRun.of(store).buildVerdict(appBuild) == null)
        FilledButton.tonalIcon(
          key: ValueKey('vibe-howd-$listId'),
          onPressed: () => showBuildVerdict(
            context,
            run: TestRun.of(store),
            build: appBuild,
            listId: listId,
          ),
          icon: const Icon(Icons.rate_review_outlined, size: 18),
          label: Text('How did build $appBuild go?'),
        ),
    ];
    final run = runFor(store, listId);
    final lastBuild = st?.kind == VibeKind.ready
        ? st!.build
        : sync.testedOf(listId);
    final whatsNew = lastBuild > 0 && run.changesIn(lastBuild).isNotEmpty
        ? Changelog(
            key: ValueKey('vibe-changes-$listId'),
            build: lastBuild,
            lines: run.changesIn(lastBuild),
          )
        : null;

    final bar = st?.kind != VibeKind.working
        ? ProjectBuildBar(listId: listId)
        : st?.kind == VibeKind.working
        ? Text(
            st!.text,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          )
        : null;

    if (dense) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ?bar,
                  if (actions.isNotEmpty) Wrap(spacing: 4, children: actions),
                ],
              ),
            ),
            RefreshButton(listId: listId, small: true),
          ],
        ),
      );
    }

    return Container(
      key: ValueKey('vibe-panel-$listId'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      decoration: BoxDecoration(
        color: vibeColor.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.code_rounded, size: 18, color: vibeColor),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  onTap: () =>
                      Links.open(Uri.parse('https://github.com/$repo')),
                  child: Text(
                    repo,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'GitHub and Claude',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: () => showVibeLink(context, listId),
              ),
            ],
          ),
          if (bar != null) ...[bar, const SizedBox(height: 6)],
          ?whatsNew,
          Wrap(
            spacing: 4,
            children: [
              ...actions,
              if (st?.kind != VibeKind.question) continueBtn,
            ],
          ),
          VibeIdeas(listId: listId, onSend: openSession),
          Momentum(listId: listId),
          StatusHistory(listId: listId),
        ],
      ),
    );
  }
}

/// The builds on their way for a project, live: the newest with its bar
/// and time left; tap to see every build in flight. Checks GitHub every
/// 90 s while one is building and the bar is on screen, and moves the
/// bars every few seconds; stops when nothing is building.
class ProjectBuildBar extends StatefulWidget {
  const ProjectBuildBar({super.key, required this.listId});
  final int listId;

  @override
  State<ProjectBuildBar> createState() => _ProjectBuildBarState();
}

class _ProjectBuildBarState extends State<ProjectBuildBar> {
  var _open = false;
  Timer? _tick;
  DateTime? _lastFetch;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _keepLive(bool moving) {
    if (!moving) {
      _tick?.cancel();
      _tick = null;
      return;
    }
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (_lastFetch == null ||
          now.difference(_lastFetch!) > const Duration(seconds: 90)) {
        _lastFetch = now;
        VibeSync.of(StoreScope.read(context)).refreshRuns(widget.listId);
      }
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final snap = sync.snapshotOf(widget.listId);
    final scheme = Theme.of(context).colorScheme;
    final current = math.max(sync.testedOf(widget.listId), snap?.release ?? 0);
    final all = snap == null
        ? const <BuildProgress>[]
        : buildsInFlight(snap.runs, current: current, now: store.now);
    final live = [
      for (final b in all)
        if (b.stage != BuildStage.ready) b,
    ];
    final moving = live.any(
      (b) => b.stage == BuildStage.checking || b.stage == BuildStage.building,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keepLive(moving);
    });
    if (live.isEmpty) {
      // Everything built: a green bar and a ✓ (for a day after).
      final runs = snap?.runs ?? const <RunInfo>[];
      final last = runs.isEmpty ? null : runs.first;
      if (last == null ||
          !last.done ||
          !last.ok ||
          last.updated == null ||
          store.now.difference(last.updated!) > const Duration(hours: 24)) {
        return const SizedBox.shrink();
      }
      final took = last.took;
      String mmss(Duration d) =>
          '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
      const green = Color(0xFF2F8F5B);
      return Padding(
        key: ValueKey('vibe-builds-done-${widget.listId}'),
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.3, end: 1),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: green,
                  ),
                ),
                const SizedBox(width: 5),
                const Expanded(
                  child: Text(
                    'All builds done',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: green,
                    ),
                  ),
                ),
                Text(
                  'build ${last.number}${took == null ? '' : ' · took ${mmss(took)}'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.6, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  color: green,
                  backgroundColor: green.withValues(alpha: 0.15),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final top = live.first;
    String label(BuildProgress b) => switch (b.stage) {
      BuildStage.checking => 'Checking',
      BuildStage.building => 'Building',
      BuildStage.failed => 'Failed',
      _ => 'Coming',
    };
    String eta(BuildProgress b) =>
        b.stage == BuildStage.failed || b.left == Duration.zero
        ? ''
        : ' · ~${b.left.inMinutes.clamp(1, 999)} min';
    Widget barOf(BuildProgress b, double h) {
      final bad = b.stage == BuildStage.failed;
      final color = bad ? scheme.error : vibeColor;
      return ClipRRect(
        borderRadius: BorderRadius.circular(h),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: bad ? 1 : b.fraction),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: h,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      );
    }

    final more = live.length - 1;
    return InkWell(
      key: ValueKey('vibe-builds-${widget.listId}'),
      borderRadius: BorderRadius.circular(10),
      onTap: more == 0 ? null : () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Build ${top.build} · ${label(top)}'
                      '${top.stage == BuildStage.building || top.stage == BuildStage.checking ? _soFar(snap, top.build, store.now) : ''}'
                      '${eta(top)}',
                      key: ValueKey('vibe-build-top-${widget.listId}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (more > 0) ...[
                    Text(
                      '+$more',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              KeyedSubtree(
                key: ValueKey('vibe-bar-${widget.listId}'),
                child: barOf(top, 6),
              ),
              if (_open)
                for (final b in live.skip(1))
                  Padding(
                    key: ValueKey('vibe-build-${b.build}'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 128,
                          child: Text(
                            'Build ${b.build} · ${label(b)}${eta(b)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(child: barOf(b, 4)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// " · 4:10 so far" for a run that's going.
String _soFar(VibeSnapshot? snap, int build, DateTime now) {
  final r = snap?.runs.where((x) => x.number == build && !x.done).firstOrNull;
  if (r?.started == null) return '';
  final d = now.difference(r!.started!);
  if (d.isNegative) return '';
  return ' · ${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')} so far';
}

/// The Test Run a project's panel uses: this app's own, or the project's.
TestRun runFor(TaskStore store, int listId) =>
    VibeSync.of(store).repoOf(listId) == ownRepo
    ? TestRun.of(store)
    : TestRun.forProject(store, listId);

/// "What's new in build N": a one-line summary that opens to the whole
/// changelog.
class Changelog extends StatefulWidget {
  const Changelog({super.key, required this.build, required this.lines});
  final int build;
  final List<String> lines;

  @override
  State<Changelog> createState() => _ChangelogState();
}

class _ChangelogState extends State<Changelog> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = widget.lines;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _open
                          ? 'What’s new in build ${widget.build}'
                          : 'New: ${l.first}'
                                '${l.length > 1 ? ' +${l.length - 1} more' : ''}',
                      maxLines: _open ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (_open)
                for (final x in l)
                  Padding(
                    padding: const EdgeInsets.only(top: 3, left: 2),
                    child: Text(
                      '• $x',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last 30 days as little colored bars, with a count of stuck days.
class StatusHistory extends StatelessWidget {
  const StatusHistory({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final days = ProjectExtras(StoreScope.of(context), listId).statusDays(30);
    final stuck = days.where((d) => d != ProjectStatus.green).length;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 4, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: ValueKey('status-history-$listId'),
            children: [
              for (final d in days)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 0.6),
                    decoration: BoxDecoration(
                      color: statusColor(d).withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            stuck == 0
                ? 'Moving every day of the last 30'
                : 'Stuck $stuck of the last 30 days',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// Follow a GitHub repo (owner/name) and keep the Claude chat link.
Future<void> showVibeLink(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final sync = VibeSync.of(store);
  final repo = TextEditingController(text: sync.repoOf(listId) ?? '');
  final chat = TextEditingController(
    text: store.pref('vibe.session.$listId') ?? '',
  );
  final had = sync.repoOf(listId) != null;
  final r = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('GitHub and Claude'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('vibe-repo'),
            controller: repo,
            decoration: const InputDecoration(
              labelText: 'GitHub repo',
              hintText: 'owner/name',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('vibe-session'),
            controller: chat,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Claude chat link (optional)',
              hintText: 'https://claude.ai/code/…',
              helperText: 'Else the newest one Claude leaves in the repo',
            ),
          ),
        ],
      ),
      actions: [
        if (had)
          TextButton(
            key: const ValueKey('vibe-unlink'),
            onPressed: () => Navigator.pop(d, 'unlink'),
            child: const Text('Stop following'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('vibe-save'),
          onPressed: () => Navigator.pop(d, 'save'),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  if (r == 'unlink') {
    await sync.link(listId, null);
  } else if (r == 'save') {
    final name = repo.text
        .trim()
        .replaceFirst(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'/+$'), '');
    final url = chat.text.trim();
    await sync.setSession(listId, url.startsWith('https://') ? url : '');
    if (name.contains('/')) {
      await sync.link(listId, name);
      await sync.sync(force: true);
    }
  }
}

/// The project's ideas for Claude: how many wait, Add idea, Send to
/// Claude (Android's share sheet, screenshots along), and when you sent.
class VibeIdeas extends StatelessWidget {
  const VibeIdeas({super.key, required this.listId, required this.onSend});
  final int listId;

  /// Opens the Claude chat after sharing fails (the text is copied).
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final waiting = sync.unsentIdeas(listId);
    final sends = sync.sendsOf(listId);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.lightbulb_outline_rounded, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  waiting.isEmpty
                      ? 'No new ideas'
                      : '${waiting.length} '
                            '${waiting.length == 1 ? 'idea' : 'ideas'} to send',
                  key: ValueKey('vibe-ideas-$listId'),
                ),
              ),
              IconButton(
                key: ValueKey('vibe-add-idea-$listId'),
                tooltip: 'Add an idea',
                icon: const Icon(Icons.add_rounded, size: 20),
                onPressed: () => addVibeIdea(context, listId),
              ),
              if (waiting.isNotEmpty)
                FilledButton.tonal(
                  key: ValueKey('vibe-send-$listId'),
                  onPressed: () async {
                    final text = sync.ideasReport(listId);
                    final files = [for (final e in waiting) ...e.files];
                    final ok = await Links.share(text, files: files);
                    if (!ok && context.mounted) {
                      await copyText(context, text, what: 'the ideas');
                      await onSend();
                    }
                    await sync.markIdeasSent(listId);
                  },
                  child: const Text('Send to Claude'),
                ),
            ],
          ),
          if (sends.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 24, bottom: 2),
              child: Text(
                [
                  for (final (at, n) in sends.take(3))
                    'Sent ${at.month}/${at.day} '
                        '${clockTime(at)} · $n',
                ].join('\n'),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

/// Types a new idea for the project (with any shared screenshots).
Future<void> addVibeIdea(
  BuildContext context,
  int listId, {
  List<String> files = const [],
}) async {
  final store = StoreScope.read(context);
  final c = TextEditingController();
  final d = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (x) => AlertDialog(
      title: Text(
        files.isEmpty
            ? 'New idea'
            : 'New idea · ${files.length} '
                  '${files.length == 1 ? 'screenshot' : 'screenshots'}',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('vibe-idea-text'),
            controller: c,
            autofocus: true,
            minLines: 1,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'The idea or bug'),
          ),
          TextField(
            controller: d,
            minLines: 1,
            maxLines: null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'What I expect (optional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(x, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('vibe-idea-save'),
          onPressed: () => Navigator.pop(x, true),
          child: const Text('Add'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  final text = c.text.trim().isEmpty && files.isNotEmpty
      ? 'Screenshot'
      : c.text.trim();
  if (text.isEmpty) return;
  await ProjectExtras(store, listId).addEntry(
    'ideas',
    text,
    detail: d.text.trim().isEmpty ? '' : 'Expected: ${d.text.trim()}',
    files: files,
  );
}

/// Momentum: the last 12 weeks of work (days with builds or pushes), and
/// how long since the last.
class Momentum extends StatelessWidget {
  const Momentum({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final days = (VibeSync.of(store).snapshotOf(listId)?.commitDays ?? const [])
        .toSet();
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime(store.now.year, store.now.month, store.now.day);
    String key(DateTime d) => d.toIso8601String().substring(0, 10);
    // Columns are weeks (Monday on top), the last one this week.
    final start = today.subtract(Duration(days: 7 * 11 + today.weekday - 1));
    var gap = -1;
    for (var i = 0; i < 120; i++) {
      if (days.contains(key(today.subtract(Duration(days: i))))) {
        gap = i;
        break;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: ValueKey('momentum-$listId'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var w = 0; w < 12; w++)
                Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: Column(
                    children: [
                      for (var d = 0; d < 7; d++)
                        () {
                          final day = start.add(Duration(days: w * 7 + d));
                          final on = days.contains(key(day));
                          return Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(bottom: 3),
                            decoration: BoxDecoration(
                              color: day.isAfter(today)
                                  ? Colors.transparent
                                  : on
                                  ? vibeColor
                                  : scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          );
                        }(),
                    ],
                  ),
                ),
            ],
          ),
          Text(
            gap < 0
                ? 'No work in the last 4 months'
                : gap == 0
                ? 'Worked on today'
                : gap == 1
                ? 'Last worked on yesterday'
                : gap >= 7
                ? 'No work for $gap days'
                : 'Last worked on $gap days ago',
            style: TextStyle(
              fontSize: 12,
              color: gap >= 7
                  ? const Color(0xFFB7791F)
                  : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Screenshots shared to Calm Tasks: Calm Tasks' own New idea page, or a
/// new idea in one of your vibe code projects.
Future<void> shareToIdea(BuildContext context, List<String> files) async {
  final store = StoreScope.read(context);
  final sync = VibeSync.of(store);
  final projects = [
    for (final e in sync.links.entries)
      if (store.index.list(e.value) case final l? when !l.archived)
        if (e.key != ownRepo) l,
  ];
  final pick = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * 0.6,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                files.length == 1
                    ? 'Make this screenshot an idea for…'
                    : 'Make these ${files.length} screenshots an idea for…',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              key: const ValueKey('share-calm'),
              leading: const Icon(Icons.fact_check_outlined),
              title: const Text('Calm Tasks'),
              subtitle: const Text('Test Run: New idea'),
              onTap: () => Navigator.pop(c, -1),
            ),
            for (final l in projects)
              ListTile(
                key: ValueKey('share-project-${l.id}'),
                leading: Icon(Icons.code_rounded, color: Color(l.color)),
                title: Text(l.name),
                onTap: () => Navigator.pop(c, l.id),
              ),
          ],
        ),
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  if (pick == -1) {
    final run = TestRun.of(store);
    final had = run.draft('newidea_files').trim();
    await run.setDraft(
      'newidea_files',
      [if (had.isNotEmpty) had, ...files].join('\n'),
    );
    if (context.mounted) await Navigator.of(context).push(IdeaEditor.route());
  } else {
    await addVibeIdea(context, pick, files: files);
  }
}

/// In the day summary: builds your vibe code projects shipped that day,
/// and this week's count.
class ShippedSummary extends StatelessWidget {
  const ShippedSummary({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final all = VibeSync.of(store).shipped;
    bool same(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    final today = [
      for (final s in all)
        if (same(s.$3, day)) s,
    ];
    final weekStart = DateTime(
      day.year,
      day.month,
      day.day,
    ).subtract(Duration(days: day.weekday - 1));
    final week = [
      for (final s in all)
        if (!s.$3.isBefore(weekStart) &&
            s.$3.isBefore(weekStart.add(const Duration(days: 7))))
          s,
    ];
    if (today.isEmpty && week.isEmpty) return const SizedBox.shrink();
    final names = {
      for (final s in today) s.$1: store.index.list(s.$1)?.name ?? 'Project',
    };
    final projects = {for (final s in week) s.$1}.length;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        key: const ValueKey('shipped-summary'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: vibeColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.rocket_launch_outlined, color: vibeColor, size: 20),
                SizedBox(width: 8),
                Text('Shipped', style: TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 6),
            if (today.isNotEmpty)
              Text(
                [for (final s in today) '${names[s.$1]} ${s.$2}'].join(', '),
              ),
            Text(
              'This week: ${week.length} '
              '${week.length == 1 ? 'build' : 'builds'} across $projects '
              '${projects == 1 ? 'project' : 'projects'}',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
