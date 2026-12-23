import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/drafts.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _app(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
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

void main() {
  testWidgets('a new task left without Save is a draft, not a task', (
    tester,
  ) async {
    final store = await _app(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    // No keyboard by itself: nothing has focus until you tap.
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );
    await tester.enterText(find.byType(TextField).first, 'Call the vet');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.index.tasks.where((t) => t.title == 'Call the vet'), isEmpty);

    // Next new task: the pop-up offers it back.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    expect(find.text('Pick up where you left off?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('draft-no')));
    await tester.pumpAndSettle();
    expect(DraftBox(store).all.single.parts.values, contains('Call the vet'));
    await tester.enterText(find.byType(TextField).first, 'Buy stamps');
    await tester.tap(find.byKey(const ValueKey('task-save')));
    await tester.pumpAndSettle();
    expect(store.index.tasks.single.title, 'Buy stamps');
  });

  testWidgets('the list pill has an arrow; the picker steps with arrows', (
    tester,
  ) async {
    await _app(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    final pill = find.widgetWithText(InkWell, 'Inbox').first;
    expect(
      find.descendant(
        of: pill,
        matching: find.byIcon(Icons.expand_more_rounded),
      ),
      findsOneWidget,
    );
    await tester.tap(pill);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('picker-next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('picker-next')));
    await tester.pumpAndSettle();
    expect(find.text('Make it an appointment'), findsWidgets);
  });

  test('a sent idea leaves the queue and the build', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load(seed: false);
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    final k = (await run.addIdea('Dark widgets'))!;
    await run.addToBatch([k]);
    await run.markSent([k]);
    await run.dropFromBatch([k]);
    expect(run.inBatch(k), isFalse);
    expect(run.suggestions.single.sentAt, isNotNull);
  });
}
