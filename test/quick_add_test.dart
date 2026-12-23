import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('smart add, then ticking the repeating task', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 21, 10),
    );
    await store.load(seed: false);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Stretch every weekday 9am',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('"Stretch"'), findsOneWidget);
    // The full task page: notes are right there.
    expect(find.text('Subtasks'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('task-save')));
    await tester.pumpAndSettle();

    final t = store.index.tasks.single;
    expect(t.title, 'Stretch');
    expect(t.repeat, const Repeat.weekdaysOnly());
    expect((t.due, t.dueMinutes, t.reminder), (DateTime(2026, 12, 21), 540, 0));

    await tester.ensureVisible(find.bySemanticsLabel('Mark done'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Mark done'));
    await tester.pumpAndSettle();
    expect(find.text('Done · back tomorrow'), findsOneWidget);
    expect(store.index.task(t.id)!.due, DateTime(2026, 12, 22));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.index.tasks.length, 1);
    expect(store.index.task(t.id)!.due, DateTime(2026, 12, 21));

    // ✕ keeps the words as typed.
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Read Monday Night Fiction',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Keep the words as typed'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('task-save')));
    await tester.pumpAndSettle();
    expect(
      store.index.tasks.any((x) => x.title == 'Read Monday Night Fiction'),
      isTrue,
    );

    // Left empty: nothing is added.
    final n = store.index.tasks.length;
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.index.tasks.length, n);
  });
}
