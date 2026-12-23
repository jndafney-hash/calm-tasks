import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/settings/test_run_link.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the link on a page files a bug under that page', (tester) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final run = TestRun(store, loadCases: () async => '{"cases":[]}');
    TestRun.use(store, run);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: const MaterialApp(
          home: Scaffold(body: TestRunLink(page: 'Shopping')),
        ),
      ),
    );
    await tester.tap(find.text('Idea or bug? Add it to Test Run'));
    await tester.pumpAndSettle();
    expect(find.text('From Shopping'), findsOneWidget);
    await tester.tap(find.text('Bug report'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'The bug'),
      'Total is off by a cent',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-title')),
      'Shopping total',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-steps')),
      'Add milk\nCheck the total',
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-notes')),
      'Only with sale prices',
    );
    // Color: red; section: Food; a tag.
    await tester.tap(find.text('Urgent'));
    await tester.ensureVisible(find.byKey(const ValueKey('quick-section')));
    await tester.tap(find.byKey(const ValueKey('quick-section')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tag'));
    await tester.pumpAndSettle();
    expect(find.text('Add a tag'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'prices',
    );
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('#prices'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('finish-save')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('finish-save')));
    await tester.pumpAndSettle();
    final s = run.suggestions.single;
    expect(
      (s.text, s.from, s.bug),
      ('Total is off by a cent', 'Shopping', true),
    );
    expect(
      (s.brief.title, s.brief.details),
      ('Shopping total', 'Only with sale prices'),
    );
    expect(s.brief.stepList, ['Add milk', 'Check the total']);
    expect((run.ideaPriority(s), run.ideaSection(s)), (1, 'Food'));
    expect(run.tagsOf(s.key), ['prices']);
    expect(find.text('Bug report added to Test Run'), findsOneWidget);
    // Messages close by themselves after 10 s, or with their ×.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Bug report added to Test Run'), findsNothing);
  });
}
