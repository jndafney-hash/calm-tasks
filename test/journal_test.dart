import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/journal.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/journal.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a day summary: done by section, what is left, saved and read back', () {
    final day = DateTime(2026, 12, 22);
    TaskItem t(
      int id,
      String title, {
      DateTime? done,
      DateTime? due,
      int? list,
    }) => TaskItem(
      id: id,
      title: title,
      listId: list,
      due: due,
      completedAt: done,
      createdAt: DateTime(2026, 12, 1),
    );
    final e = summarizeDay(
      day: day,
      tasks: [
        t(1, 'Laundry', done: DateTime(2026, 12, 22, 10)),
        t(2, 'Paint shelf', done: DateTime(2026, 12, 22, 15), list: 9),
        t(3, 'Dentist', due: day, list: 5),
        t(4, 'Taxes', due: day),
        t(5, 'Yesterday thing', done: DateTime(2026, 12, 21, 10)),
      ],
      isAppointment: (x) => x.listId == 5,
      inProject: (x) => x.listId == 9,
      habitsDone: ['Water'],
      habitsDue: 2,
    );
    expect(e.tasksDone, ['Laundry']);
    expect(e.projectsDone, ['Paint shelf']);
    expect(e.appointments, ['Dentist']);
    expect(e.tasksLeft, 1);
    expect(dayStats(e), '1 task · 1 project step · 1/2 habits · 1 appointment');
    expect(dayHeadline(e), isNotEmpty);
    final back = DayEntry.fromJson(
      e.withYou(mood: '😄', note: 'Nice').toJson(),
    )!;
    expect(back.mood, '😄');
    expect(back.note, 'Nice');
    expect(back.projectsDone, ['Paint shelf']);
  });

  testWidgets('Calendar: sections, Summary saves to the Journal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 22, 9),
    );
    await store.load(seed: false);
    final a = await store.addTask(
      title: 'Buy stamps',
      due: DateTime(2026, 12, 22),
    );
    await store.toggleDone(a.id);
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cal-section-tasks')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('day-summary')));
    await tester.pumpAndSettle();
    expect(find.text('Summary'), findsWidgets);
    expect(find.textContaining('TASKS · 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mood-😄')));
    await tester.enterText(
      find.byKey(const ValueKey('journal-note')),
      'Good day',
    );
    await tester.pumpAndSettle();
    expect(
      JournalStore.of(store).entry(DateTime(2026, 12, 22))!.note,
      'Good day',
    );
    await tester.tap(find.byKey(const ValueKey('open-journal')));
    await tester.pumpAndSettle();
    expect(find.text('Journal'), findsWidgets);
    expect(find.textContaining('“Good day”'), findsOneWidget);
  });
}
