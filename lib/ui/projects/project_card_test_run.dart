import 'package:material_ui/material_ui.dart';

import 'vibe_look.dart';
import '../../core/testrun.dart';
import '../../data/test_run.dart';
import '../settings/test_run_home.dart' show checkout, nextBuildNumber;
import '../settings/test_run_screen.dart' show IdeaEditor, TestRunScreen;
import '../store_scope.dart';
import 'vibe_panel.dart' show runFor;

/// Build 253: Test Run shortcuts in a Vibe code project's Today card
/// header (Idea, Bug, Ideas, next build), all for that project.
class CardTestRunChips extends StatelessWidget {
  const CardTestRunChips({
    super.key,
    required this.listId,
    required this.color,
  });
  final int listId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final run = runFor(StoreScope.of(context), listId);
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final next = nextBuildNumber(run);
        final items = run.batchItems;
        final queued = items.ideas.length + items.cases.length;
        Widget chip(
          String key,
          String label,
          VoidCallback onTap, {
          bool strong = false,
        }) => Padding(
          padding: const EdgeInsets.only(right: 5),
          child: Material(
            color: strong ? color : color.withValues(alpha: 0.12),
            shape: StadiumBorder(
              side: BorderSide(color: color.withValues(alpha: 0.3)),
            ),
            child: InkWell(
              key: ValueKey('card-tr-$key-$listId'),
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: strong ? Colors.white : color,
                  ),
                ),
              ),
            ),
          ),
        );
        final nav = Navigator.of(context);
        Future<void> openRun(int tab) async {
          await TestRun.setActive(
            StoreScope.read(context),
            run.projectId == null ? null : listId,
          );
          nav.push(TestRunScreen.route(tab: tab));
        }

        return Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 2),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip('idea', '💡 Idea', () => nav.push(IdeaEditor.forRun(run))),
                chip(
                  'bug',
                  '🐞 Bug',
                  () => nav.push(IdeaEditor.forRun(run, bug: true)),
                ),
                chip('ideas', '💬 ${run.suggestions.length}', () => openRun(1)),
                chip(
                  'next',
                  '🚀 ${next == 0 ? 'Next' : next}'
                      '${queued == 0 ? '' : ' · $queued'}',
                  () => openRun(0),
                  strong: queued > 0,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// What's queued for the project's next build, with Send (to that
/// project's chat) and Edit. Nothing when the queue is empty.
class CardNextBuildBox extends StatelessWidget {
  const CardNextBuildBox({
    super.key,
    required this.listId,
    required this.color,
    this.look,
  });
  final int listId;
  final Color color;

  /// Build 318: on the Vibe coding card (always dark), its look's colors,
  /// so the box is easy to read there.
  final VibeLook? look;

  @override
  Widget build(BuildContext context) {
    final run = runFor(StoreScope.of(context), listId);
    final v = look;
    return ListenableBuilder(
      listenable: run,
      builder: (context, _) {
        final items = run.batchItems;
        final lines = [
          for (final s in items.ideas) ideaTitle(s),
          for (final c in items.cases) c.title,
        ];
        if (lines.isEmpty) return const SizedBox.shrink();
        final next = nextBuildNumber(run);
        final ink = v?.text ?? Color.lerp(color, Colors.black, 0.35)!;
        final head = v?.ink ?? ink;
        final sub = v?.sub ?? ink;
        final font = v?.bodyFont;
        return Container(
          key: ValueKey('card-next-$listId'),
          margin: const EdgeInsets.only(top: 10, right: 8),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(
            color: v == null
                ? color.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.35),
            border: v == null ? null : Border.all(color: v.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: next == 0 ? 'NEXT BUILD' : 'NEXT · BUILD $next',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: head,
                      ),
                    ),
                    TextSpan(
                      text: ' · ${lines.length} queued',
                      style: TextStyle(color: sub),
                    ),
                  ],
                ),
                style: TextStyle(fontSize: 12, color: ink, fontFamily: font),
              ),
              const SizedBox(height: 3),
              for (final l in lines.take(3))
                Text(
                  '• $l',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ink,
                    fontFamily: font,
                  ),
                ),
              if (lines.length > 3)
                Text(
                  '+${lines.length - 3} more',
                  style: TextStyle(fontSize: 12, color: sub, fontFamily: font),
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    key: ValueKey('card-next-send-$listId'),
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      // Build 318: always light words on the app's color.
                      foregroundColor:
                          ThemeData.estimateBrightnessForColor(color) ==
                              Brightness.dark
                          ? Colors.white
                          : const Color(0xFF14182A),
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => checkout(context, run),
                    icon: const Icon(Icons.rocket_launch_rounded, size: 16),
                    label: Text('Send to ${run.appName} chat'),
                  ),
                  OutlinedButton(
                    key: ValueKey('card-next-edit-$listId'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: const StadiumBorder(),
                      foregroundColor: ink,
                      side: v == null ? null : BorderSide(color: v.border),
                    ),
                    onPressed: () async {
                      final nav = Navigator.of(context);
                      await TestRun.setActive(
                        StoreScope.read(context),
                        run.projectId == null ? null : listId,
                      );
                      nav.push(TestRunScreen.route());
                    },
                    child: const Text('Edit'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
