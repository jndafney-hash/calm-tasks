import 'dart:convert';

import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/ui/projects/vibe_panel.dart';
import 'package:calm_tasks/ui/settings/run_theme.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/settings/test_run_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets("a project's Test Run takes its colors", (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 23, 9),
    );
    await store.load();
    final p = await store.addList(
      'Trailersaver',
      kind: ListKind.project,
      color: 0xFFD03A3A,
    );
    await VibeSync.of(store).link(p.id, 'me/trailersaver');
    await store.setPref(
      'vibe.testrun.${p.id}',
      jsonEncode({'rev': 3, 'cases': []}),
    );
    // A cached icon color wins over the list color.
    await store.setPref('logo.${p.id}', '/logos/ts.png');
    await store.setPref('logo.seed.${p.id}', '/logos/ts.png|${0xFF2E7D32}');
    expect(projectSeed(store, p.id), const Color(0xFF2E7D32));
    await store.setPref('logo.${p.id}', '');
    expect(projectSeed(store, p.id), const Color(0xFFD03A3A));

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
    final nav = Navigator.of(tester.element(find.byType(Scaffold).first));
    nav.push(TestRunScreen.route());
    await tester.pumpAndSettle();
    Color primary() =>
        Theme.of(tester.element(find.byKey(const ValueKey('testrun-project'))))
            .colorScheme
            .primary;
    final calm = primary();
    await TestRun.setActive(store, p.id);
    await tester.pumpAndSettle();
    final ts = primary();
    expect(ts, isNot(calm));
    final hsl = HSLColor.fromColor(ts);
    // Reddish, from the project's color.
    expect(hsl.hue < 30 || hsl.hue > 330, isTrue, reason: '$hsl');

    // Send goes to the project's own Claude chat.
    await VibeSync.of(store)
        .setSession(p.id, 'https://claude.ai/code/session_ts');
    expect(
      claudeChatFor(store, TestRun.forProject(store, p.id)),
      'https://claude.ai/code/session_ts',
    );
    expect(claudeChatFor(store, TestRun.of(store)), '');
    lastSentTo = null;
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('calm_tasks/links'),
      (c) async {
        opened.add('${(c.arguments as Map)['uri']}');
        return true;
      },
    );
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final sending = sendToClaude(
      tester.element(find.byKey(const ValueKey('testrun-project'))),
      'Trailersaver build 1: works',
      run: TestRun.forProject(store, p.id),
    );
    await tester.pumpAndSettle();
    await sending;
    expect(lastSentTo, 'https://claude.ai/code/session_ts');
    expect(copied, 'Trailersaver build 1: works');
    expect(opened, ['https://claude.ai/code/session_ts']);
    expect(
      find.text('Copied. Paste it into the Trailersaver chat.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('live build bar: newest build, tap for the others', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 23, 9);
    final store = TaskStore(MemoryTaskRepository(), clock: () => now);
    await store.load();
    final p = await store.addList('Trailersaver', kind: ListKind.project);
    await VibeSync.of(store).link(p.id, 'me/trailersaver');
    String t(Duration ago) => now.subtract(ago).toUtc().toIso8601String();
    Map<String, Object?> run(
      int n,
      String branch,
      String status,
      Duration ago, [
      String? end,
    ]) => {
      'run_number': n,
      'head_branch': branch,
      'status': status,
      'conclusion': end,
      'run_started_at': t(ago),
      'updated_at': t(ago - const Duration(minutes: 4)),
    };
    final runs = parseRuns(
      jsonEncode({
        'workflow_runs': [
          run(65, 'claude/y', 'in_progress', const Duration(minutes: 1)),
          run(64, 'main', 'in_progress', const Duration(minutes: 3)),
          run(63, 'claude/x', 'in_progress', const Duration(minutes: 2)),
          run(62, 'main', 'completed', const Duration(hours: 2), 'success'),
          run(
            61,
            'claude/x',
            'completed',
            const Duration(hours: 2, minutes: 8),
            'success',
          ),
        ],
      }),
    );
    await store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode(
        VibeSnapshot(repo: 'me/trailersaver', runs: runs, release: 62).toJson(),
      ),
    );
    await VibeSync.of(store).markTested(p.id, 62);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: ProjectBuildBar(listId: p.id)),
        ),
      ),
    );
    await tester.pump();
    final top = find.byKey(ValueKey('vibe-build-top-${p.id}'));
    // Oldest first (build 213).
    expect(tester.widget<Text>(top).data, startsWith('Build 64 · Building'));
    expect(find.text('+1'), findsOneWidget);
    expect(find.byKey(const ValueKey('vibe-build-66')), findsNothing);
    await tester.tap(find.byKey(ValueKey('vibe-builds-${p.id}')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('vibe-build-66')), findsOneWidget);
    expect(find.textContaining('Build 66 · Checking'), findsOneWidget);
    // Flip it: newest on top, remembered.
    await tester.tap(find.byKey(ValueKey('builds-order-${p.id}')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<Text>(top).data, startsWith('Build 66 · Checking'));
    expect(find.byKey(const ValueKey('vibe-build-64')), findsOneWidget);
    expect(store.pref('builds.newest_first'), '1');
    // Unmount: the 5 s ticker stops with it.
    await tester.pumpWidget(const SizedBox());
  });
}
