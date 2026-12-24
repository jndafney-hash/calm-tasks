import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/app_nav.dart';
import 'package:calm_tasks/ui/tools/heb_check.dart';
import 'package:calm_tasks/ui/tools/shopping_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('checked labels', () {
    final now = DateTime(2026, 12, 24, 9);
    expect(checkedLabel(DateTime(2026, 12, 24), now), 'checked today');
    expect(checkedLabel(DateTime(2026, 12, 23), now), 'checked yesterday');
    expect(checkedLabel(DateTime(2026, 12, 20), now), 'checked 4 days ago');
    expect(checkedLabel(DateTime(2026, 12, 3), now), 'checked Dec 3');
  });

  testWidgets('H-E-B button: price asked, saved and shown with its date', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final list = ShoppingList.of(store);
    await list.add('Milk');
    final milk = list.items.single;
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
    appNavigator.currentState!.push(ShoppingScreen.route());
    await tester.pumpAndSettle();

    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('calm_tasks/links'),
      (c) async {
        opened.add('${(c.arguments as Map)['uri']}');
        return true;
      },
    );
    await tester.tap(find.byKey(ValueKey('heb-check-${milk.id}')));
    await tester.pumpAndSettle();
    expect(opened.single, contains('heb.com/search'));
    expect(opened.single, contains('Milk'));
    // Nothing asked until you come back from H-E-B.
    expect(find.text('H-E-B price for Milk?'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('H-E-B price for Milk?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('heb-price-field')),
      '3.48',
    );
    await tester.tap(find.byKey(const ValueKey('heb-price-save')));
    await tester.pumpAndSettle();

    final now = list.items.single;
    expect(list.optionOf(now)?.priceAt('heb'), 3.48);
    expect(list.checkedAt(now, 'heb'), isNotNull);
    expect(find.textContaining('checked today'), findsOneWidget);

    // Next time it's prefilled (couldn't open H-E-B: asks right away).
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('calm_tasks/links'),
      (c) async => false,
    );
    await tester.tap(find.byKey(ValueKey('heb-check-${milk.id}')));
    await tester.pumpAndSettle();
    expect(find.text('3.48'), findsWidgets);
    expect(find.textContaining('Last time: \$3.48'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
  });
}
