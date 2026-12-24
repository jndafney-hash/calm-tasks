import 'dart:convert';
import 'dart:io';

import 'package:calm_tasks/core/build_progress.dart';

import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/ui/projects/project_extras_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('changes as short points', () {
    expect(
      summarizeChange(
        "Loading bar learns each game's launch time (launching unchanged)",
      ),
      "Loading bar learns each game's launch time",
    );
    expect(
      summarizeChange('Window fix — refits fullscreen after the display wakes'),
      'Window fix',
    );
    expect(
      summarizeChange('one two three four five six seven eight nine ten'),
      'one two three four five six seven eight…',
    );
  });

  test('every build since the one you tried, newest first', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('TrailerSaver', color: 1);
    Map<String, Object?> run(int n, String t) => {
      'run_number': n,
      'head_branch': 'main',
      'status': 'completed',
      'conclusion': 'success',
      'display_title': t,
    };
    await store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode({
        'r': 'me/trailersaver',
        'u': [
          run(80, 'Build 80: shuffle fix; quieter start'),
          run(79, 'Status: working'),
          run(78, 'Loading bar learns launch times'),
          run(76, 'Old change'),
        ],
      }),
    );
    final r = TestRun.makeProject(store, p.id);
    final g = changesSince(r, 76, 80);
    expect([for (final x in g) x.$1], [80, 78]);
    expect(g.first.$2, ['Shuffle fix', 'Quieter start']);
    // Not known: just the newest.
    expect([for (final x in changesSince(r, 0, 80)) x.$1], [80]);
  });

  test("a project's public changelog.json wins over its commit", () async {
    final raw = File('test/fixtures/trailersaver_changelog.json')
        .readAsStringSync();
    final log = parseChangelog(raw);
    expect(log[79], isNotEmpty);
    expect(parseChangelog('nope'), isEmpty);

    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('TrailerSaver', color: 1);
    await store.setPref('vibe.changelog.${p.id}', raw);
    await store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode({
        'r': 'me/trailersaver',
        'u': [
          {
            'run_number': 79,
            'head_branch': 'main',
            'status': 'completed',
            'conclusion': 'success',
            'display_title': 'Commit words',
          },
        ],
      }),
    );
    final r = TestRun.makeProject(store, p.id);
    expect(r.changesIn(79), log[79]);
    expect(changesSince(r, 77, 79).map((g) => g.$1), [79, 78]);
  });
}
