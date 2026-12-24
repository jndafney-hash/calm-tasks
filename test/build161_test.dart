import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/calendar/journal_ui.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

var _now = DateTime(2026, 12, 23, 9);

Future<TaskStore> _store() async {
  _now = DateTime(2026, 12, 23, 9);
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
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

/// A vibe project linked to me/kiln with a snapshot (release 7).
Future<int> _vibe(TaskStore store, {int release = 7}) async {
  final p = await store.addList('Kiln App', kind: ListKind.project);
  await store.setPref('vibe.links', jsonEncode({'me/kiln': p.id}));
  await store.setPref(
    'vibe.snap.${p.id}',
    jsonEncode({
      'r': 'me/kiln',
      'b': release,
      'c': ['2026-12-22', '2026-12-10'],
    }),
  );
  await store.setPref('vibe.tested.${p.id}', '$release');
  return p.id;
}

void main() {
  test('project ideas: report, sent once, with screenshots', () async {
    final store = await _store();
    final id = await _vibe(store);
    final x = ProjectExtras(store, id);
    await x.addEntry('ideas', 'Dark mode', files: ['/f/1_shared_1.png']);
    await x.addEntry('ideas', 'Faster start', detail: 'Expected: under 1 s');
    final sync = VibeSync.of(store);
    expect(sync.unsentIdeas(id).length, 2);
    final r = sync.ideasReport(id);
    expect(r, startsWith("Kiln App (I'm on build 7)"));
    expect(r, contains('1. Dark mode'));
    expect(r, contains('Files: 1_shared_1.png'));
    expect(r, contains('Expected: under 1 s'));
    await sync.markIdeasSent(id);
    expect(sync.unsentIdeas(id), isEmpty);
    expect(sync.sendsOf(id).single.$2, 2);
  });

  test('widget rows: stuck first, with what is going on', () async {
    final store = await _store();
    final id = await _vibe(store);
    final b = await store.addList('Blog', kind: ListKind.project);
    await store.setPref(
      'vibe.links',
      jsonEncode({'me/kiln': id, 'me/blog': b.id}),
    );
    await ProjectExtras(
      store,
      b.id,
    ).setHold(const ProjectHold(ProjectStatus.red, reason: 'Domain renewal'));
    final rows = jsonDecode(store.pref('vibe_widget')!) as List;
    expect(rows.first, {
      'id': b.id,
      'n': 'Blog',
      's': 'red',
      't': 'Domain renewal',
    });
    expect((rows[1] as Map)['t'], 'Moving');
  });

  testWidgets('board view: cards with a peek, wide, open in the list', (
    tester,
  ) async {
    final store = await _store();
    final id = await _vibe(store);
    await store.addTask(title: 'Glaze test tiles', listId: id);
    await ProjectExtras(store, id).addEntry('ideas', 'Speckled glaze');
    final nav = await _app(tester, store);
    nav.push(ProjectScreen.route(id));
    await tester.pumpAndSettle();
    // Build 211: standards replace the momentum heatmap and ideas.
    expect(find.byKey(ValueKey('momentum-$id')), findsNothing);
    expect(find.byKey(ValueKey('std-$id-updates')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('board-toggle')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('board-$id')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(ValueKey('board-$id')), findsOneWidget);
    expect(find.text('• Glaze test tiles'), findsOneWidget);
    // Hold a card: make it wide.
    final card = find.byKey(const ValueKey('board-card-tasks:'));
    // Build 251: the Clay panel sits above the board; bring the card
    // to the middle of the screen.
    await tester.scrollUntilVisible(
      card,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.longPress(card);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('board-size')));
    await tester.pumpAndSettle();
    expect(store.pref('proj.wide.$id'), contains('tasks:'));
    // Tap: back to the list view.
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(store.pref('proj.board.$id'), '');
  });

  testWidgets('day summary: what shipped and this week', (tester) async {
    final store = await _store();
    final id = await _vibe(store);
    await store.setPref(
      'vibe.shipped',
      jsonEncode([
        {'p': id, 'b': 9, 'at': '2026-12-23T08:00:00.000'},
        {'p': id, 'b': 7, 'at': '2026-12-21T08:00:00.000'},
      ]),
    );
    final nav = await _app(tester, store);
    nav.push(DaySummaryScreen.route(DateTime(2026, 12, 23)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('shipped-summary')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Kiln App 9'), findsOneWidget);
    expect(find.text('This week: 2 builds across 1 project'), findsOneWidget);
  });
}
