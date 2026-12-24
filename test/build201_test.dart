import 'dart:convert';

import 'package:calm_tasks/core/build_progress.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('areas: Hobbies, Home & Life, Ventures', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final room = await store.addList('My room', color: 1);
    expect(areaKindOf(store, room.id), AreaKind.hobby);
    await setAreaKind(store, room.id, AreaKind.home);
    expect(areaKindOf(store, room.id), AreaKind.home);
    expect(AreaKind.home.label, 'Home & Life');
    await setAreaKind(store, room.id, AreaKind.venture);
    expect(areaKindOf(store, room.id), AreaKind.venture);
    await setAreaKind(store, room.id, AreaKind.hobby);
    expect(areaKindOf(store, room.id), AreaKind.hobby);
  });

  test('changelog from the commit when a project has no cases', () async {
    expect(changesFromTitle('Build 199: running-low alerts; Serper backup'), [
      'Running-low alerts',
      'Serper backup',
    ]);
    expect(changesFromTitle("Loading bar learns each game's launch time"), [
      "Loading bar learns each game's launch time",
    ]);
    expect(changesFromTitle('Merge branch x'), isEmpty);
    expect(changesFromTitle('Status: working'), isEmpty);

    final store = TaskStore(MemoryTaskRepository());
    await store.load();
    final p = await store.addList('TrailerSaver', color: 1);
    await store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode({
        'r': 'me/trailersaver',
        'u': [
          {
            'run_number': 78,
            'head_branch': 'main',
            'status': 'completed',
            'conclusion': 'success',
            'display_title': 'Loading bar learns launch times',
          },
        ],
      }),
    );
    final run = TestRun.makeProject(store, p.id);
    expect(run.changesIn(78), ['Loading bar learns launch times']);
    expect(run.changesIn(77), isEmpty);
  });
}
