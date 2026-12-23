import 'package:material_ui/material_ui.dart';

import '../../data/test_run.dart';
import '../../data/vibe_sync.dart';
import '../settings/build_verdict.dart';
import '../settings/test_run_screen.dart' show IdeaEditor, TestRunScreen;
import '../store_scope.dart';
import '../widgets/bubble_card.dart';
import 'vibe_panel.dart' show runFor, vibeColor;

/// A Vibe code project's Test Run on its page: the newest build and how
/// it went, with shortcuts into that project's Test Run (new idea, bug,
/// suggestions, testing, changelog).
class ProjectTestRunCard extends StatelessWidget {
  const ProjectTestRunCard({super.key, required this.listId});
  final int listId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final run = runFor(store, listId);
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final build = run.currentBuild;
        final v = build > 0 ? run.buildVerdict(build) : null;
        final ideas = run.suggestions.length;
        final toTest = run.toTest.length;
        Future<void> open(Route<void> Function() route) async {
          final nav = Navigator.of(context);
          await TestRun.setActive(store, run.projectId == null ? null : listId);
          nav.push(route());
        }

        Widget chip(String key, IconData icon, String label, VoidCallback f) =>
            ActionChip(
              key: ValueKey('ptr-$key-$listId'),
              shape: const StadiumBorder(),
              avatar: Icon(icon, size: 18),
              label: Text(label),
              onPressed: f,
            );
        return BubbleCard(
          key: ValueKey('project-testrun-$listId'),
          tint: vibeColor,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => open(TestRunScreen.route),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.fact_check_rounded,
                        color: vibeColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Test Run',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const Spacer(),
                      if (v != null) ...[
                        buildVerdictMark(v),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          build == 0 ? 'No builds yet' : 'Build $build',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    chip(
                      'idea',
                      Icons.lightbulb_outline_rounded,
                      'New idea',
                      () => open(IdeaEditor.route),
                    ),
                    chip(
                      'bug',
                      Icons.bug_report_outlined,
                      'Bug',
                      () => open(() => IdeaEditor.route(null, true)),
                    ),
                    chip(
                      'ideas',
                      Icons.forum_outlined,
                      ideas == 0 ? 'Suggestions' : 'Suggestions · $ideas',
                      () => open(() => TestRunScreen.route(tab: 1)),
                    ),
                    chip(
                      'testing',
                      Icons.checklist_rounded,
                      toTest == 0 ? 'Testing' : 'To test · $toTest',
                      () => open(() => TestRunScreen.route(tab: 2)),
                    ),
                    if (build > 0)
                      chip(
                        'verdict',
                        Icons.rate_review_outlined,
                        v == null ? 'How did it go?' : 'Change verdict',
                        () => showBuildVerdict(
                          context,
                          run: run,
                          build: build,
                          listId: listId,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The project page's refresh: GitHub, then the Test Run cases.
Future<bool> refreshVibeProject(BuildContext context, int listId) async {
  final store = StoreScope.read(context);
  final ok = await VibeSync.of(store).refreshProject(listId);
  if (ok) await runFor(store, listId).refreshCases();
  return ok;
}
