import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/build_history.dart';
import '../../core/testrun.dart' show Suggestion;
import '../../core/update_info.dart' show appBuild;
import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../settings/test_run_screen.dart' show sendToClaude;
import '../store_scope.dart';
import 'build_rings.dart' show changesOf;
import 'idea_flow.dart' show showIdeaLog;
import 'vibe_look.dart';
import 'vibe_tabs.dart' show openVibeRun, setVibeTab, vibeLookFor;

/// Build 342 (render r-build-history, option C): every build of the app,
/// newest first, with what changed in it, and a way back to one.
class BuildHistoryTab extends StatefulWidget {
  const BuildHistoryTab({super.key, required this.listId, required this.run});
  final int listId;
  final TestRun run;

  @override
  State<BuildHistoryTab> createState() => _BuildHistoryTabState();
}

/// One build in History.
typedef HistoryBuild = ({int build, DateTime? at, bool ok, String title});

/// Every build we know of: finished main runs (kept since build 342) and
/// builds Test Run cases name, newest first.
List<HistoryBuild> historyBuilds(VibeSync sync, int listId, TestRun run) {
  final by = <int, HistoryBuild>{};
  for (final c in run.cases) {
    if (c.build > 0) {
      by[c.build] = (build: c.build, at: c.added, ok: true, title: '');
    }
  }
  for (final h in sync.historyOf(listId)) {
    by[h.build] = (build: h.build, at: h.at, ok: h.ok, title: h.title);
  }
  for (final r in sync.snapshotOf(listId)?.runs ?? const []) {
    if (r.isMain && r.done && r.conclusion != 'cancelled') {
      by[r.number] = (
        build: r.number,
        at: r.updated ?? r.started,
        ok: r.ok,
        title: r.title,
      );
    }
  }
  return by.values.toList()..sort((a, b) => b.build - a.build);
}

/// The build that's on this phone (Calm Tasks) or that you last tested.
int installedBuild(VibeSync sync, int listId) =>
    sync.repoOf(listId) == ownRepo ? appBuild : sync.testedOf(listId);

String _revertKey(int id) => 'vibe.revert.$id';

