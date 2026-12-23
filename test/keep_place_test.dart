import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/drafts.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/appointments/appointments.dart';
import 'package:calm_tasks/ui/drafts/drafts.dart';
import 'package:calm_tasks/ui/settings/settings_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/keep_place.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<TaskStore> app(WidgetTester tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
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

  testWidgets('a page opens where you left it', (tester) async {
    final store = await app(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(SettingsScreen.route());
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    final was = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(was, greaterThan(100));
    expect(store.pref('place.SettingsScreen'), isNotNull);
    nav.pop();
    await tester.pumpAndSettle();
    nav.push(SettingsScreen.route());
    await tester.pumpAndSettle();
    final now = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(now, closeTo(was, 1));
  });

  testWidgets('unsent text: pick up where you left off?', (tester) async {
    final store = await app(tester);
    final home = tester.element(find.byType(Scaffold).first);
    showAppointmentSheet(home);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Dentist at noon');
    await tester.pump(const Duration(milliseconds: 500));
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(store.pref('draft.appt.title'), 'Dentist at noon');

    showAppointmentSheet(home);
    await tester.pumpAndSettle();
    // It asks first; the field stays empty until you say yes.
    var field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, '');
    expect(find.text('Pick up where you left off?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-yes')));
    await tester.pumpAndSettle();
    field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, 'Dentist at noon');
    expect(find.text('Pick up where you left off?'), findsNothing);
    // Saving it clears the draft.
    await tester.ensureVisible(find.text('Add appointment'));
    await tester.tap(find.text('Add appointment'));
    await tester.pumpAndSettle();
    expect(store.pref('draft.appt.title'), '');
    showAppointmentSheet(home);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      '',
    );
  });

  testWidgets('× keeps the words in Drafts; Continue brings them back', (
    tester,
  ) async {
    final store = await app(tester);
    final home = tester.element(find.byType(Scaffold).first);
    await store.setQuietPref('draft.appt.title', 'Haircut Friday');
    showAppointmentSheet(home);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('draft-no')));
    await tester.pumpAndSettle();
    // Fresh start; the words are in the Drafts box.
    expect(store.pref('draft.appt.title'), '');
    final box = DraftBox(store).all;
    expect(box.single.text, 'Haircut Friday');
    expect(box.single.source, 'appt');
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    // Drafts: filtered by where they came from; Continue opens it filled.
    Navigator.of(home).push(DraftsScreen.route());
    await tester.pumpAndSettle();
    expect(find.text('Haircut Friday'), findsOneWidget);
    expect(find.byKey(const ValueKey('drafts-filter-appt')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('draft-continue-${box.single.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Pick up where you left off?'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.widgetWithText(TextField, 'Haircut Friday'),
      ),
      findsOneWidget,
    );
    expect(DraftBox(store).all, isEmpty);
  });

  testWidgets('a page that fills in late still goes back to its spot', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    await store.setPref('place.late', '1200');
    final rows = ValueNotifier(3);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          builder: (_, child) => KeepPlace(child: child!),
          home: Place(
            id: 'late',
            child: ValueListenableBuilder(
              valueListenable: rows,
              builder: (_, n, _) => ListView(
                children: [
                  for (var i = 0; i < n; i++)
                    SizedBox(height: 100, child: Text('row $i')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Cards load a moment later.
    rows.value = 60;
    await tester.pump();
    await tester.pump();
    final pos = tester.state<ScrollableState>(find.byType(Scrollable)).position;
    expect(pos.pixels, 1200);
  });
}
