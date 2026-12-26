import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/hobby_today.dart';
import 'package:calm_tasks/ui/home/ring_card.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Build 385: the rest of the hobby cards (Garden and others) in the
/// vibe-code layout: one ring per project inside, tap for its panel.
void main() {
  testWidgets('Garden: a ring per project, panel with next task and Open', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 26, 9),
    );
    await t.runAsync(() => store.load(seed: false));
    final garden = (await t.runAsync(
      () => store.addList('Garden', kind: ListKind.project),
    ))!;
    final beds = (await t.runAsync(
      () => store.addList(
        'Raised beds',
        kind: ListKind.project,
        parentId: garden.id,
      ),
    ))!;
    final pond = (await t.runAsync(
      () => store.addList('Pond', kind: ListKind.project, parentId: garden.id),
    ))!;
    await t.runAsync(() => store.addTask(title: 'Buy soil', listId: beds.id));
    await t.runAsync(
      () => store.addTask(title: 'Build frame', listId: beds.id),
    );
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: HobbyTodayCard(
                area: store.index.list(garden.id)!,
                projects: null,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ProjectRingCard), findsOneWidget);
    expect(find.byKey(ValueKey('ring-card-icon-${garden.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('hobby-ring-p-${beds.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('hobby-ring-p-${pond.id}')), findsOneWidget);
    expect(find.textContaining('// 2 projects · 2 open'), findsOneWidget);
    // The first project is open: its next task.
    expect(find.byKey(ValueKey('hobby-sub-panel-${beds.id}')), findsOneWidget);
    expect(find.textContaining('Next: '), findsOneWidget);
    await t.tap(find.byKey(ValueKey('hobby-ring-p-${pond.id}')));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('No tasks yet'), findsOneWidget);
    await t.tap(find.byKey(ValueKey('hobby-sub-open-${pond.id}')));
    await t.pumpAndSettle();
    expect(find.byType(ProjectScreen), findsOneWidget);
  });
}
