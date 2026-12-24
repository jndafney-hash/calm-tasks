import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/ui/home/home_screen.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _cases =
    '{"cases":[{"id":"x1","area":"Food","title":"Search food",'
    '"steps":["Open Food","Type milk"],"expect":"Results show"},'
    '{"id":"x2","area":"Calendar","title":"Add event","do":"d","expect":"e"}]}';

void main() {
  testWidgets('▶ tests a case from Today: tick, Pass, Fail, ×', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    await store.setPref('tools_order', 'testrun');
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
    // The Today pill counts ideas and cases to test.
    expect(find.text('Test Run · 0 ideas · 2 to test'), findsOneWidget);

    await tester.tap(find.text('Test Run · 0 ideas · 2 to test'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Testing'));
    await tester.pumpAndSettle();
    // Features / Bugs pill (bugs = green).
    await t.setMeta('x2', const ItemMeta(priority: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bugs · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Add event'), findsOneWidget);
    expect(find.text('Search food'), findsNothing);
    await tester.tap(find.text('Features · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Add event'), findsNothing);
    expect(find.text('Search food'), findsOneWidget);
    await tester.tap(find.text('All · 2'));
    await tester.pumpAndSettle();
    await t.setMeta('x2', const ItemMeta(priority: 3));
    await tester.pumpAndSettle();
    // One queue, numbered 1, 2 (never repeated).
    expect(find.text('1'), findsWidgets);
    expect(find.text('2'), findsWidgets);
    await tester.tap(find.byTooltip('Test it now').first);
    await tester.pumpAndSettle();

    // Back on Today with the small checklist.
    expect(find.byType(TestRunScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('1. Open Food'), findsOneWidget);
    await tester.tap(find.text('1. Open Food'));
    await tester.tap(find.text('2. Type milk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-pass')));
    await tester.pumpAndSettle();
    // Pass files it in the Trash can › Finished.
    expect(t.resultOf('x1').verdict, Verdict.works);
    expect(t.toTest.map((c) => c.id), ['x2']);
    // Its message has an × and closes by itself after 10 s.
    expect(find.textContaining('Passed ✓'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    // ✓ moves straight on to the next case.
    expect(t.playing?.id, 'x2');
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.textContaining('Passed ✓'), findsNothing);
    expect(find.text('1. Open Food'), findsNothing);

    // Fail: back to Test Run on that case, note open.
    await t.play('x2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('1. d'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-fail')));
    await tester.pumpAndSettle();
    // Fail: what went wrong + where it goes, right in the popup.
    await tester.tap(find.byKey(const ValueKey('mini-bad-note')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('mini-bad-text')),
      'Nothing found',
    );
    await tester.tap(find.byKey(const ValueKey('mini-bad-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-to-later')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-bad-done')));
    await tester.pumpAndSettle();
    expect(t.resultOf('x2').verdict, Verdict.problem);
    expect(t.resultOf('x2').note, 'Nothing found');
    expect(t.suggestions.any((s) => s.text.contains('Nothing found')), isTrue);
    expect(t.playing, isNull);

    // × just stops.
    await t.mark('x2', null);
    await t.play('x2');
    await tester.pumpAndSettle();
    // Drag it out of the way: it moves and remembers where.
    final before = tester.getTopLeft(find.byKey(const ValueKey('play-x2')));
    await tester.drag(
      find.byIcon(Icons.drag_indicator_rounded),
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.byKey(const ValueKey('play-x2')));
    expect(after.dy, lessThan(before.dy - 200));
    expect(store.pref('testrun_mini_pos'), isNotEmpty);
    await tester.tap(find.bySemanticsLabel('Stop testing'));
    await tester.pumpAndSettle();
    expect(t.playing, isNull);
    expect(find.text('1. d'), findsNothing);
  });

  test('your order inside each color', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => '{"cases":[]}');
    final items = [('a', 3), ('b', 1), ('c', 3), ('d', 4)];
    Map<int, List<String>> g() => {
      for (final e
          in t.byColor(items, key: (x) => x.$1, priority: (x) => x.$2).entries)
        e.key: [for (final x in e.value) x.$1],
    };
    expect(g(), {
      1: ['b'],
      3: ['a', 'c'],
      4: ['d'],
    });
    // The queue: dragged order first, then by color.
    List<String> q() => [
      for (final x in t.inQueue(items, key: (x) => x.$1, priority: (x) => x.$2))
        x.$1,
    ];
    expect(q(), ['b', 'a', 'c', 'd']);
    await t.moveInQueue(q(), ['d', 'b', 'a', 'c']);
    expect(q(), ['d', 'b', 'a', 'c']);
    // Reordering a filtered part keeps the others' places.
    await t.moveInQueue(q(), ['a', 'b']);
    expect(q(), ['d', 'a', 'b', 'c']);
    await t.setOrder(['c', 'a']);
    expect(g()[3], ['c', 'a']);
    expect(g().keys, [1, 3, 4]);
  });

  test('ideas and cases link both ways; idea titles', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => _cases);
    await Future<void>.delayed(Duration.zero);
    final k = await t.addIdea(
      'When I type an address I want my saved places right there',
    );
    final s = t.suggestions.single;
    expect(ideaTitle(s), 'When I type an address I…');
    await t.saveBrief(k!, const IdeaBrief(title: 'Places in address boxes'));
    expect(ideaTitle(t.suggestions.single), 'Places in address boxes');

    final c = t.cases.firstWhere((c) => c.id == 'x1');
    await t.linkIdea(k, 'x1');
    expect(t.casesOf(t.suggestions.single).map((c) => c.id), ['x1']);
    expect(t.ideasOf(c).map((s) => s.key), [k]);
    await t.linkIdea(k, 'x1', on: false);
    expect(t.ideasOf(c), isEmpty);
  });
}
