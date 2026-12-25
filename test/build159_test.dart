import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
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

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];

String _runs(List<(int, String, String, String?)> r) => jsonEncode({
  'workflow_runs': [
    for (final (n, b, st, c) in r)
      {
        'run_number': n,
        'head_branch': b,
        'status': st,
        'conclusion': c,
        'run_started_at': '2026-12-23T08:55:00Z',
        'updated_at': '2026-12-23T09:00:00Z',
      },
  ],
});

/// A fake GitHub: two repos, a question on trailersaver's branch.
Future<(int, List<int>)> _github(Uri u) async {
  final s = u.toString();
  List<int> b(String x) => utf8.encode(x);
  if (s.contains('/users/')) {
    return (
      200,
      b(
        jsonEncode([
          {
            'full_name': 'me/calm-tasks',
            'name': 'calm-tasks',
            'default_branch': 'main',
            'pushed_at': '2026-12-22T10:00:00Z',
          },
          {
            'full_name': 'me/trailersaver',
            'name': 'trailersaver',
            'default_branch': 'main',
            'description': 'Game trailers as a screensaver',
            'pushed_at': '2026-12-22T10:00:00Z',
          },
          {'full_name': 'me/fork', 'name': 'fork', 'fork': true},
        ]),
      ),
    );
  }
  if (s.contains('trailersaver/actions/runs')) {
    return (200, b(_runs([(60, 'claude/x', 'completed', 'success')])));
  }
  if (s.contains('calm-tasks/actions/runs')) {
    return (200, b(_runs([(157, 'main', 'completed', 'success')])));
  }
  if (s.contains('trailersaver/claude/x/.calm/status.json')) {
    return (
      200,
      b(
        jsonEncode({
          'state': 'question',
          'question': 'Mute trailers by default?',
          'session': 'https://claude.ai/code/session_1',
          'updated': '2026-12-23T08:00:00Z',
        }),
      ),
    );
  }
  if (s.contains('calm-tasks/releases/download/latest/version.json')) {
    return (200, b('{"build": 157}'));
  }
  if (s.contains('trailersaver/main/android/app/src/main/res/mipmap-xxxhdpi')) {
    return (200, _png);
  }
  return (404, const <int>[]);
}

