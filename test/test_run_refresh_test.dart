import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:flutter_test/flutter_test.dart';

String list(int rev, List<(String, int)> cases) =>
    '{"rev":$rev,"cases":[${cases.map((c) => '{"id":"${c.$1}","build":${c.$2},"area":"Today","title":"${c.$1}"}').join(',')}]}';

void main() {
  test('Refresh swaps in the newest cases; later builds wait', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    var remote = list(3, [('new1', 90), ('keep', 80), ('later', 95)]);
    final t = TestRun(
      store,
      build: 90,
      loadCases: () async => list(2, [('old', 70), ('keep', 80)]),
      fetchCases: () async => remote,
    );
    await Future<void>.delayed(Duration.zero);
    expect(t.cases.map((c) => c.id), ['old', 'keep']);
    expect(await t.refreshCases(), (1, 1));
    expect(t.cases.map((c) => c.id), ['new1', 'keep']);
    expect(t.comingWithUpdate, 1);
    // An older list never replaces a newer one.
    remote = list(1, [('ancient', 1)]);
    await t.refreshCases();
    expect(t.cases.map((c) => c.id), ['new1', 'keep']);
  });

  test('priority, section and tags on cases and ideas', () async {
    final store = TaskStore(MemoryTaskRepository());
    await store.load(seed: false);
    final t = TestRun(store, loadCases: () async => list(1, [('a', 1)]));
    await Future<void>.delayed(Duration.zero);
    final c = t.cases.single;
    expect((t.priorityOf(c), t.sectionOfCase(c)), (3, 'Today'));
    await t.setMeta(
      'a',
      const ItemMeta(priority: 1, section: 'Habits', tags: ['ui']),
    );
    expect((t.priorityOf(c), t.sectionOfCase(c)), (1, 'Habits'));
    final k = await t.addIdea('Crash', page: 'Project · Garden', bug: true);
    final s = t.suggestions.single;
    // Build 347: everything starts at None (white), bugs too.
    expect((t.ideaPriority(s), t.ideaSection(s)), (5, 'Projects'));
    await t.setMeta(k!, const ItemMeta(tags: ['crash']));
    expect(t.allTags, ['crash', 'ui']);
    await t.setPriorityFilter(1);
    await t.setTagFilter('ui');
    expect((t.priorityFilter, t.tagFilter), (1, 'ui'));
  });
}
