import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/related.dart';
import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/related/related_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9),
  );
  await store.load(seed: false);
  return store;
}

Future<NavigatorState> _app(WidgetTester tester, TaskStore store) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CalmTasksApp(
      store: store,
      widgets: HomeWidgetBridge(),
      updater: AppUpdater(),
    ),
  );
  await tester.pumpAndSettle();
  return Navigator.of(tester.element(find.byType(Scaffold).first));
}

void main() {
  test('the Claude prompt has every field you filled in', () {
    const s = Suggestion(
      key: 'idea:1',
      text: 'Hobbies open their own page',
      from: 'Test run',
      brief: IdeaBrief(
        title: 'Hobby pages',
        expect: 'Tap Clay, see research',
        examples: 'Like a project page',
        details: 'Not project specific',
        steps: '1. Open Today\n2. Tap Clay',
        areas: ['Projects', 'Today'],
      ),
    );
    final text = suggestionReport(
      [s],
      build: 167,
      about: (_) => 'Source: Projects · Priority: High · Tags: #hobby',
    );
    expect(text, contains('1. Hobby pages'));
    expect(text, contains('   Hobbies open their own page'));
    expect(text, contains('Source: Projects · Priority: High · Tags: #hobby'));
    expect(text, contains('Areas affected: Projects, Today'));
    expect(text, contains('Expected: Tap Clay, see research'));
    expect(text, contains('Examples: Like a project page'));
    expect(text, contains('Notes: Not project specific'));
    expect(text, contains('Steps:\n   1) Open Today'));
    expect(text, contains('ref idea:1'));
    const plain = Suggestion(key: 'idea:2', text: 'X', from: 'Test run');
    expect(
      suggestionReport([plain]),
      contains('Areas affected: All relevant areas'),
    );
    final back = IdeaBrief.fromJson(s.brief.toJson());
    expect(back.examples, 'Like a project page');
    expect(back.areas, ['Projects', 'Today']);
  });

  test('task flags color the project; notes stay on green', () async {
    final store = await _store();
    final p = await store.addList('Office', kind: ListKind.project);
    final t = await store.addTask(title: 'Get the permit', listId: p.id);
    final loose = await store.addTask(title: 'Milk');
    expect(projectOfTask(store, t.id), p.id);
    expect(projectOfTask(store, loose.id), isNull);
    final x = ProjectExtras(store, p.id);
    await x.setHold(
      const ProjectHold(ProjectStatus.green, reason: 'Moving fast'),
    );
    expect(x.status.status, ProjectStatus.green);
    expect(x.status.reason, 'Moving fast');

    await setTaskFlag(store, t.id, ProjectStatus.red, note: 'City is slow');
    expect(taskFlag(store, t.id), (ProjectStatus.red, 'City is slow'));
    expect(x.status.status, ProjectStatus.red);
    expect(x.status.reason, contains('Blocked: Get the permit'));
    expect(x.status.reason, contains('City is slow'));

    await store.toggleDone(t.id);
    expect(x.status.status, ProjectStatus.green);
    await setTaskFlag(store, t.id, null);
    expect(taskFlag(store, t.id), isNull);
  });

  test('notes and shopping items can be linked', () async {
    final store = await _store();
    final appt = await store.addTask(title: 'Vet visit');
    final note = await store.addNotebookNote();
    final list = ShoppingList.of(store);
    await list.add('Dog food');
    final item = list.items.single;
    await store.link(taskRef(appt.id), shopRef(item.id));
    await store.link(taskRef(appt.id), noteRef(note.id));
    expect(store.relatedOf(taskRef(appt.id)), [
      shopRef(item.id),
      noteRef(note.id),
    ]);
    expect(store.relatedOf(shopRef(item.id)), [taskRef(appt.id)]);
    expect(kindOfRef(store, shopRef(item.id)), RelatedKind.shopping);
    expect(titleOfRef(store, shopRef(item.id)), 'Dog food');
    await list.remove(item.id);
    expect(store.relatedOf(taskRef(appt.id)), [noteRef(note.id)]);
  });

  testWidgets('link something from a task: pick a thing to buy', (
    tester,
  ) async {
    final store = await _store();
    final t = await store.addTask(title: 'Paint the fence');
    await ShoppingList.of(store).add('Wood stain');
    final item = ShoppingList.of(store).items.single;
    final nav = await _app(tester, store);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: ListView(children: [RelatedCard(ref: taskRef(t.id))]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('related-link')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('related-search')),
      'stain',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('related-pick-shop:${item.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Wood stain'), findsOneWidget);
    expect(find.text('To buy'), findsOneWidget);
    expect(store.relatedOf(taskRef(t.id)), [shopRef(item.id)]);
  });

  testWidgets('a hobby opens its own page with its projects', (tester) async {
    final store = await _store();
    final hobby = await store.addList('Clay', kind: ListKind.folder);
    final p = await store.addList(
      'Mugs',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    final nav = await _app(tester, store);
    nav.push(ProjectScreen.route(hobby.id));
    await tester.pumpAndSettle();
    expect(find.text('Projects in Clay'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('hobby-project-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Mugs'), findsWidgets);
  });
}