void main() {
  test('vibe state: question, then failed, building, ready, quiet', () {
    final runsOk = parseRuns(_runs([(10, 'main', 'completed', 'success')]));
    const q = VibeNote(state: 'question', question: 'Which color?');
    expect(
      vibeState(
        VibeSnapshot(repo: 'a/b', note: q, runs: runsOk),
        tested: 0,
      ).kind,
      VibeKind.question,
    );
    final failed = parseRuns(_runs([(11, 'main', 'completed', 'failure')]));
    expect(
      vibeState(VibeSnapshot(repo: 'a/b', runs: failed), tested: 0).kind,
      VibeKind.failed,
    );
    final going = parseRuns(_runs([(12, 'x', 'in_progress', null)]));
    final b = vibeState(
      VibeSnapshot(repo: 'a/b', runs: going),
      tested: 0,
      now: DateTime.utc(2026, 12, 23, 9),
    );
    expect((b.kind, b.build), (VibeKind.building, 12));
    expect(
      vibeState(
        VibeSnapshot(repo: 'a/b', runs: runsOk, release: 9),
        tested: 7,
      ).text,
      'Build 9 ready to test',
    );
    expect(
      vibeState(
        VibeSnapshot(repo: 'a/b', runs: runsOk, release: 9),
        tested: 9,
      ).kind,
      VibeKind.quiet,
    );
  });

  test('sync: links your project, adds new repos, logo, question', () async {
    final store = await _store();
    final mine = await store.addList('Calm Tasks', kind: ListKind.project);
    final sync = VibeSync(store, get: _github, build: 155);
    String? saved;
    sync.saveLogo = (id, bytes) async => saved = '/logos/$id.png';
    VibeSync.use(store, sync);
    final was = VibeSync.enabled;
    VibeSync.enabled = true;
    addTearDown(() => VibeSync.enabled = was);
    await sync.sync(force: true);

    expect(sync.repoOf(mine.id), 'me/calm-tasks');
    final ts = store.index.lists.firstWhere((l) => l.name == 'Trailersaver');
    expect(ts.isProject, isTrue);
    expect(store.index.list(ts.parentId)!.name, 'Vibe code');
    expect(ProjectExtras(store, ts.id).summary, contains('screensaver'));
    expect(store.pref('logo.${ts.id}'), saved);
    expect(store.index.lists.where((l) => l.name == 'Fork'), isEmpty);

    // Claude's question turns trailersaver yellow, with the chat link.
    final h = ProjectExtras(store, ts.id).status;
    expect(h.status, ProjectStatus.yellow);
    expect(h.reason, 'Claude asks: Mute trailers by default?');
    expect(sync.sessionOf(ts.id), 'https://claude.ai/code/session_1');
    // Calm Tasks: build 157 is out and 155 is installed.
    expect(sync.stateOf(mine.id)!.text, 'Build 157 ready to test');
    await sync.markTested(mine.id, 157);
    expect(ProjectExtras(store, mine.id).status.status, ProjectStatus.green);

    // A red you set stays red.
    await ProjectExtras(
      store,
      ts.id,
    ).setHold(const ProjectHold(ProjectStatus.red, reason: 'Kiln broke'));
    expect(ProjectExtras(store, ts.id).status.status, ProjectStatus.red);

    // Deleted projects don't come back.
    await store.deleteList(ts.id);
    await sync.sync(force: true);
    expect(store.index.lists.where((l) => l.name == 'Trailersaver'), isEmpty);
  });

  test('status log: days stuck in the last 30', () async {
    final store = await _store();
    final p = await store.addList('Kiln', kind: ListKind.project);
    final x = ProjectExtras(store, p.id);
    _now = DateTime(2026, 12, 20, 10);
    await x.setHold(
      ProjectHold(
        ProjectStatus.red,
        reason: 'Parts',
        back: DateTime(2026, 12, 27),
      ),
    );
    _now = DateTime(2026, 12, 23, 9);
    final days = x.statusDays(30);
    expect(days.where((d) => d == ProjectStatus.red).length, 4);
    expect(x.hold.back, DateTime(2026, 12, 27));
    expect(x.hold.since, DateTime(2026, 12, 20, 10));
  });

  test('builds in flight: every build on its way, newest first', () {
    final runs = parseRuns(
      _runs([
        (158, 'claude/x', 'in_progress', null),
        (157, 'main', 'in_progress', null),
        (156, 'claude/x', 'completed', 'success'),
        (155, 'main', 'completed', 'success'),
      ]),
    );
    final l = buildsInFlight(
      runs,
      current: 155,
      now: DateTime.utc(2026, 12, 23, 9),
    );
    expect(l.map((p) => (p.build, p.stage)), [
      (159, BuildStage.checking),
      (157, BuildStage.building),
    ]);
  });

  testWidgets('project page: Claude question, Continue in Claude', (
    tester,
  ) async {
    final store = await _store();
    final sync = VibeSync(store, get: _github, build: 155);
    sync.saveLogo = (id, bytes) async => null;
    VibeSync.use(store, sync);
    final was = VibeSync.enabled;
    VibeSync.enabled = true;
    addTearDown(() => VibeSync.enabled = was);
    await sync.sync(force: true);
    final ts = store.index.lists.firstWhere((l) => l.name == 'Trailersaver');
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
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(ProjectScreen.route(ts.id));
    await tester.pumpAndSettle();
    // Build 357: no "Waiting on me" pill on a Vibe Code app's page.
    expect(find.text('Waiting on me'), findsNothing);
    // Build 219: the question is pinned in its own blue box.
    expect(find.text('Claude asked'), findsOneWidget);
    expect(find.text('Mute trailers by default?'), findsWidgets);
    expect(find.byKey(ValueKey('vibe-panel-${ts.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('vibe-continue-${ts.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('status-history-${ts.id}')), findsOneWidget);
  });
}
