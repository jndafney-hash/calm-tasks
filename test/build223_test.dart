import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the Projects view remembers which kind it shows', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    expect(shownKind(store), AreaKind.hobby);
    await setShownKind(store, AreaKind.venture);
    expect(shownKind(store), AreaKind.venture);
    await setShownKind(store, AreaKind.home);
    expect(shownKind(store), AreaKind.home);
    await setShownKind(store, AreaKind.hobby);
    expect(store.pref('projects.kind'), '');
  });

  test('every kind has its own color, icon and add label', () {
    expect(AreaKind.values.map((k) => k.color).toSet().length, 3);
    expect(AreaKind.venture.addLabel, 'Venture');
    expect(AreaKind.home.icon, Icons.home_rounded);
  });

  testWidgets('tap the title to switch kinds; the add button follows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final games = await store.addList('Video games', kind: ListKind.folder);
    final shop = await store.addList('Etsy shop', kind: ListKind.folder);
    await setAreaKind(store, shop.id, AreaKind.venture);
    await store.setPref('today_mode', 'projects');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kind-hobby')), findsOneWidget);
    // Build 376: game cards show the name in capitals.
    expect(find.text(games.name.toUpperCase()), findsWidgets);
    expect(find.text(titleCase(shop.name)), findsNothing);

    // Build 251: the kind title itself switches.
    await tester.tap(find.byKey(const ValueKey('kind-hobby')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('kind-pick-venture')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('kind-venture')), findsOneWidget);
    // Build 241: three green add buttons, one per kind.
    for (final k in ['hobby', 'venture', 'home']) {
      expect(find.byKey(ValueKey('kind-add-$k')), findsOneWidget);
    }
    expect(find.text(titleCase(shop.name)), findsWidgets);
    expect(find.text(titleCase(games.name)), findsNothing);
  });

  test('an old passed branch check no longer shows Building for good', () {
    final now = DateTime.utc(2026, 12, 24, 5);
    RunInfo check(int n, Duration ago) => RunInfo(
      title: 'x',
      number: n,
      branch: 'claude/x',
      status: 'completed',
      conclusion: 'success',
      started: now.subtract(ago + const Duration(minutes: 3)),
      updated: now.subtract(ago),
    );
    expect(
      buildsInFlight(
        [check(33, const Duration(hours: 2))],
        current: 0,
        now: now,
      ),
      isEmpty,
    );
    expect(
      buildsInFlight(
        [check(33, const Duration(minutes: 2))],
        current: 0,
        now: now,
      ).single.build,
      34,
    );
  });
}
