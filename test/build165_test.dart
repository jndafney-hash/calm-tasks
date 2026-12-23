import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/daily_lines.dart';
import 'package:calm_tasks/data/daily_picks.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/home/daily_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

var _now = DateTime(2026, 12, 23, 9);

Future<TaskStore> _store() async {
  _now = DateTime(2026, 12, 23, 9);
  final store = TaskStore(MemoryTaskRepository(), clock: () => _now);
  await store.load(seed: false);
  return store;
}

void main() {
  test('ids are unique and every line has its parts', () {
    for (final all in [dadJokes, dailyQuotes]) {
      expect(all.map((l) => l.id).toSet().length, all.length);
    }
    for (final j in dadJokes) {
      expect(j.more, isNotEmpty);
      expect(jokeTags.keys, contains(j.tag));
    }
    for (final q in dailyQuotes) {
      expect(quoteTags.keys, contains(q.tag));
    }
    expect(dadJokes.length, greaterThan(90));
  });

  test('a thumbs down never comes back; liked kinds come up more', () {
    final down = dadJokes.first;
    final ratings = {down.id: -1};
    for (var s = 0; s < 300; s++) {
      expect(
        pickLine(dadJokes, ratings: ratings, recent: const [], seed: s).id,
        isNot(down.id),
      );
    }
    // Like three food jokes: food shows up more than its share.
    final food = [
      for (final j in dadJokes)
        if (j.tag == 'food') j,
    ];
    final liked = {for (final j in food.take(3)) j.id: 1};
    var plain = 0, tuned = 0;
    for (var s = 0; s < 600; s++) {
      if (pickLine(
            dadJokes,
            ratings: const {},
            recent: const [],
            seed: s,
          ).tag ==
          'food') {
        plain++;
      }
      if (pickLine(dadJokes, ratings: liked, recent: const [], seed: s).tag ==
          'food') {
        tuned++;
      }
    }
    expect(tuned, greaterThan(plain));
  });

  test('same joke all day; a new one tomorrow; another on request', () async {
    final store = await _store();
    final p = DailyPicks(store);
    final first = p.today('j');
    await Future<void>.delayed(Duration.zero);
    expect(p.today('j').id, first.id);
    await p.another('j');
    final second = p.today('j');
    expect(second.id, isNot(first.id));
    _now = DateTime(2026, 12, 24, 9);
    expect(p.today('j').id, isNot(second.id));
  });

  testWidgets('Today card: punchline, swipe to the quote, thumbs', (
    tester,
  ) async {
    DailyCard.enabled = true;
    addTearDown(() => DailyCard.enabled = false);
    final store = await _store();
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
    final card = find.byKey(const ValueKey('daily-card'));
    // Build 179: it lives behind the greeting. Swipe it for the joke.
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('DAD JOKE OF THE DAY'), findsNothing);
    await tester.drag(card, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('DAD JOKE OF THE DAY'), findsOneWidget);
    expect(find.text('Good morning'), findsNothing);
    final joke = DailyPicks(store).today('j');
    expect(find.text(joke.text), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('daily-reveal')));
    await tester.pumpAndSettle();
    expect(find.text(joke.more), findsOneWidget);
    // Hide it again, then show it.
    await tester.tap(find.byKey(const ValueKey('daily-hide')));
    await tester.pumpAndSettle();
    expect(find.text(joke.more), findsNothing);
    await tester.tap(find.byKey(const ValueKey('daily-reveal')));
    await tester.pumpAndSettle();
    // Share: the joke, the quote, or both.
    await tester.tap(find.byKey(const ValueKey('daily-share')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('daily-share-b')));
    await tester.pumpAndSettle();
    expect(lastShared, contains(joke.more));
    expect(lastShared, contains(DailyPicks(store).today('q').text));
    await tester.tap(find.byKey(const ValueKey('daily-up')));
    await tester.pumpAndSettle();
    expect(DailyPicks(store).ratings[joke.id], 1);
    // Swipe left: the quote.
    await tester.drag(card, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('QUOTE OF THE DAY'), findsOneWidget);
    final quote = DailyPicks(store).today('q');
    expect(find.text('“${quote.text}”'), findsOneWidget);
    // Thumbs down: swapped for another, never again.
    await tester.tap(find.byKey(const ValueKey('daily-down')));
    await tester.pumpAndSettle();
    expect(DailyPicks(store).ratings[quote.id], -1);
    expect(DailyPicks(store).today('q').id, isNot(quote.id));
    // Hold: favorites.
    await tester.longPress(card);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('fav-${joke.id}')), findsOneWidget);
    Navigator.of(tester.element(find.byKey(ValueKey('fav-${joke.id}')))).pop();
    await tester.pumpAndSettle();
    // Swipe back twice: the greeting again.
    await tester.drag(card, const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.drag(card, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Good morning'), findsOneWidget);
  });
}
