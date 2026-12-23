import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/settings/run_theme.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets("a project's Test Run takes its colors", (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load();
    final p = await store.addList(
      'Trailersaver',
      kind: ListKind.project,
      color: 0xFFD03A3A,
    );
    await VibeSync.of(store).link(p.id, 'me/trailersaver');
    await store.setPref(
      'vibe.testrun.${p.id}',
      jsonEncode({'rev': 3, 'cases': []}),
    );
    // A cached icon color wins over the list color.
    await store.setPref('logo.${p.id}', '/logos/ts.png');
    await store.setPref('logo.seed.${p.id}', '/logos/ts.png|${0xFF2E7D32}');
    expect(projectSeed(store, p.id), const Color(0xFF2E7D32));
    await store.setPref('logo.${p.id}', '');
    expect(projectSeed(store, p.id), const Color(0xFFD03A3A));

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
    nav.push(TestRunScreen.route());
    await tester.pumpAndSettle();
    Color primary() =>
        Theme.of(tester.element(find.byKey(const ValueKey('testrun-project'))))
            .colorScheme
            .primary;
    final calm = primary();
    await TestRun.setActive(store, p.id);
    await tester.pumpAndSettle();
    final ts = primary();
    expect(ts, isNot(calm));
    final hsl = HSLColor.fromColor(ts);
    // Reddish, from the project's color.
    expect(hsl.hue < 30 || hsl.hue > 330, isTrue, reason: '$hsl');
    await tester.pump(const Duration(seconds: 2));
  });
}
