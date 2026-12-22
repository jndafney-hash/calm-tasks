import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/ui/widgets/pickers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('several reminders: saved, sorted, labeled, round-tripped', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final t = await store.addTask(
      title: 'Dentist',
      due: DateTime(2026, 12, 30),
      dueMinutes: 14 * 60,
      reminder: 60,
    );
    await store.updateTask(t.withReminders([60, 1440, 0, 60]));
    final saved = store.index.task(t.id)!;
    expect(saved.reminders, [1440, 60, 0]);
    expect(saved.reminder, 1440);
    expect(remindersLabel(saved.reminders), '1 day before + 2 more');
    expect(reminderLabel(2880), '2 days before');
    expect(reminderLabel(10080), '1 week before');
    final back = TaskItem.fromRow({...saved.toRow(), 'id': saved.id});
    expect(back.reminders, [1440, 60, 0]);
    await store.updateTask(saved.withReminders(const []));
    expect(store.index.task(t.id)!.reminders, isEmpty);
    expect(store.index.task(t.id)!.toRow()['more_reminders'], isNull);
  });

  testWidgets('the reminder sheet ticks several', (tester) async {
    List<int>? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await pickReminders(
              context,
              current: const [60],
              timed: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 day before'));
    await tester.tap(find.text('At time of task'));
    await tester.pump();
    expect(find.text('Set 3'), findsOneWidget);
    await tester.tap(find.text('Set 3'));
    await tester.pumpAndSettle();
    expect(picked, [1440, 60, 0]);
  });
}
