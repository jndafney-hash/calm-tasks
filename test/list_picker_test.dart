import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/pickers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Move to: tabs by section, opens on the current one', (
    tester,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    await store.addList('Groceries');
    final site = await store.addList('Website', kind: ListKind.project);
    final art = await store.addList('Painting', kind: ListKind.folder);
    await store.addList('Sketches', parentId: art.id);
    final run = await store.addList('Run a 10k', kind: ListKind.folder);
    await store.setPref('goal.${run.id}', '1');

    ListChoice? got;
    Future<void> open(int? current) async {
      await tester.pumpWidget(
        StoreScope(
          store: store,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () async =>
                    got = await pickList(c, current: current),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    // A plain task: Lists only, no projects mixed in.
    await open(null);
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Website'), findsNothing);
    expect(find.text('Sketches'), findsNothing);
    await tester.tap(find.text('Hobbies · 2'));
    await tester.pumpAndSettle();
    expect(find.text('Sketches'), findsOneWidget);
    expect(find.text('Groceries'), findsNothing);
    await tester.tap(find.text('Goals · 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Run a 10k'));
    await tester.pumpAndSettle();
    expect(got!.listId, run.id);

    // A project task opens on Projects.
    await open(site.id);
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('Inbox'), findsNothing);
  });
}
