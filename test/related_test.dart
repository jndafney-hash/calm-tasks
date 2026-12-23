import 'package:calm_tasks/core/related.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/appointments/appointments.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/task/task_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('links work both ways and skip deleted entries', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final a = await store.addTask(title: 'Dentist');
    final b = await store.addTask(title: 'Find insurance card');
    await store.link(taskRef(a.id), taskRef(b.id));
    await store.link(taskRef(b.id), taskRef(a.id)); // no duplicate
    expect(store.relatedOf(taskRef(a.id)), [taskRef(b.id)]);
    expect(store.relatedOf(taskRef(b.id)), [taskRef(a.id)]);
    await store.deleteTask(b.id);
    expect(store.relatedOf(taskRef(a.id)), isEmpty);
  });

  testWidgets('Add task from an appointment: linked, with a link back', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final list = await ensureAppointmentList(store);
    final appt = await store.addTask(
      title: 'Dentist',
      listId: list,
      due: DateTime(2026, 12, 28),
      dueMinutes: 600,
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(home: TaskDetailScreen(taskId: appt.id)),
      ),
    );
    await tester.pumpAndSettle();
    final add = find.text('Add task');
    await tester.dragUntilVisible(
      add,
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    final made = store.index.tasks.firstWhere((t) => t.id != appt.id);
    expect(store.relatedOf(taskRef(appt.id)), [taskRef(made.id)]);
    await store.updateTask(made.copyWith(title: 'Find insurance card'));
    await tester.pumpAndSettle();
    // The new task's page links back to the appointment.
    final back = find.text('Dentist');
    await tester.dragUntilVisible(
      back,
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    expect(back, findsWidgets);
    expect(find.text('Add appointment'), findsOneWidget);
    expect(find.text('Add project'), findsOneWidget);
  });
}
