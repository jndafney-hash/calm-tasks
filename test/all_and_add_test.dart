import 'package:calm_tasks/data/goals.dart';
import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _open(WidgetTester tester, {String mode = 'tasks'}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 22, 9),
  );
  await store.load(seed: true);
  await store.setPref('today_mode', mode);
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

Future<void> _tapAll(WidgetTester tester) async {
  final f = find.byKey(const ValueKey('all-for-view'));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('All link follows the view', (tester) async {
    final store = await _open(tester);
    expect(find.text('All tasks'), findsOneWidget);
    await _tapAll(tester);
    expect(find.textContaining('All tasks ·'), findsOneWidget);
    expect(find.text('Say hello to Calm Tasks'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await store.setPref('today_mode', 'projects');
    await tester.pumpAndSettle();
    expect(find.text('All projects'), findsOneWidget);
    await _tapAll(tester);
    expect(find.textContaining('All projects ·'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await store.setPref('today_mode', 'appointments');
    await tester.pumpAndSettle();
    await _tapAll(tester);
    expect(find.textContaining('All appointments ·'), findsOneWidget);
    expect(find.text('Nothing coming up'), findsOneWidget);
  });

  testWidgets('+ in Appointments opens the appointment sheet', (tester) async {
    await _open(tester, mode: 'appointments');
    await tester.longPress(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Add appointment'), findsOneWidget);
  });

  testWidgets('+ in Projects; hold for everything; Calendar', (tester) async {
    final store = await _open(tester, mode: 'projects');
    await tester.longPress(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    // Layer 1: Add project. Hold it: layer 2 fans out Hobby and Goal.
    expect(find.text('Add project'), findsOneWidget);
    expect(find.text('Goal'), findsNothing);
    await tester.longPress(find.byIcon(Icons.work_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Hobby'), findsOneWidget);
    expect(find.text('Goal'), findsOneWidget);
    await tester.tap(find.text('Goal'));
    await tester.pumpAndSettle();
    // Goal opens the Habits goal editor.
    expect(find.text('New goal'), findsWidgets);
    await tester.enterText(
      find.byKey(const ValueKey('goal-name')),
      'Run a 10k',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(GoalStore.of(store).goals.single.name, 'Run a 10k');

    // Tap (no hold) adds a project.
    await tester.longPress(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add project'));
    await tester.pumpAndSettle();
    expect(find.text('New project'), findsOneWidget);
    Navigator.of(tester.element(find.text('New project'))).pop();
    await tester.pumpAndSettle();

    await store.setPref('today_mode', 'tasks');
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Add something'), findsOneWidget);
    expect(find.text('Test Run idea'), findsOneWidget);
    await tester.tap(find.text('Appointment'));
    await tester.pumpAndSettle();
    expect(find.text('Add appointment'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    // Calendar: task or appointment on the picked day.
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-add-Calendar')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add on'), findsOneWidget);
    await tester.tap(find.text('Appointment'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tuesday'), findsWidgets);
  });
}
