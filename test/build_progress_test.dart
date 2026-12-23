import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/ui/settings/test_run_home.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

RunInfo run(int n, String b, String status, int startMin, [int? endMin]) {
  final t0 = DateTime.utc(2026, 12, 23, 4);
  return RunInfo(
    number: n,
    branch: b,
    status: status,
    conclusion: status == 'completed' ? 'success' : null,
    started: t0.add(Duration(minutes: startMin)),
    updated: t0.add(Duration(minutes: endMin ?? startMin)),
  );
}

void main() {
  final history = [
    run(109, 'main', 'completed', -50, -40),
    run(108, 'claude/x', 'completed', -60, -50),
  ];
  final now = DateTime.utc(2026, 12, 23, 4, 5);

  test('checking: building 111 after branch run 110, minutes left', () {
    final p = buildProgress(
      [run(110, 'claude/x', 'in_progress', 0), ...history],
      current: 109,
      now: now,
    );
    expect(p.stage, BuildStage.checking);
    expect(p.build, 111);
    expect(p.fraction, closeTo(0.25, 0.01));
    expect(p.left.inMinutes, 15);
  });

  test('building, then ready', () {
    final b = [
      run(111, 'main', 'in_progress', 10),
      run(110, 'claude/x', 'completed', 0, 10),
      ...history,
    ];
    final p = buildProgress(
      b,
      current: 109,
      now: now.add(const Duration(minutes: 10)),
    );
    expect(p.stage, BuildStage.building);
    expect(p.build, 111);
    expect(p.fraction, closeTo(0.75, 0.01));
    final done = buildProgress(
      [run(111, 'main', 'completed', 10, 20), ...b.skip(1)],
      current: 109,
      now: now.add(const Duration(minutes: 30)),
    );
    expect(done.stage, BuildStage.ready);
    expect(
      buildProgress(history, current: 109, now: now).stage,
      BuildStage.idle,
    );
  });

  test('parses GitHub runs', () {
    final r = parseRuns(
      '{"workflow_runs":[{"run_number":110,"head_branch":"main",'
      '"status":"in_progress","conclusion":null,'
      '"run_started_at":"2026-12-23T04:07:29Z","updated_at":"2026-12-23T04:07:51Z"}]}',
    );
    expect(r.single.number, 110);
    expect(r.single.isMain, isTrue);
    expect(parseRuns('nope'), isEmpty);
  });

  testWidgets('the bar on Home says when the build is ready', (tester) async {
    BuildTracker.fetch = () async => [
      run(111, 'main', 'completed', 10, 20),
      run(110, 'claude/x', 'completed', 0, 10),
    ];
    addTearDown(() => BuildTracker.fetch = null);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: BuildTracker())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Build 111 is ready'), findsOneWidget);
  });

  test('after a send, before CI: Claude is working, with a learned time', () {
    final now = DateTime.utc(2026, 12, 23, 12);
    final history = [run(111, 'main', 'completed', 10, 20)];
    final p = buildProgress(
      history,
      current: 111,
      now: now,
      sentAt: now.subtract(const Duration(minutes: 20)),
      sentFor: 113,
      turnaround: usualTurnaround([50, 60, 70]),
    );
    expect(p.stage, BuildStage.working);
    expect(p.build, 113);
    expect(p.left, const Duration(minutes: 40));
    expect(p.eta(now), now.add(const Duration(minutes: 40)));
    // Already built (or no send): no working bar.
    expect(
      buildProgress(
        history,
        current: 111,
        now: now,
        sentAt: now,
        sentFor: 111,
      ).stage,
      BuildStage.idle,
    );
    expect(usualTurnaround(const []), const Duration(minutes: 45));
  });
}
