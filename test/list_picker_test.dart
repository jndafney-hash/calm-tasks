import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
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

    // A plain task: the Lists page, no projects mixed in.
    await open(null);
    expect(find.text('Inbox'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Website'), findsNothing);
    // Swipe to Projects: hobbies, projects, goals; nested parts folded.
    await tester.fling(find.text('Groceries'), const Offset(-500, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('Painting'), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('Sketches'), findsNothing);
    await tester.tap(find.byTooltip('Open Painting'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sketches'));
    await tester.pumpAndSettle();
    expect(got!.listId, isNot(run.id));
    expect(store.index.list(got!.listId)!.name, 'Sketches');

    // A project task opens on Projects; the last page makes an appointment.
    await open(site.id);
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('Inbox'), findsNothing);
    await tester.tap(find.text('Appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make it an appointment').last);
    await tester.pumpAndSettle();
    expect(got!.appointment, isTrue);
  });

  testWidgets('new task → Appointment: moves, gets a day, page turns coral', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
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
    expect(find.text('TASK'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Dentist');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PropertyPill, 'Inbox'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Appointment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make it an appointment').last);
    await tester.pumpAndSettle();
    expect(find.text('APPOINTMENT'), findsOneWidget);
    final t = store.index.tasks.single;
    expect('${t.listId}', store.pref('appt_list'));
    expect(t.due, DateTime(2026, 12, 22)); // added from Today: keeps today
    expect(t.dueMinutes, 9 * 60);
  });
}