class _BuildHistoryTabState extends State<BuildHistoryTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    final id = widget.listId;
    final look = VibeLookScope.of(context);
    final all = historyBuilds(sync, id, widget.run);
    final newestOk = all.where((b) => b.ok).firstOrNull?.build ?? 0;
    final mine = installedBuild(sync, id);
    final pending = store.prefJson(_revertKey(id));
    final q = _q.trim().toLowerCase();
    final finished = <int, List<Suggestion>>{};
    for (final sug in widget.run.suggestions) {
      if (widget.run.finishedIn(sug) case final fb?) {
        (finished[fb] ??= []).add(sug);
      }
    }
    final rows = <(HistoryBuild, List<String>, List<String>)>[];
    for (final b in all) {
      final ch = changesOf(widget.run, b.build, title: b.title);
      final lines = [for (final c in ch.cases) c.title, ...ch.lines];
      final ids = [for (final c in ch.cases) c.id];
      if (q.isNotEmpty &&
          !'${b.build} ${lines.join(' ')}'.toLowerCase().contains(q)) {
        continue;
      }
      rows.add((b, lines, ids));
    }
    TextStyle mono(double s, Color c) => TextStyle(
      fontFamily: look.statusFont,
      fontSize: s,
      fontWeight: FontWeight.w700,
      color: c,
    );
    const amber = Color(0xFFFFD166);
    const red = Color(0xFFFF7B7B);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pending is Map && pending['b'] is num)
          Container(
            key: ValueKey('vibe-reverting-$id'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(
              color: amber.withValues(alpha: 0.12),
              border: Border.all(color: amber),
              borderRadius: BorderRadius.circular(look.radius),
            ),
            child: Row(
              children: [
                const Icon(Icons.history_rounded, color: amber, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Reverting to ${pending['b']}… Claude makes it as a new '
                    'build; follow it in Current.',
                    style: TextStyle(fontSize: 12.5, color: look.text),
                  ),
                ),
                TextButton(
                  onPressed: () => store.setPref(_revertKey(id), ''),
                  child: const Text('Hide'),
                ),
              ],
            ),
          ),
        TextField(
          key: ValueKey('vibe-history-search-$id'),
          onChanged: (v) => setState(() => _q = v),
          style: TextStyle(color: look.text, fontSize: 13.5),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(Icons.search, color: look.sub, size: 20),
            hintText: 'Search changes ("battery")',
            hintStyle: TextStyle(color: look.sub),
            filled: true,
            fillColor: look.panel,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(look.radius),
              borderSide: BorderSide(color: look.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(look.radius),
              borderSide: BorderSide(color: look.border),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              all.isEmpty ? 'No builds yet.' : 'Nothing matches.',
              textAlign: TextAlign.center,
              style: TextStyle(color: look.sub),
            ),
          ),
        for (final (b, lines, ids) in rows)
          Container(
            key: ValueKey('vibe-history-${b.build}'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: look.panel,
              border: Border.all(
                color: b.build == mine ? look.ink : look.border,
              ),
              borderRadius: BorderRadius.circular(look.radius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      b.ok ? '${b.build}' : '${b.build} ✕ failed',
                      style: mono(13, b.ok ? look.ink : red),
                    ),
                    if (b.build == mine) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: look.ink,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          sync.repoOf(id) == ownRepo
                              ? 'on your phone'
                              : 'you tested',
                          style: mono(9, look.top),
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (b.at case final at?)
                      Text(
                        _when(context, at, store.now),
                        style: TextStyle(fontSize: 10.5, color: look.sub),
                      ),
                    // Build 347: revert is a quiet ↻ until you tap it;
                    // then type the number to confirm.
                    if (b.ok && b.build < newestOk) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: 'Revert to ${b.build}',
                        child: InkResponse(
                          key: ValueKey('vibe-revert-${b.build}'),
                          radius: 18,
                          onTap: () => _revert(context, b.build, all),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: look.sub.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Icon(
                              Icons.replay_rounded,
                              size: 14,
                              color: look.sub,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                if (!b.ok)
                  Text(
                    'Never reached your phone',
                    style: TextStyle(fontSize: 12, color: red),
                  )
                else if (lines.isEmpty)
                  Text(
                    'No notes for this build.',
                    style: TextStyle(fontSize: 12, color: look.sub),
                  ),
                for (final (i, l) in lines.indexed)
                  InkWell(
                    onTap: i < ids.length
                        ? () => openVibeRun(
                            context,
                            widget.run,
                            id,
                            2,
                            focus: ids[i],
                          )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '› $l',
                        style: TextStyle(fontSize: 12.5, color: look.text),
                      ),
                    ),
                  ),
                // Build 347: ideas that shipped in this build.
                for (final sug in finished[b.build] ?? const <Suggestion>[])
                  InkWell(
                    key: ValueKey('vibe-history-idea-${sug.key}'),
                    onTap: () => showIdeaLog(context, widget.run, sug.key),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: look.ink,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text('✓ done', style: mono(9.5, look.top)),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              sug.brief.title.isNotEmpty
                                  ? sug.brief.title
                                  : sug.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: look.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static String _when(BuildContext context, DateTime at, DateTime now) {
    final l = at.toLocal();
    final t = TimeOfDay.fromDateTime(l).format(context);
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(l.year, l.month, l.day)).inDays;
    if (days == 0) return 'today $t';
    if (days == 1) return 'yesterday $t';
    return '${l.month}/${l.day} $t';
  }

  Future<void> _revert(
    BuildContext context,
    int build,
    List<HistoryBuild> all,
  ) async {
    final store = StoreScope.read(context);
    final sync = VibeSync.of(store);
    final id = widget.listId;
    final undone = <int, List<String>>{
      for (final b in all)
        if (b.build > build && b.ok)
          b.build: [
            for (final c in changesOf(
              widget.run,
              b.build,
              title: b.title,
            ).cases)
              c.title,
            ...changesOf(widget.run, b.build, title: b.title).lines,
          ],
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => _RevertDialog(build: build, undone: undone),
    );
    if (ok != true || !context.mounted) return;
    final text = revertPrompt(
      app: widget.run.appName,
      repo: sync.repoOf(id) ?? '',
      build: build,
      current: installedBuild(sync, id),
      undone: undone,
    );
    await store.setPref(
      _revertKey(id),
      jsonEncode({'b': build, 'at': store.now.toIso8601String()}),
    );
    if (!context.mounted) return;
    await sendToClaude(context, text, run: widget.run);
  }
}

/// "Revert to build 338?": what it undoes, and type the number to confirm.
class _RevertDialog extends StatefulWidget {
  const _RevertDialog({required this.build, required this.undone});
  final int build;
  final Map<int, List<String>> undone;

  @override
  State<_RevertDialog> createState() => _RevertDialogState();
}

class _RevertDialogState extends State<_RevertDialog> {
  String _typed = '';

  @override
  Widget build(BuildContext context) {
    final b = widget.build;
    final match = _typed.trim() == '$b';
    return AlertDialog(
      key: const ValueKey('vibe-revert-dialog'),
      icon: const Icon(Icons.history_rounded, color: Color(0xFFE0A100)),
      title: Text('Revert to build $b?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Claude makes a new build with $b\'s code. It installs like '
              'any update (about 25 min) and your data stays.',
            ),
            if (widget.undone.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'This undoes:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final e in widget.undone.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '• ${e.key}${e.value.isEmpty ? '' : ': ${e.value.join(', ')}'}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFB3261E),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Text('Type $b to confirm:'),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('vibe-revert-type'),
              keyboardType: TextInputType.number,
              onChanged: (v) => setState(() => _typed = v),
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                hintText: '$b',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('vibe-revert-confirm'),
          onPressed: match ? () => Navigator.pop(context, true) : null,
          child: Text('Revert to $b'),
        ),
      ],
    );
  }
}

/// Build 342 (render r-build-bell): "▶ 340", the build on your phone (or
/// the one you last tested), by the app's name on every tab. Tap: History.
class BuildChip extends StatelessWidget {
  const BuildChip({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final sync = VibeSync.of(store);
    if (sync.repoOf(listId) == null) return const SizedBox.shrink();
    final b = installedBuild(sync, listId);
    final n = b > 0 ? b : (sync.snapshotOf(listId)?.release ?? 0);
    if (n <= 0) return const SizedBox.shrink();
    final look = vibeLookFor(store, listId);
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        key: ValueKey('build-chip-$listId'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setVibeTab(store, listId, 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: look.ink.withValues(alpha: 0.12),
            border: Border.all(color: look.ink, width: 1.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '▶ $n',
            style: TextStyle(
              fontFamily: look.statusFont,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: look.ink,
            ),
          ),
        ),
      ),
    );
  }
}
