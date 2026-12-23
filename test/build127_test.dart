import 'package:calm_tasks/core/testrun.dart';
import 'package:calm_tasks/data/drafts.dart';
import 'package:calm_tasks/data/project_extras.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/test_run.dart';
import 'package:calm_tasks/platform/place_search.dart';
import 'package:calm_tasks/ui/appointments/appointments.dart';
import 'package:flutter_test/flutter_test.dart';

const _cases =
    '{"cases":[{"id":"x1","area":"Food","title":"Search food","build":107,'
    '"do":"d","expect":"e"}]}';

Future<(TaskStore, TestRun)> _run() async {
  var tick = 0;
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 23, 9, 0, tick++),
  );
  await store.load(seed: false);
  final t = TestRun(store, loadCases: () async => _cases);
  await Future<void>.delayed(Duration.zero);
  return (store, t);
}

void main() {
  test(
    'later builds: saved for a build, joins the cart when it is next',
    () async {
      final (_, t) = await _run();
      final a = (await t.addIdea('Dark widgets'))!;
      final b = (await t.addIdea('Bigger font'))!;
      await t.planFor(a, 131);
      await t.planFor(b, 133);
      expect(t.inBatch(a), isFalse);
      expect(t.later.keys, [131, 133]);
      expect(t.later[131]!.ideas.single.key, a);
      expect(t.isPlanned(a), isTrue);

      // Build 131 is next: a moves into the cart; b waits.
      await t.promoteDue(131);
      expect(t.inBatch(a), isTrue);
      expect(t.plannedFor(a), isNull);
      expect(t.plannedFor(b), 133);

      // Putting it in the cart takes it off its later build.
      await t.setInBatch(b, true);
      expect(t.plannedFor(b), isNull);
      expect(t.later, isEmpty);
    },
  );

  test('a problem waits for you; works goes in the cart by itself', () async {
    final (_, t) = await _run();
    await t.mark('x1', Verdict.problem);
    expect(t.inBatch('x1'), isFalse);
    expect(t.isPlanned('x1'), isFalse);
    await t.planFor('x1', 129);
    expect(t.later[129]!.cases.single.id, 'x1');
  });

  test('Low priority sticks; Bug makes it a bug report', () async {
    final (store, t) = await _run();
    final k = (await t.addIdea('Tidy the settings'))!;
    await t.setMeta(k, t.meta(k).copyWith(priority: 5));
    // Read back fresh, as after a restart.
    final again = TestRun(store, loadCases: () async => _cases);
    final s = again.suggestions.single;
    expect(again.ideaPriority(s), 5);
    expect(priorityName(again.ideaPriority(s)), 'Low');
    expect(again.isBugIdea(s), isFalse);

    await again.setIdeaBug(k, true);
    final bug = again.suggestions.single;
    expect(bug.bug, isTrue);
    expect(again.ideaPriority(bug), 4);
    expect(again.isBugIdea(bug), isTrue);
    await again.setIdeaBug(k, false);
    expect(again.isBugIdea(again.suggestions.single), isFalse);
  });

  test('send report puts bug reports under Bugs', () async {
    final (_, t) = await _run();
    await t.addIdea('Dark widgets');
    final k = (await t.addIdea('Total is wrong'))!;
    await t.setMeta(k, t.meta(k).copyWith(priority: 4));
    final text = suggestionReport(
      t.suggestions,
      build: 125,
      isBug: t.isBugIdea,
    );
    expect(text, contains('Features:\n\n1. Dark widgets'));
    expect(text, contains('Bugs:\n\n2. Total is wrong'));
  });

  test('address search: rough location ranks nearby places first', () async {
    Uri? asked;
    final s = PlaceSearch(
      get: (u) async {
        asked = u;
        return '{}';
      },
    );
    await s.find('smile dental', near: (45.5231, -122.6765));
    expect(asked!.queryParameters['lat'], '45.5');
    expect(asked!.queryParameters['lon'], '-122.7');
    await s.find('smile dental');
    expect(asked!.queryParameters.containsKey('lat'), isFalse);
  });

  test('Drafts box: keeps set-aside words by where they came from', () async {
    final (store, _) = await _run();
    final box = DraftBox(store);
    await box.add({
      'appt.title': 'Dentist',
      'appt.note': '',
      'appt.place': 'Main St',
    });
    await box.add({'quick.title': 'Buy milk'});
    await box.add({'quick.title': '  '});
    final all = box.all;
    expect(all.length, 2);
    expect(all.first.source, 'quick');
    expect(all.last.text, 'Dentist\nMain St');
    expect(draftSourceName(all.last.source), 'Appointments');
    await box.remove(all.first.id);
    expect(box.all.single.source, 'appt');
  });

  test('project extras: research, budget, progress log', () async {
    final (store, _) = await _run();
    final x = ProjectExtras(store, 7);
    await x.addResearch('', url: 'https://example.com/primer');
    expect(x.research.single.title, 'https://example.com/primer');
    await x.toggleResearch(x.research.single.id);
    expect(x.research.single.done, isTrue);

    await x.addExpense('Paint', 24.5);
    await x.addExpense('Brushes', 1200);
    await x.setCap(1000);
    await x.togglePaid(x.expenses.first.id);
    final t = budgetTotals(x.expenses, x.cap);
    expect(t.planned, 1224.5);
    expect(t.paid, 24.5);
    expect(t.cap, 1000);
    expect(money(1224.5), '\$1,224.50');
    expect(money(12), '\$12');

    await x.addLog('Primed it');
    await x.addLog('First coat');
    expect(x.log.first.text, 'First coat');
    await x.removeLog(x.log.first.id);
    expect(x.log.single.text, 'Primed it');
    // Each project keeps its own.
    expect(ProjectExtras(store, 8).log, isEmpty);
  });

  test('a meeting link in Where means remote', () {
    expect(looksLikeMeetingLink('https://zoom.us/j/123'), isTrue);
    expect(looksLikeMeetingLink('meet.google.com/abc-defg-hij'), isTrue);
    expect(looksLikeMeetingLink('us02web.zoom.us/j/9'), isTrue);
    expect(looksLikeMeetingLink('12 Main Street'), isFalse);
    expect(looksLikeMeetingLink('Smile Dental'), isFalse);
  });
}
