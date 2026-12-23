import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/habits/fitness_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  return store;
}

Future<void> _pump(WidgetTester tester, TaskStore store) async {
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
}

void main() {
  test('each activity gets its own figure', () {
    expect(moveFor('Walk'), Move.walk);
    expect(moveFor('Morning jog'), Move.run);
    expect(moveFor('Strength training'), Move.strength);
    expect(moveFor('Lift weights'), Move.strength);
    expect(moveFor('Yoga'), Move.stretch);
    expect(moveFor('Bike ride'), Move.bike);
    expect(moveFor('Swim laps'), Move.swim);
    expect(moveFor('Hike'), Move.hike);
    expect(moveFor('Zumba'), Move.dance);
  });

  testWidgets('fitness card: circles, open Walk, log it, back', (tester) async {
    final store = await _store();
    await _pump(tester, store);
    final add = find.text('Add fitness');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to Today'));
    await tester.pumpAndSettle();

    final walk = store.habits.habits.firstWhere((h) => h.name == 'Walk');
    // Build 185: the card opens on today's summary; swipe left for the
    // circles.
    final next = find.byKey(const ValueKey('fit-next'));
    await tester.ensureVisible(next);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(next).data, 'Walk');
    await tester.fling(next, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    final circle = find.byKey(ValueKey('fit-${walk.id}'));
    await tester.ensureVisible(circle);
    await tester.pumpAndSettle();
    expect(find.text('Strength training'), findsOneWidget);
    await tester.tap(circle);
    // The walker plays, then stops by itself (settles = no endless loop).
    await tester.pumpAndSettle();
    expect(find.byType(MoveFigure), findsOneWidget);
    expect(find.text('Strength training'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('fitness-log')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('fitness-log')));
    await tester.pumpAndSettle();
    expect(store.habits.doneOn(walk, DateTime(2026, 12, 23)), isTrue);
    expect(find.textContaining('Done today'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('fitness-back')));
    await tester.pumpAndSettle();
    expect(find.byType(MoveFigure), findsNothing);
    expect(find.text('Strength training'), findsOneWidget);
    expect(find.text('All moved today 💪'), findsNothing);
  });
}
