import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

String _cases(int build, String title) => jsonEncode({
  'rev': 3,
  'cases': [
    {
      'id': 'c$build',
      'build': build,
      'area': 'Player',
      'priority': 1,
      'title': title,
      'steps': ['Open it'],
      'expect': 'It works',
    },
  ],
});

void main() {
  testWidgets('project page: refresh from GitHub, Test Run card shortcuts', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load();
    final p = await store.addList('Trailersaver', kind: ListKind.project);
    var published = _cases(60, 'Mute by default');
    final asked = <String>[];
    final sync = VibeSync(
      store,
      get: (u) async {
        final s = u.toString();
        asked.add(s);
        if (s.endsWith('api.github.com/repos/me/trailersaver')) {
          return (
            200,
            utf8.encode(
              jsonEncode({
                'full_name': 'me/trailersaver',
                'name': 'trailersaver',
                'default_branch': 'main',
                'description': 'Game trailers as a screensaver',
              }),
            ),
          );
        }
        if (s.endsWith('me/trailersaver/main/.calm/testrun.json')) {
          return (200, utf8.encode(published));
        }
        return (404, <int>[]);
      },
    );
    VibeSync.use(store, sync);
    await sync.link(p.id, 'me/trailersaver');
    await store.setPref('vibe.testrun.${p.id}', published);

    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    nav.push(ProjectScreen.route(p.id));
    await tester.pumpAndSettle();

    // Build 336: the Test Run card lives in the Tests tab.
    await tester.tap(find.byKey(ValueKey('vibe-tab-${p.id}-tests')));
    await tester.pumpAndSettle();
    final card = find.byKey(ValueKey('project-testrun-${p.id}'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(of: card, matching: find.text('Build 60')),
      findsOneWidget,
    );

    // A new build's cases published: refresh picks them up.
    published = _cases(61, 'Skip openings');
    await tester.tap(find.byKey(const ValueKey('project-refresh')));
    await tester.pumpAndSettle();
    expect(asked, contains('https://api.github.com/repos/me/trailersaver'));
    expect(find.text('Up to date'), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Build 61')),
      findsOneWidget,
    );
    expect(
      store.pref('proj.summary.${p.id}'),
      'Game trailers as a screensaver',
    );

    // Shortcut: Testing opens this project's Test Run.
    await tester.tap(find.byKey(ValueKey('ptr-testing-${p.id}')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('testrun-project'))).data,
      'Trailersaver',
    );
    expect(TestRun.shown(store).projectId, p.id);
    await tester.pump(const Duration(seconds: 3));
  });
}
