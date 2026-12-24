import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/saved_places.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/platform/place_search.dart';
import 'package:calm_tasks/platform/weather_service.dart';
import 'package:calm_tasks/ui/places/saved_places.dart';
import 'package:calm_tasks/ui/settings/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  placeSearch = PlaceSearch(get: (_) async => '{}');
  placeNear = (_) async => null;
  placeLocationAsk = (_) async {};
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 22, 9),
  );
  await store.load(seed: false);
  await store.setPref('today_mode', 'appointments');
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

void main() {
  test('saved places: Home and Work always first, bad text is safe', () {
    expect(parsePlaces(null).map((p) => p.id), ['home', 'work']);
    expect(parsePlaces('nope').map((p) => p.id), ['home', 'work']);
    final l = parsePlaces(
      encodePlaces([
        const SavedPlace(id: 'p1', name: 'Gym', icon: 'gym', color: 1),
        const SavedPlace(id: 'work', name: 'Office', address: '1 Main St'),
      ]),
    );
    expect(l.map((p) => p.name), ['Home', 'Office', 'Gym']);
    expect(l[1].address, '1 Main St');
    expect(l[2].icon, 'gym');
    expect(l[2].builtIn, isFalse);
  });

  testWidgets('Set Home from the sheet, then the pill fills Where', (
    tester,
  ) async {
    final store = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Dinner');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Set Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set Home'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Home'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Address'),
      '5 Elm St, Portland',
    );
    await tester.tap(find.text('Save place'));
    await tester.pumpAndSettle();
    expect(savedPlaces(store).first.address, '5 Elm St, Portland');
    // Where got the address; the pill now says Home.
    expect(find.text('5 Elm St, Portland'), findsOneWidget);
    // (The bottom bar has a Home tab too since build 179.)
    expect(find.text('Home'), findsNWidgets(2));
  });

  testWidgets('Settings: add your own place with an icon and color', (
    tester,
  ) async {
    final store = await _open(tester);
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(SettingsScreen.route());
    await tester.pumpAndSettle();
    // Lower on the page now (Vibe code projects is above).
    await tester.scrollUntilVisible(
      find.text('Add a place'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a place'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Gym');
    await tester.enterText(
      find.widgetWithText(TextField, 'Address'),
      '9 Oak Ave',
    );
    await tester.tap(find.byIcon(Icons.fitness_center_rounded));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save place'));
    await tester.tap(find.text('Save place'));
    await tester.pumpAndSettle();
    final gym = savedPlaces(store).last;
    expect(gym.name, 'Gym');
    expect(gym.icon, 'gym');
    expect(gym.address, '9 Oak Ave');
    expect(find.text('Gym'), findsOneWidget);
  });
}
