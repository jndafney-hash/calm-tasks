import 'dart:convert';

import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/vibe.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/vibe_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a live check picks up a new question, then the answer', () async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime.utc(2026, 12, 24, 6),
    );
    await store.load();
    final p = await store.addList('App', kind: ListKind.project);
    var note = {'state': 'working', 'updated': '2026-12-24T05:59:00Z'};
    final asked = <String>[];
    final sync = VibeSync(
      store,
      get: (u) async {
        asked.add(u.toString());
        if (u.path.endsWith('/actions/runs')) {
          return (200, utf8.encode('{"workflow_runs": []}'));
        }
        if (u.host == 'raw.githubusercontent.com' &&
            u.path.endsWith('/.calm/status.json')) {
          // Build 372: status notes come from the file host.
          return (200, utf8.encode(jsonEncode(note)));
        }
        return (404, <int>[]);
      },
    );
    VibeSync.use(store, sync);
    await sync.link(p.id, 'me/app');
    await store.setPref('vibe.branches.${p.id}', 'main');
    await store.setPref(
      'vibe.snap.${p.id}',
      jsonEncode(const VibeSnapshot(repo: 'me/app').toJson()),
    );

    note = {
      'state': 'question',
      'question': 'Layout A or B?',
      'updated': '2026-12-24T06:00:00Z',
    };
    await sync.liveCheck(p.id);
    expect(sync.stateOf(p.id)!.kind, VibeKind.question);
    expect(sync.isBusy(p.id), isTrue);
    expect(
      !asked.any((u) => u.contains('/contents/')) &&
          asked.any(
            (u) => u.contains(
              'raw.githubusercontent.com/me/app/main/.calm/status.json',
            ),
          ),
      isTrue,
    );

    note = {'state': 'working', 'updated': '2026-12-24T06:01:00Z'};
    await sync.liveCheck(p.id);
    expect(sync.stateOf(p.id)!.kind, isNot(VibeKind.question));
  });
}
