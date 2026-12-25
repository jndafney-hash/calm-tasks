import 'package:material_ui/material_ui.dart';

import '../data/notify_links.dart';
import '../data/test_run.dart';
import '../data/vibe_sync.dart';
import 'projects/build_rings.dart' show pickRingKey;
import 'projects/project_screen.dart';
import 'projects/render_review.dart';
import 'projects/vibe_panel.dart' show runFor;
import 'projects/vibe_tabs.dart' show setVibeTab;
import 'settings/test_run_screen.dart' show TestRunScreen;
import 'store_scope.dart';

/// Build 334: opens what a tapped notification was about. Returns false
/// if [action] isn't a notification link (or its app is gone).
Future<bool> openNotifyLink(
  BuildContext context,
  NavigatorState nav,
  String action,
) async {
  final link = parseNotifyLink(action);
  if (link == null) return false;
  final store = StoreScope.read(context);
  final listId = VibeSync.of(store).links[link.repo];
  if (listId == null || store.index.list(listId) == null) return false;
  nav.popUntil((r) => r.isFirst);
  // Build 336: the right tab first: Tests for a build to test, Current
  // (Decide now) for the rest.
  await setVibeTab(store, listId, link.kind == 'vibe_test' ? 3 : 0);
  // Build 342: a bell (or failed build) opens Current on that build's ring.
  if (link.kind == 'vibe_build' || link.kind == 'vibe_fail') {
    await store.setQuietPref(pickRingKey(listId), link.arg);
  }
  // The app's page first, so Back lands somewhere that makes sense.
  nav.push(ProjectScreen.route(listId));
  switch (link.kind) {
    case 'vibe_test':
      final build = int.tryParse(link.arg) ?? 0;
      final run = runFor(store, listId);
      await TestRun.setActive(store, run.projectId == null ? null : listId);
      // The first thing still to test in that build.
      final first = run.toTest
          .where((c) => build <= 0 || c.build == build)
          .firstOrNull;
      nav.push(TestRunScreen.route(tab: 2, focus: first?.id));
    case 'vibe_render':
      if (link.arg.isNotEmpty) {
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                RenderReviewPage(listId: listId, renderId: link.arg),
          ),
        );
      }
    default:
      // Failed builds and questions: the app's page shows them on top.
      break;
  }
  return true;
}
