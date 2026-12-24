import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/add_anything.dart';
import 'package:calm_tasks/ui/widgets/add_menu.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await s.load();
  return s;
}

Future<void> _open(WidgetTester tester, TaskStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showAddAnything(c),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  test('pins first, then most used, six in all', () async {
    final store = await _store();
    expect(addPills(store).take(2).map((t) => t.id), ['shopping', 'food']);
    for (var i = 0; i < 3; i++) {
      await noteAddUse(store, 'money');
    }
    final ids = addPills(store).map((t) => t.id).toList();
    expect(ids[2], 'money');
    expect(ids, hasLength(addPillCount));
    expect(ids, isNot(contains('search')));
  });

  testWidgets('+ sheet: add list, no Appointment, pins and hold to pin', (
    tester,
  ) async {
    final store = await _store();
    await _open(tester, store);
    expect(find.text('Add something'), findsOneWidget);
    expect(find.text('Appointment'), findsNothing);
    expect(find.byKey(const ValueKey('add-Task')), findsOneWidget);
    expect(find.byKey(const ValueKey('add-Drafts')), findsOneWidget);
    expect(find.byKey(const ValueKey('pinned-shopping')), findsOneWidget);
    // Hold a pill: unpinned.
    await tester.longPress(find.byKey(const ValueKey('add-tool-shopping')));
    await tester.pumpAndSettle();
    expect(addPins(store), ['food']);
    expect(find.byKey(const ValueKey('pinned-shopping')), findsNothing);
  });

  testWidgets('the grip moves the tools above the list, remembered', (
    tester,
  ) async {
    final store = await _store();
    await _open(tester, store);
    final grip = find.byKey(const ValueKey('add-tools-grip'));
    final before = tester.getTopLeft(grip).dy;
    final list = tester.getTopLeft(find.byKey(const ValueKey('add-Task'))).dy;
    expect(before, greaterThan(list));
    await tester.drag(grip, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(store.pref(addToolsFirstPref), '1');
    expect(
      tester.getTopLeft(grip).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('add-Task'))).dy),
    );
  });
}
