import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/task_fields.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/appointments/appointments.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
    await tester.tap(find.text('New appointment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Dentist');
    await tester.enterText(
      find.widgetWithText(TextField, 'Where (optional)'),
      '12 Main St',
    );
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
    await tester.tap(find.text('New appointment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What'), 'Therapy');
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
  });
}
