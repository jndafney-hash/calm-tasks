import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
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
import '../settings/build_changelog.dart';
import '../settings/test_run_screen.dart' show IdeaEditor;
import '../store_scope.dart';
import 'app_standards_ui.dart';
import 'build_rings.dart' show BuildRings;
import 'vibe_look.dart';
import 'vibe_tabs.dart' show vibeLookFor;
import 'vibe_hobby.dart' show CodeBackdrop;
import '../widgets/copy_text.dart';
import 'coming_up.dart';
import 'plan_editor.dart';
import 'project_extras_ui.dart';
import 'self_update.dart';

const vibeColor = Color(0xFF7E57C2);

/// A vibe code project's news from GitHub: the build on its way (with a
/// bar), Claude's question, a build to test or one that failed, and the
/// buttons for each. [dense]: the Today card's one-line version.
class VibePanel extends StatelessWidget {
  const VibePanel({
    super.key,
    required this.listId,
    this.dense = false,
    this.builds,
  });
  final int listId;
  final bool dense;

  /// Build 342: shown instead of the Builds box and the newest-builds
  /// changelog (the app page's Current tab: the build rings).
  final Widget? builds;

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
      // The Today card's question box has its own Answer button.
      if (st?.kind == VibeKind.question && !dense) continueBtn,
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
      // Build 357: no yellow "ready to test" box any more.
      if (st?.kind == VibeKind.ready)
        ...readyButtons(context, listId, st!.build),
    ];
    final run = runFor(store, listId);
    final lastBuild = st?.kind == VibeKind.ready
        ? st!.build
        : sync.testedOf(listId);
    // The same changelog as Test Run's (build 217).
    final whatsNew = lastBuild > 0 || run.cases.any((c) => c.build > 0)
        ? Padding(
            key: ValueKey('vibe-changes-$listId'),
            padding: const EdgeInsets.only(right: 4, bottom: 8),
            child: ListenableBuilder(
              listenable: run,
              builder: (context, _) => BuildChangelog(
                run: run,
                builds: 2,
                readyBuild: readyBuildOf(store, run),
              ),
            ),
          )
        : null;

    // Every project the same (build 221): the build bar always shows,
    // with "Claude is working on it" under it while it is.
    // Build 235: the build bar and Coming up are one Builds box.
    final Widget bar = st?.kind == VibeKind.working
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BuildsBox(listId: listId),
              Text(
                st!.text,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          )
        : BuildsBox(listId: listId);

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
                  builds ?? bar,
                  if (actions.isNotEmpty) Wrap(spacing: 4, children: actions),
                ],
              ),
            ),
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
                key: ValueKey('plan-edit-$listId'),
                tooltip: 'Reorder the plan',
                icon: const Icon(Icons.low_priority_rounded, size: 20),
                onPressed: () => openPlanEditor(context, listId),
              ),
              IconButton(
                key: ValueKey('app-notify-$listId'),
                tooltip: 'Notifications for this app',
                icon: const Icon(Icons.notifications_outlined, size: 20),
                onPressed: () => showAppNotify(context, listId),
              ),
              IconButton(
                tooltip: 'GitHub and Claude',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: () => showVibeLink(context, listId),
              ),
            ],
          ),
          if (builds != null) ...[
            const SizedBox(height: 6),
            builds!,
            const SizedBox(height: 6),
          ] else ...[
            bar,
            ?whatsNew,
          ],
          Wrap(
            spacing: 4,
            children: [
              ...actions,
              if (st?.kind != VibeKind.question) continueBtn,
            ],
          ),
          ProjectStandards(listId: listId),
          BuildStrip(listId: listId),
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
    // The Builds box inside fetches new runs; this only moves the
    // "so far" text (build 239: one fetch, not two).
    _tick ??= Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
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
    // In build order: oldest first, unless you flipped it (build 213).
    final newestFirst = buildsNewestFirst(store);
    final live = [
      for (final b in all)
        if (b.stage != BuildStage.ready) b,
    ]..sort((a, b) => newestFirst ? b.build - a.build : a.build - b.build);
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
                      '${top.stage == BuildStage.building || top.stage == BuildStage.checking ? soFarText(snap, top.build, store.now) : ''}'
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
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: BuildOrderToggle(
                      key: ValueKey('builds-order-${widget.listId}'),
                      newestFirst: newestFirst,
                      onTap: () {
                        setBuildsNewestFirst(store, !newestFirst);
                        setState(() {});
                      },
                    ),
                  ),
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

