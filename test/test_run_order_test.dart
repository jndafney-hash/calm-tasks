import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/task/task_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _cases =
    '{"cases":[{"id":"x1","area":"Food","title":"Search","do":"d","expect":"e"},'
    '{"id":"x2","area":"Calendar","title":"Add","do":"d","expect":"e"},'
    '{"id":"x3","area":"Food","title":"Barcode","do":"d","expect":"e"}]}';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 22, 9),
  );
  await store.load(seed: false);
  return store;
}

void main() {
  test('queue numbers, sort modes and sources', () async {
    final store = await _store();
    final p = await store.addList('Garden', kind: ListKind.project);
    await store.addTask(title: 'Zebra idea #testrun');
    await store.addTask(title: 'Mulch beds #testrun', listId: p.id);
    final t = TestRun(store, loadCases: () async => _cases);
    await Future<void>.delayed(Duration.zero);
    await t.addIdea('Apple idea');
    final s = t.suggestions;
    expect(s.map((x) => x.from), ['Task', 'Project · Garden', 'Test Run']);

    List<String> titles(List<Suggestion> l) => [
      for (final x in t.ordered(
        l,
        key: (x) => x.key,
        text: (x) => x.text,
        source: (x) => x.from,
      ))
        x.text,
    ];
    // Queue: numbered first, the rest as they were.
    await t.setQueue(s[2].key, 1);
    expect(titles(s), ['Apple idea', 'Zebra idea', 'Mulch beds']);
    await t.setQueue(s[1].key, 2);
    expect(titles(s), ['Apple idea', 'Mulch beds', 'Zebra idea']);
    await t.setQueue(s[2].key, null);
    expect(titles(s), ['Mulch beds', 'Zebra idea', 'Apple idea']);

    await t.setSort(TestRunSort.az);
    expect(titles(s), ['Apple idea', 'Mulch beds', 'Zebra idea']);
    await t.setSort(TestRunSort.source);
    expect(titles(s), ['Mulch beds', 'Zebra idea', 'Apple idea']);
    expect(TestRun(store).sort, TestRunSort.source);
  });

  testWidgets('sort menu, source link opens the task, Checked section', (
    tester,
  ) async {
    // Tall, so all three (taller) case cards are on screen.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = await _store();
    final task = await store.addTask(title: 'Faster search #testrun');
    final t = TestRun(store, loadCases: () async => _cases);
    TestRun.use(store, t);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test Run'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.textContaining('Suggestions'),
      ),
    );
    await tester.pumpAndSettle();

    // The source is a link to the task.
    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailScreen), findsOneWidget);
    expect(task.id, isPositive);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Testing, sorted A–Z.
    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A–Z'));
    await tester.pumpAndSettle();
    double y(String s) => tester.getTopLeft(find.text(s)).dy;
    expect(y('Add') < y('Barcode') && y('Barcode') < y('Search'), isTrue);

    // Your order inside a color (what dragging saves): first is #1.
    await t.setOrder(['x1']);
    await tester.tap(find.byTooltip('Sort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your queue').last);
    await tester.pumpAndSettle();
    expect(y('Search') < y('Add'), isTrue);

    // ✓ leaves Testing at once and waits in Trash can › Finished.
    await t.mark('x2', Verdict.works);
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsNothing);
    // ✗ stays until you leave, so you can write what went wrong.
    await t.mark('x1', Verdict.problem);
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsOneWidget);

    // Delete a case: gone from Testing, in Trash can › Deleted.
    await tester.tap(find.byTooltip('Case options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete case'));
    await tester.pumpAndSettle();
    expect(t.isTrashed('x3'), isTrue);
    expect(find.text('Barcode'), findsNothing);

    await tester.tap(find.byTooltip('Trash can'));
    await tester.pumpAndSettle();
    // Opens on Deleted, filtered to Test Run.
    expect(find.text('Deleted · 1'), findsOneWidget);
    expect(find.text('Food › Barcode'), findsOneWidget);
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(t.isTrashed('x3'), isFalse);
    await tester.tap(find.text('Finished · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Calendar › Add'), findsOneWidget);
    await tester.tap(find.byTooltip('Restore').first);
    await tester.pumpAndSettle();
    expect(t.finished.length, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Barcode'), findsOneWidget);
  });
}
