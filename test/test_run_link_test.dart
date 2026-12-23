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
    await tester.enterText(find.byType(TextField), 'Total is off by a cent');
    await tester.pump();
    await tester.tap(find.text('Add it'));
    await tester.pumpAndSettle();
    final s = run.suggestions.single;
    expect(
      (s.text, s.from, s.bug),
      ('Total is off by a cent', 'Shopping', true),
    );
    expect(find.text('Bug report added to Test Run'), findsOneWidget);
  });
}
