import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/build_bells.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';

import 'dart:convert';

import 'package:calm_tasks/ui/projects/plan_editor.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/projects/project_screen.dart';
import 'package:calm_tasks/ui/projects/vibe_hobby.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<TaskStore> _store() async {
  final s = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 24, 9),
  );
  await s.load(seed: false);
  return s;
}

void main() {
  testWidgets('Vibe Coding: one card, tap shows info, tap again opens page', (
    tester,
  ) async {
    final store = await _store();
    final area = await store.addList('Vibe code', kind: ListKind.folder);
    final a = await store.addList(
      'Alpha App',
      kind: ListKind.project,
      parentId: area.id,
    );
    final b = await store.addList(
      'Beta App',
      kind: ListKind.project,
      parentId: area.id,
    );
    final sync = VibeSync.of(store);
    await sync.link(a.id, 'someone/alpha');
    await sync.link(b.id, 'someone/beta');
    expect(isVibeHobby(store, area.id), isTrue);
    expect(vibeApps(store, area.id).length, 2);

    await store.setPref('today_mode', 'projects');
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await store.setPref('hobby.starter.hide', '1');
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
    final card = find.byKey(ValueKey('vibe-today-${area.id}'));
    await tester.scrollUntilVisible(card, 200, scrollable: main);
    expect(find.byKey(ValueKey('project-open-${a.id}')), findsNothing);
    final icon = find.byKey(ValueKey('vibe-app-${a.id}'));
    expect(icon, findsOneWidget);
    await tester.scrollUntilVisible(icon, 100, scrollable: main);
    await tester.drag(main, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-details-${a.id}')), findsNothing);
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-details-${a.id}')), findsOneWidget);
    // Second tap opens the app's page.
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-today-${area.id}')), findsNothing);
    expect(find.text('Alpha App'), findsWidgets);
  });

  testWidgets('Vibe Coding page: Building / Testing, tap opens an app', (
    tester,
  ) async {
    final store = await _store();
    final area = await store.addList('Vibe code', kind: ListKind.folder);
    final a = await store.addList(
      'Alpha App',
      kind: ListKind.project,
      parentId: area.id,
    );
    await VibeSync.of(store).link(a.id, 'someone/alpha');
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await store.setPref('hobby.starter.hide', '1');
    await tester.pumpWidget(
      CalmTasksApp(
        store: store,
        widgets: HomeWidgetBridge(),
        updater: AppUpdater(),
      ),
    );
    await tester.pumpAndSettle();
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // ignore: unawaited_futures
    nav.push(ProjectScreen.route(area.id));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-hobby-${area.id}')), findsOneWidget);
    expect(find.text('My apps'), findsOneWidget);
    await tester.tap(find.text('🧪 Testing'));
    await tester.pumpAndSettle();
    expect(store.pref('vibe.mode.${area.id}'), 'testing');
    expect(find.text('Ready to test'), findsOneWidget);
    expect(find.text('Ideas inbox'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('vibe-app-${a.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('vibe-hobby-${area.id}')), findsNothing);
  });

  test('build bells ring when the build finishes, then go', () async {
    final store = await _store();
    final on = await toggleBell(store, 'someone/alpha', 12, 'Alpha');
    expect(on, isTrue);
    expect(hasBell(store, 'someone/alpha', 12), isTrue);
    final sent = <String>[];
    Future<bool> note(String t, String x, int id) async {
      sent.add(t);
      return true;
    }

    // Still building: nothing yet.
    await ringBells(
      store,
      (_) => VibeSnapshot(
        repo: 'someone/alpha',
        runs: [
          RunInfo(title: '', number: 12, branch: 'main', status: 'in_progress'),
        ],
      ),
      notify: note,
    );
    expect(sent, isEmpty);
    expect(hasBell(store, 'someone/alpha', 12), isTrue);
    await ringBells(
      store,
      (_) => VibeSnapshot(
        repo: 'someone/alpha',
        runs: [
          RunInfo(
            title: '',
            number: 12,
            branch: 'main',
            status: 'completed',
            conclusion: 'success',
          ),
        ],
      ),
      notify: note,
    );
    expect(sent, ['✅ Alpha 12 is done']);
    expect(hasBell(store, 'someone/alpha', 12), isFalse);
    // Same id as Android's String.hashCode-based one.
    expect(const BuildBell('a/b', 1, 'x').notifyId, isA<int>());
  });

  test('last planned build rings by default; a tap turns it off', () async {
    final store = await _store();
    const repo = 'someone/alpha';
    VibeSnapshot snap(List<int> coming) => VibeSnapshot(
      repo: repo,
      note: VibeNote(
        coming: [
          for (final b in coming) ComingBuild(build: b, stage: 'planned'),
        ],
      ),
    );
    await placeAutoBells(store, [
      (1, repo, 'Alpha', snap([30, 31, 32])),
    ]);
    expect(bellsOf(store).single.build, 32);
    expect(bellsOf(store).single.auto, 'last');
    // A new build planned: the bell moves to it.
    await placeAutoBells(store, [
      (1, repo, 'Alpha', snap([30, 31, 32, 33])),
    ]);
    expect(bellsOf(store).single.build, 33);
    // Tapping its 🔔 off keeps it off.
    await toggleBell(store, repo, 33, 'Alpha');
    await placeAutoBells(store, [
      (1, repo, 'Alpha', snap([30, 31, 32, 33])),
    ]);
    expect(hasBell(store, repo, 33), isFalse);
    // Turned off in settings: no automatic bells.
    await const AppNotify(last: false).save(store, 1);
    await placeAutoBells(store, [
      (1, repo, 'Alpha', snap([34])),
    ]);
    expect(bellsOf(store), isEmpty);
  });

  testWidgets('plan editor: move between builds, 5 max, add, remove', (
    tester,
  ) async {
    final store = await _store();
    final app = await store.addList('Alpha App', kind: ListKind.project);
    final sync = VibeSync.of(store);
    await sync.link(app.id, 'someone/alpha');
    await store.setPref(
      'vibe.snap.${app.id}',
      jsonEncode(
        VibeSnapshot(
          repo: 'someone/alpha',
          note: VibeNote(
            coming: [
              const ComingBuild(build: 40, items: ['A', 'B', 'C', 'D', 'E']),
              const ComingBuild(build: 41, items: ['F']),
            ],
          ),
        ).toJson(),
      ),
    );
    await store.setPref('hobby.starter.hide', '1');
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(home: PlanEditor(listId: app.id)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('5/5'), findsOneWidget);
    expect(find.text('1/5'), findsOneWidget);
    // Build 40 is full: Add is off there.
    final add40 = tester.widget<ButtonStyleButton>(
      find.byKey(const ValueKey('plan-add-40')),
    );
    expect(add40.onPressed, isNull);
    // Remove "A", then add one to 41.
    await tester.tap(find.byKey(const ValueKey('plan-remove-1')));
    await tester.pumpAndSettle();
    expect(find.text('4/5'), findsOneWidget);
    expect(planOverride(store, app.id)![40], ['B', 'C', 'D', 'E']);
    await tester.tap(find.byKey(const ValueKey('plan-add-41')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('plan-add-field')), 'G');
    await tester.tap(find.byKey(const ValueKey('plan-add-ok')));
    await tester.pumpAndSettle();
    expect(planOverride(store, app.id)![41], ['F', 'G']);
    expect(find.byKey(const ValueKey('plan-send')), findsOneWidget);
    // The message for Claude lists the new order.
    expect(
      planMessage('Alpha', planOverride(store, app.id)!),
      contains('Build 41:\n1. F\n2. G'),
    );
    // The limit can go up to 12.
    expect(planLimit(store), 5);
    await store.setPref('vibe.plan.max', '12');
    await tester.pumpAndSettle();
    expect(find.text('Limit 12'), findsOneWidget);
    expect(find.text('4/12'), findsOneWidget);
    await store.setPref('vibe.plan.max', '40');
    expect(planLimit(store), 12);
  });
}
