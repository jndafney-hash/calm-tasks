import 'dart:io';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/plants.dart';
import 'package:calm_tasks/data/plants.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final guideRaw = File('assets/plants/guide.json').readAsStringSync();

  test('the guide loads and every entry is complete', () {
    final g = parseGuide(guideRaw);
    expect(g.length, greaterThanOrEqualTo(60));
    for (final p in g) {
      expect(p.light, isNotEmpty, reason: p.key);
      expect(p.waterTip, isNotEmpty, reason: p.key);
      expect(p.tips, isNotEmpty, reason: p.key);
      expect(p.pets, isNotEmpty, reason: p.key);
    }
    expect(g.where((p) => p.matches('devil')).single.name, 'Pothos');
  });

  test('watering schedule, labels and widget waterings', () {
    final now = DateTime(2026, 12, 22, 9);
    var p = Plant(id: 'a', name: 'Fern', waterDays: 3);
    expect(waterLabel(p, now), 'Water today');
    p = p.wateredAt(DateTime(2026, 12, 20, 18));
    expect(p.daysLeft(now), 1);
    expect(waterLabel(p, now), 'Water tomorrow');
    expect(waterLabel(p, DateTime(2026, 12, 25)), '2 days overdue');
    expect(p.thirsty(now), isFalse);
    final merged = mergeWidgetWaterings([
      p,
    ], '{"a":[${DateTime(2026, 12, 22, 8).millisecondsSinceEpoch}]}')!;
    expect(merged.single.lastWatered, DateTime(2026, 12, 22, 8));
    expect(merged.single.watered.length, 2);
    // Already folded in: nothing new the second time.
    expect(
      mergeWidgetWaterings(
        merged,
        '{"a":[${DateTime(2026, 12, 22, 8).millisecondsSinceEpoch}]}',
      ),
      isNull,
    );
    final back = parsePlants(encodePlants(merged)).single;
    expect(back.watered, merged.single.watered);
  });

  testWidgets('add a plant from the guide, water it, read its care', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: true);
    final plants = PlantStore(store, loadGuide: () async => guideRaw);
    // Use this one (with the guide) for the store.
    PlantStore.of(store);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final shared = PlantStore.of(store)..guide = plants.guide;
    await tester.dragUntilVisible(
      find.text('Plants'),
      find
          .descendant(
            of: find.byType(ReorderableListView),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(-200, 0),
    );
    await tester.ensureVisible(find.text('Plants'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plants'));
    await tester.pumpAndSettle();
    expect(find.text('No plants yet'), findsOneWidget);
    await tester.tap(find.text('Add a plant'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'monst');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monstera'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      'Big monstera',
    );
    await tester.tap(find.text('Watered it today'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Big monstera'), findsOneWidget);
    expect(find.text('Water today'), findsOneWidget);
    await tester.tap(find.byTooltip('Watered'));
    await tester.pumpAndSettle();
    expect(find.text('Water in 7 days'), findsOneWidget);
    expect(shared.plants.single.guideKey, 'monstera');
    await tester.tap(find.text('Big monstera'));
    await tester.pumpAndSettle();
    expect(find.text('Light'), findsOneWidget);
    await tester.dragUntilVisible(
      find.textContaining('moss pole'),
      find.byType(CustomScrollView).last,
      const Offset(0, -200),
    );
    expect(find.text('Tips'), findsOneWidget);
    expect(find.textContaining('moss pole'), findsOneWidget);
  });
}
