import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _open(WidgetTester tester, TaskStore store, int id) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(ProjectScreen.route(id)),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('a themed project wears its theme on the whole page', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final p = await store.addList('Vibe Coding', kind: ListKind.project);
    await store.addTask(title: 'Ship it', listId: p.id);
    await _open(tester, store, p.id);
    // Build 310: coding pages default to the Terminal look.
    expect(find.byKey(const ValueKey('themed-page-terminal')), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(
      find.descendant(
        of: find.byType(ProjectScreen),
        matching: find.byType(Scaffold),
      ),
    );
    expect(scaffold.backgroundColor, isNull);
    final ctx = tester.element(find.text('Ship it'));
    expect(Theme.of(ctx).scaffoldBackgroundColor, Colors.transparent);
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets('theme off (none): a plain page', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final p = await store.addList('Vibe Coding', kind: ListKind.project);
    await store.setPref('theme.${p.id}', 'none');
    await _open(tester, store, p.id);
    expect(find.byKey(const ValueKey('themed-page-terminal')), findsNothing);
  });
}
