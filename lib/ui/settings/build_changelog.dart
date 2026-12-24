import 'package:material_ui/material_ui.dart';

import '../../core/testrun.dart';
import '../../core/vibe.dart';
import '../../data/task_store.dart';
import '../../data/vibe_sync.dart';
import '../../data/test_run.dart';
import '../store_scope.dart';
import '../projects/project_extras_ui.dart' show changesSince, summarizeChange;
import 'test_run_screen.dart';

const _ok = Color(0xFF3DA35D);
const _bad = Color(0xFFD9534F);
const _meh = Color(0xFFE0A21E);

/// A project's build that's out but not tested yet (null: none, or
/// Calm Tasks, which updates itself).
int? readyBuildOf(TaskStore store, TestRun run) {
  final id = run.projectId;
  if (id == null) return null;
  final st = VibeSync.of(store).stateOf(id);
  return st?.kind == VibeKind.ready && st!.build > 0 ? st.build : null;
}

/// Which cases the changelog lists.
enum ChangelogShow { all, unchecked, failed }

/// Every test case, grouped by the build it shipped in, newest build on
/// top, with how each went (build 217). One widget for Test Run's
/// changelog, a project's page and its Today card's "Changes", so they
/// always match. [builds]: how many builds show before "older".
class BuildChangelog extends StatefulWidget {
  const BuildChangelog({
    super.key,
    required this.run,
    this.builds = 3,
    this.readyBuild,
    this.focusBuild,
    this.listId,
  });
  final TestRun run;
  final int builds;

  /// Opened from a "Build 79 ↗" link: shown, highlighted, scrolled to.
  final int? focusBuild;

  /// The project (for builds you dismissed).
  final int? listId;

  /// A build that's out but not on your phone yet ("Ready to test").
  final int? readyBuild;

  @override
  State<BuildChangelog> createState() => _BuildChangelogState();
}

