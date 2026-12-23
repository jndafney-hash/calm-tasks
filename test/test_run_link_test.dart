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
    // The same New idea page as Test Run's own (build 153): numbered
    // lines, no steps box, filed under the page it came from.
    expect(find.text('From Shopping'), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-steps')), findsNothing);
    await tester.tap(find.text('Bug report').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-0')),
      'Total is off by a cent',
    );
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-line-1')),
      'Only with sale prices',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('idea-add')));
    await tester.pumpAndSettle();
    final s = run.suggestions.single;
    expect(s.text, 'Total is off by a cent\nOnly with sale prices');
    expect(s.from, 'Shopping');
    expect(s.bug, isTrue);
    expect(run.ideaSection(s), 'Shopping');
  });
}
