import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/calendar.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/smart_add.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/appointments/appointments.dart';
import 'package:calm_tasks/ui/widgets/when_picker.dart';
import 'package:calm_tasks/core/places.dart';
import 'package:calm_tasks/platform/place_search.dart';
import 'package:calm_tasks/platform/weather_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    placeSearch = PlaceSearch(get: (_) async => '{}');
    placeNear = (_) async => null;
    placeLocationAsk = (_) async {};
  });

  test('place search: Photon answers and Google Maps links', () {
    const body = '''{"features":[
      {"properties":{"name":"Smile Dental","housenumber":"12","street":"Main Street","city":"Portland","state":"Oregon","postcode":"97201"}},
      {"properties":{"housenumber":"12","street":"Main Street","city":"Portland","state":"Oregon"}},
      {"properties":{"housenumber":"12","street":"Main Street","city":"Portland","state":"Oregon"}},
      {"properties":{}}
    ]}''';
    final hits = parsePhoton(body);
    expect(hits.map((h) => h.full), [
      'Smile Dental, 12 Main Street, Portland, Oregon 97201',
      '12 Main Street, Portland, Oregon',
    ]);
    expect(parsePhoton('not json'), isEmpty);
    expect(
      directionsUri('12 Main St, Portland').toString(),
      'https://www.google.com/maps/dir/?api=1&destination=12+Main+St%2C+Portland',
    );
    expect(
      mapsSearchUri('Smile Dental').queryParameters['query'],
      'Smile Dental',
    );
  });

  testWidgets('Where suggests addresses; the address on the card is the link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    placeSearch = PlaceSearch(
      get: (u) async {
        asked.add(u.queryParameters['q']!);
        return '{"features":[{"properties":{"name":"Smile Dental","housenumber":"12","street":"Main Street","city":"Portland","state":"Oregon"}}]}';
      },
    );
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
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Dentist');
    await tester.enterText(
      find.widgetWithText(TextField, 'Where (optional)'),
      'smile den',
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(asked, ['smile den']);
    expect(find.text('Check it on Google Maps'), findsOneWidget);
    // No location here: a tip instead of "Nearby first".
    expect(find.byKey(const ValueKey('near-hint')), findsOneWidget);
    await tester.ensureVisible(find.text('Smile Dental'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Smile Dental'));
    await tester.pumpAndSettle();
    expect(
      find.text('Smile Dental, 12 Main Street, Portland, Oregon'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();
    expect(asked, hasLength(1));
    expect(find.text('Directions'), findsNothing);
    expect(
      find.text('Smile Dental, 12 Main Street, Portland, Oregon'),
      findsOneWidget,
    );
  });

  testWidgets('Appointments tab: add one with a place', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: true);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Appointments'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Appointments'));
    await tester.pumpAndSettle();
    expect(find.text('No appointments coming up'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Dentist');
    await tester.enterText(
      find.widgetWithText(TextField, 'Where (optional)'),
      '12 Main St',
    );
    // Let the address search answer first: it moves the button.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();

    final listId = appointmentListId(store);
    expect(listId, isNotNull);
    final t = store.index.tasks.singleWhere((t) => t.listId == listId);
    expect(t.title, 'Dentist');
    expect(t.reminders, [60]);
    expect(t.due, DateTime(2026, 12, 23));
    expect(t.dueMinutes, 9 * 60);
    expect(t.reminder, 60);
    expect(store.fieldsFor(t.id).single.kind, FieldKind.address);
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text('12 Main St'), findsOneWidget);
    expect(find.text('TOMORROW · DEC 23'), findsOneWidget);
    expect(store.pref('today_mode'), 'appointments');
  });

  testWidgets('remote appointment with a Zoom link shows Join', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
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
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Therapy');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remote'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Zoom or meeting link (optional)'),
      'https://us02web.zoom.us/j/123456789',
    );
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();
    final t = store.index.tasks.single;
    expect(meetingOf(store, t.id), 'https://us02web.zoom.us/j/123456789');
    expect(placeOf(store, t.id), isNull);
    expect(find.text('Remote · Zoom'), findsOneWidget);
    expect(find.text('Join Zoom'), findsOneWidget);

    // Details: the Join button stands in for the link itself.
    await tester.tap(find.text('Therapy'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Join Zoom'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Join Zoom'), findsOneWidget);
    expect(find.textContaining('us02web.zoom.us'), findsNothing);
  });

  test('appointments stay out of Tasks but show on the calendar', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final appts = await ensureAppointmentList(store);
    final a = await store.addTask(
      title: 'Dentist',
      listId: appts,
      due: DateTime(2026, 12, 22),
      dueMinutes: 14 * 60,
    );
    final t = await store.addTask(
      title: 'Laundry',
      due: DateTime(2026, 12, 22),
    );
    final home = store.index.home(
      store.now,
      without: store.index.listAndDescendants(appts),
    );
    final shown = home.values.expand((l) => l).map((x) => x.id).toSet();
    expect(shown, contains(t.id));
    expect(shown, isNot(contains(a.id)));
    expect(
      store.index.leftToday(
        store.now,
        without: store.index.listAndDescendants(appts),
      ),
      1,
    );
    final day = tasksByDay(store.index)['2026-12-22']!.map((x) => x.id);
    expect(day, containsAll([a.id, t.id]));
  });

  testWidgets('picked date and Morning pill stick (keyboard redraws)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9), // a Tuesday
    );
    await store.load(seed: false);
    await store.setPref('time_morning', '${7 * 60 + 30}');
    await store.setPref('today_mode', 'appointments');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('add-appointment')));
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next week'));
    await tester.pumpAndSettle();
    // Typing (keyboard / redraws) must not undo the date.
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Haircut');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Morning'));
    await tester.tap(find.textContaining('Morning'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();
    final t = store.index.tasks.single;
    expect(t.due, DateTime(2026, 12, 28));
    expect(t.dueMinutes, 7 * 60 + 30);

    // Picked day in the calendar + Repeat (replaces typing a date).
    await tester.tap(find.byKey(const ValueKey('add-appointment')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Therapy');
    await tester.pumpAndSettle();
    expect(find.text('Type a date'), findsNothing);
    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Every Wednesday'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every Wednesday'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();
    final th = store.index.tasks.singleWhere((x) => x.title == 'Therapy');
    expect(th.due, DateTime(2026, 12, 30));
    expect(th.repeat, Repeat(RepeatUnit.week, weekdays: const {3}));
    expect(find.textContaining('Every week'), findsWidgets);
  });

  test('typed dates', () {
    final now = DateTime(2026, 12, 22, 9);
    expect(parseTypedDate('12/28', now), DateTime(2026, 12, 28));
    expect(parseTypedDate('1/5', now), DateTime(2027, 1, 5));
    expect(parseTypedDate('12/28/27', now), DateTime(2027, 12, 28));
    expect(parseTypedDate('2027-03-04', now), DateTime(2027, 3, 4));
    expect(parseTypedDate('Dec 30', now), DateTime(2026, 12, 30));
    expect(parseTypedDate('fri', now), DateTime(2026, 12, 25));
    expect(parseTypedDate('tomorrow', now), DateTime(2026, 12, 23));
    expect(parseTypedDate('2/30', now), isNull);
    expect(parseTypedDate('dec 28 buy milk', now), isNull);
    expect(nextMonth(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
  });
}