class _BuildChangelogState extends State<BuildChangelog> {
  var _show = ChangelogShow.all;
  late var _older = widget.focusBuild != null;
  final _focusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.focusBuild != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _focusKey.currentContext;
        if (c != null && c.mounted) {
          Scrollable.ensureVisible(
            c,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            alignment: 0.1,
          );
        }
      });
    }
  }

  bool _keep(Verdict? v) => switch (_show) {
    ChangelogShow.all => true,
    ChangelogShow.unchecked => v == null,
    ChangelogShow.failed => v?.bad == true,
  };

  Future<void> _open(TestCase c) async {
    final store = StoreScope.read(context);
    final nav = Navigator.of(context);
    await TestRun.setActive(store, widget.run.projectId);
    nav.push(TestRunScreen.route(tab: 2, focus: c.id));
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final scheme = Theme.of(context).colorScheme;
    final results = run.results;
    final byBuild = <int, List<TestCase>>{};
    for (final c in run.cases) {
      if (c.build > 0) (byBuild[c.build] ??= []).add(c);
    }
    final all = byBuild.keys.toList()..sort((a, b) => b.compareTo(a));
    final deleted = run.deletedBuilds;
    final builds = [
      for (final b in all)
        if (!deleted.contains(b) &&
            byBuild[b]!.any((c) => _keep(results[c.id]?.verdict)))
          b,
    ];
    final gone = [
      for (final b in all)
        if (deleted.contains(b)) b,
    ];
    final shown = _older ? builds : builds.take(widget.builds).toList();
    final hidden = builds.length - shown.length;
    return Column(
      key: const ValueKey('build-changelog'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Row(
            children: [
              for (final (s, label) in [
                (ChangelogShow.all, 'All tests'),
                (ChangelogShow.unchecked, 'Not checked'),
                (ChangelogShow.failed, 'Failed'),
              ])
                Expanded(
                  child: GestureDetector(
                    key: ValueKey('changelog-show-${s.name}'),
                    onTap: () => setState(() => _show = s),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: _show == s ? scheme.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: _show == s
                            ? const [
                                BoxShadow(
                                  blurRadius: 4,
                                  color: Color(0x22000000),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _show == s
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (builds.isEmpty)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              all.isEmpty
                  ? 'Builds show here with every test they shipped with.'
                  : 'Nothing here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
        // A linked build with no test cases: its change list (build 239).
        if (widget.focusBuild case final f? when !byBuild.containsKey(f))
          _Plain(
            key: _focusKey,
            number: f,
            label: _label(run, f),
            lines: [
              for (final g in changesSince(run, f - 1, f))
                if (g.$1 == f) ...g.$2,
            ],
          ),
        for (final b in shown)
          _Build(
            key: b == widget.focusBuild ? _focusKey : null,
            focused: b == widget.focusBuild,
            number: b,
            label: _label(run, b),
            cases: [
              for (final c in byBuild[b]!)
                if (_keep(results[c.id]?.verdict)) c,
            ],
            total: byBuild[b]!.length,
            worked: byBuild[b]!
                .where((c) => results[c.id]?.verdict == Verdict.works)
                .length,
            results: results,
            onCase: _open,
          ),
        if (hidden > 0)
          TextButton(
            key: const ValueKey('changelog-older'),
            onPressed: () => setState(() => _older = true),
            child: Text('▾ Build ${builds[shown.length]} and older'),
          ),
        // Build 245: tests you deleted, still listed, with Restore.
        if (gone.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 18, 4, 2),
            child: Text(
              'DELETED',
              key: const ValueKey('changelog-deleted'),
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final b in gone)
            Opacity(
              opacity: 0.6,
              child: Row(
                key: ValueKey('changelog-deleted-$b'),
                children: [
                  Expanded(
                    child: Text(
                      'Build $b · ${byBuild[b]!.length} test'
                      '${byBuild[b]!.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  TextButton(
                    key: ValueKey('changelog-restore-$b'),
                    onPressed: () async {
                      await run.restoreBuildReport(b, () {
                        final t = StoreScope.read(context).trash
                            .where(
                              (t) =>
                                  t.kind == 'buildreport' &&
                                  t.data['build'] == b &&
                                  t.data['project'] == run.projectId,
                            )
                            .firstOrNull;
                        return BuildVerdict.fromJson(t?.data['v']);
                      }());
                      if (mounted) setState(() {});
                    },
                    child: const Text('Restore'),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  String _label(TestRun run, int b) {
    final id = widget.listId;
    if (id != null &&
        VibeSync.of(StoreScope.read(context)).dismissedOf(id).contains(b)) {
      return 'Dismissed';
    }
    final v = run.buildVerdict(b)?.verdict;
    if (v != null) {
      return switch (v) {
        Verdict.works => 'Tested · worked',
        Verdict.partly => 'Tested · not quite',
        Verdict.problem => "Tested · didn't work",
      };
    }
    if (b == widget.readyBuild) return 'Ready to test';
    if (b == run.currentBuild) return 'On your phone';
    return 'Not tested yet';
  }
}

class _Build extends StatelessWidget {
  const _Build({
    super.key,
    this.focused = false,
    required this.number,
    required this.label,
    required this.cases,
    required this.total,
    required this.worked,
    required this.results,
    required this.onCase,
  });
  final bool focused;
  final int number;
  final String label;
  final List<TestCase> cases;
  final int total;
  final int worked;
  final Map<String, CaseResult> results;
  final void Function(TestCase) onCase;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Most important first.
    final sorted = [...cases]..sort((a, b) => a.priority.compareTo(b.priority));
    final col = Column(
      key: ValueKey('changelog-build-$number'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 14, 4, 4),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: scheme.onSurface,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Build $number',
                  style: TextStyle(
                    color: scheme.surface,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '$worked of $total ✓',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final c in sorted)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Material(
              color: scheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                key: ValueKey('changelog-case-${c.id}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () => onCase(c),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  child: Row(
                    children: [
                      PriorityBadge(c.priority),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          c.title,
                          style: const TextStyle(fontSize: 13.5),
                        ),
                      ),
                      _mark(results[c.id]?.verdict, scheme),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return focused ? _Highlight(child: col) : col;
  }

  Widget _mark(Verdict? v, ColorScheme scheme) {
    final (icon, color) = switch (v) {
      Verdict.works => (Icons.check_circle_rounded, _ok),
      Verdict.partly => (Icons.remove_circle_rounded, _meh),
      Verdict.problem => (Icons.cancel_rounded, _bad),
      null => (Icons.check_box_outline_blank_rounded, scheme.outline),
    };
    return Icon(icon, size: 20, color: color);
  }
}

/// The build a link opened: a soft yellow outline.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('changelog-focus'),
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE2C27A), width: 2),
    ),
    child: child,
  );
}

/// A build with no test cases (from a link): its change list.
class _Plain extends StatelessWidget {
  const _Plain({
    super.key,
    required this.number,
    required this.label,
    required this.lines,
  });
  final int number;
  final String label;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Highlight(
      child: Column(
        key: ValueKey('changelog-build-$number'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 12, 4, 4),
            child: Text(
              'Build $number · $label',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          if (lines.isEmpty)
            Text(
              'No change list for this build.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('•  ${summarizeChange(l)}'),
            ),
        ],
      ),
    );
  }
}

/// P1 red … P4 green.
class PriorityBadge extends StatelessWidget {
  const PriorityBadge(this.priority, {super.key});
  final int priority;

  @override
  Widget build(BuildContext context) {
    final c = switch (priority) {
      1 => _bad,
      2 => _meh,
      3 => const Color(0xFF9AA5A8),
      _ => _ok,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'P$priority',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A page of just the changelog (from a Today card's "Changes").
class ChangelogScreen extends StatelessWidget {
  const ChangelogScreen({
    super.key,
    required this.run,
    required this.title,
    this.readyBuild,
    this.focusBuild,
    this.listId,
  });
  final TestRun run;
  final String title;
  final int? readyBuild;
  final int? focusBuild;
  final int? listId;

  static Route<void> route(
    TestRun run,
    String title, {
    int? readyBuild,
    int? focusBuild,
    int? listId,
  }) => MaterialPageRoute(
    builder: (_) => ChangelogScreen(
      run: run,
      title: title,
      readyBuild: readyBuild,
      focusBuild: focusBuild,
      listId: listId,
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('$title · Changes')),
    body: ListenableBuilder(
      listenable: run,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          BuildChangelog(
            run: run,
            builds: 6,
            readyBuild: readyBuild,
            focusBuild: focusBuild,
            listId: listId,
          ),
        ],
      ),
    ),
  );
}