/// Build bars in build order: oldest first unless flipped (remembered
/// for every project).
bool buildsNewestFirst(TaskStore store) =>
    store.pref('builds.newest_first') == '1';

Future<void> setBuildsNewestFirst(TaskStore store, bool v) =>
    store.setPref('builds.newest_first', v ? '1' : '');

/// "↓ Oldest first": flips the order, the arrow does a little bouncy
/// half-turn.
class BuildOrderToggle extends StatelessWidget {
  const BuildOrderToggle({
    super.key,
    required this.newestFirst,
    required this.onTap,
  });
  final bool newestFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const c = vibeColor;
    return Material(
      color: c.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedRotation(
                turns: newestFirst ? 0.5 : 0,
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutBack,
                child: const Icon(
                  Icons.arrow_downward_rounded,
                  size: 14,
                  color: c,
                ),
              ),
              const SizedBox(width: 3),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: a,
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: Text(
                  newestFirst ? 'Newest first' : 'Oldest first',
                  key: ValueKey(newestFirst),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: c,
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

/// " · 4:10 so far" for a run that's going.
String soFarText(VibeSnapshot? snap, int build, DateTime now) {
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

/// Download (or Update, for Calm Tasks) and Tested it for a build that's
/// ready.
List<Widget> readyButtons(BuildContext context, int listId, int build) {
  final store = StoreScope.read(context);
  final repo = VibeSync.of(store).repoOf(listId);
  return [
    // Calm Tasks already on this build: nothing to download.
    // Build 241: Calm Tasks downloads and installs itself right here.
    if (repo == ownRepo && appBuild < build)
      KeyedSubtree(
        key: ValueKey('vibe-get-$listId'),
        child: SelfUpdateButton(
          number: build,
          onElsewhere: () => Navigator.of(context).push(SettingsScreen.route()),
        ),
      )
    else if (repo != ownRepo)
      FilledButton.tonalIcon(
        key: ValueKey('vibe-get-$listId'),
        onPressed: () =>
            Links.open(Uri.parse('https://github.com/$repo/releases/latest')),
        icon: const Icon(Icons.download_rounded, size: 18),
        label: const Text('Download'),
      ),
    // Build 239: Dismiss replaces Tested it. Gone at once, Undo for a
    // few seconds, and the Trash can can bring it back.
    OutlinedButton.icon(
      key: ValueKey('vibe-dismiss-$listId'),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF6B5A3E),
        side: const BorderSide(color: Color(0xFFB9A98E), width: 1.5),
      ),
      onPressed: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final sync = VibeSync.of(store);
        final before = await sync.dismissBuild(listId, build);
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Build $build test dismissed'),
              action: SnackBarAction(
                key: const ValueKey('dismiss-undo'),
                label: 'Undo',
                onPressed: () => sync.undismissBuild(listId, build, before),
              ),
            ),
          );
      },
      icon: const Icon(Icons.close_rounded, size: 18),
      label: const Text('Dismiss'),
    ),
  ];
}

/// The Today card shows the yellow "ready to test" box (with its own
/// buttons) for this project.
bool readyBoxShown(TaskStore store, int listId) {
  final h = ProjectExtras(store, listId).status;
  return h.status == ProjectStatus.yellow &&
      h.auto?.kind == VibeKind.ready &&
      (h.auto?.build ?? 0) > 0;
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

/// Build 357 (render r-vibe-today-cards): a Vibe Code app's project card
/// on Today: the same build view as its page, smaller, on its own look.
class CardBuildView extends StatelessWidget {
  const CardBuildView({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (VibeSync.of(store).snapshotOf(listId) == null) {
      return const SizedBox.shrink();
    }
    final look = vibeLookFor(store, listId);
    return VibeLookScope(
      look: look,
      child: Container(
        key: ValueKey('card-builds-$listId'),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [look.top, look.bottom],
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            // Build 357: the same moving code as the Vibe pages.
            Positioned.fill(
              child: Opacity(opacity: 0.5, child: CodeBackdrop(ink: look.ink)),
            ),
            BuildRings(
              listId: listId,
              run: runFor(store, listId),
              dense: true,
              limit: 2,
            ),
          ],
        ),
      ),
    );
  }
}
