import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/blocks.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  return store;
}

void main() {
  test('ideas, contacts and specs are separate lists per project', () async {
    final store = await _store();
    final x = ProjectExtras(store, 7);
    await x.addEntry('ideas', 'Shelf by the window');
    await x.addEntry('specs', 'Wall width', detail: '112 in');
    await x.addEntry('contacts', 'Mike', detail: '555-0123');
    expect(x.entries('ideas').single.text, 'Shelf by the window');
    expect(x.entries('specs').single.detail, '112 in');
    final id = x.entries('specs').single.id;
    await x.updateEntry('specs', id, text: 'Wall width', detail: '113 in');
    expect(x.entries('specs').single.detail, '113 in');
    await x.removeEntry('ideas', x.entries('ideas').single.id);
    expect(x.entries('ideas'), isEmpty);
    expect(ProjectExtras(store, 8).entries('contacts'), isEmpty);
  });

  test('writing what you found ticks a research item off', () async {
    final store = await _store();
    final x = ProjectExtras(store, 7);
    await x.addResearch('Best primer for PLA');
    final r = x.research.single;
    expect(r.done, isFalse);
    await x.updateResearch(r.id, title: r.title, note: 'Rust-Oleum 2X');
    expect(x.research.single.done, isTrue);
    expect(x.research.single.note, 'Rust-Oleum 2X');
  });

  test('contact details become a call, an email or a link', () {
    expect(contactUri('555-0123')?.scheme, 'tel');
    expect(contactUri('(503) 555-0123')?.path, '5035550123');
    expect(contactUri('mike@example.com')?.scheme, 'mailto');
    expect(
      contactUri('example.com/mike')?.toString(),
      'https://example.com/mike',
    );
    expect(contactUri('Ask at the front desk'), isNull);
    expect(searchUri('best primer').queryParameters['q'], 'best primer');
  });

  test('section counts', () async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    final x = ProjectExtras(store, p.id);
    await x.addResearch('Kiln temps');
    await x.addResearch('Glaze');
    await x.toggleResearch(x.research.first.id);
    await x.addEntry('ideas', 'Speckled');
    expect(blockCount(store, p.id, const ProjectBlock(BlockKind.research)), 1);
    expect(blockCount(store, p.id, const ProjectBlock(BlockKind.ideas)), 1);
    expect(blockTitle(store, const ProjectBlock(BlockKind.specs)), 'Specs');
  });

  testWidgets('Today project card sums up each section; + adds an idea', (
    tester,
  ) async {
    final store = await _store();
    final p = await store.addList('Mugs', kind: ListKind.project);
    final x = ProjectExtras(store, p.id);
    await ensureBlock(store, p.id, BlockKind.research);
    await x.addResearch('Kiln temps');
    await x.addResearch('Glaze');
    await store.setPref('today_mode', 'projects');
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
    final main = find
        .descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('project-summary-${p.id}')),
      200,
      scrollable: main,
    );
    final research = find.byKey(ValueKey('project-sum-${p.id}-research:'));
    expect(research, findsOneWidget);
    expect(
      find.descendant(of: research, matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.text('NEXT UP'), findsNothing);

    await tester.tap(find.byKey(ValueKey('project-add-${p.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Idea'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('idea-page-title')),
      'Speckled glaze',
    );
    await tester.tap(find.byKey(const ValueKey('idea-page-done')));
    await tester.pumpAndSettle();
    expect(x.entries('ideas').single.text, 'Speckled glaze');
    final ideas = find.byKey(ValueKey('project-sum-${p.id}-ideas:'));
    expect(ideas, findsOneWidget);
    expect(
      find.descendant(of: ideas, matching: find.text('1')),
      findsOneWidget,
    );

    // In the project: Ideas shows; tap a research item to write the answer.
    await tester.ensureVisible(find.byKey(ValueKey('project-open-${p.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('project-open-${p.id}')));
    await tester.pumpAndSettle();
    final page = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('Kiln temps'),
      200,
      scrollable: page,
    );
    await tester.tap(find.text('Kiln temps'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('research-note')),
      'Cone 6',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(x.research.firstWhere((r) => r.title == 'Kiln temps').done, isTrue);
    await tester.scrollUntilVisible(
      find.text('Speckled glaze'),
      200,
      scrollable: page,
    );
    expect(find.text('Speckled glaze'), findsOneWidget);
  });
}
