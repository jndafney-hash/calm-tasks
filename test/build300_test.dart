import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/wishlist.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/wishlist_store.dart';
import 'package:calm_tasks/ui/projects/wishlist_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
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

WishItem _deal(String id, String title, double price, double retail) =>
    WishItem(
      id: id,
      title: title,
      checked: DateTime(2026, 12, 24, 8),
      deals: [Deal(store: 'GOG', price: price, retail: retail, dealId: id)],
    );

void main() {
  test('store links from each store', () {
    final st = parseStoreLink(
      'Look: https://store.steampowered.com/app/1145350/Hades_II/',
    )!;
    expect(st.platform, 'steam');
    expect(st.steamAppId, '1145350');
    expect(st.title, 'Hades II');
    expect(
      parseStoreLink('https://www.gog.com/en/game/cyberpunk_2077')!.platform,
      'gog',
    );
    expect(
      parseStoreLink('https://store.epicgames.com/en-US/p/alan-wake-2')!
          .platform,
      'epic',
    );
    expect(parseStoreLink('no link here'), isNull);
  });

  test('release dates: exact and rough', () {
    final a = parseRelease('Mar 5, 2027')!;
    expect(a.exact, isTrue);
    expect(a.day, DateTime(2027, 3, 5));
    final q = parseRelease('Q2 2027')!;
    expect(q.exact, isFalse);
    expect(parseRelease('Coming soon'), isNull);
  });

  test('top deals: best first, nothing that is not on sale', () {
    final items = [
      _deal('a', 'Small', 9, 10),
      _deal('b', 'Big', 5, 20),
      _deal('c', 'Full price', 30, 30),
    ];
    final top = topDeals(items, n: 5);
    expect(top.map((i) => i.id), ['b', 'a']);
  });

  Future<(TaskStore, int)> pump(
    WidgetTester tester, {
    double width = 400,
  }) async {
    final s = await _store();
    final l = await s.addList('Gaming', kind: ListKind.project);
    WishlistStore.http = (
      method,
      uri, {
      headers = const {},
      body,
      timeout = const Duration(seconds: 1),
    }) async => (404, null);
    await WishlistStore.save(s, l.id, [
      for (var k = 0; k < 7; k++) _deal('d$k', 'Deal $k', 10.0 + k, 40),
      WishItem(
        id: 'r1',
        title: 'Starfall',
        release: 'Dec 26, 2026',
        releaseDay: DateTime(2026, 12, 26),
        checked: DateTime(2026, 12, 24, 8),
      ),
    ]);
    tester.view.physicalSize = Size(width * 2, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: WishlistCard(listId: l.id)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (s, l.id);
  }

  testWidgets('card: top 5 deals and a 3-day strip on a phone', (t) async {
    await pump(t);
    expect(find.byKey(const ValueKey('wish-d0')), findsOneWidget);
    expect(find.byKey(const ValueKey('wish-d5')), findsNothing);
    expect(find.byKey(const ValueKey('release-days-3')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('release-day-2026-12-26')),
      findsOneWidget,
    );
    expect(find.text('Starfall'), findsWidgets);
  });

  testWidgets('card: a week across when unfolded', (t) async {
    await pump(t, width: 800);
    expect(find.byKey(const ValueKey('release-days-7')), findsOneWidget);
  });

  testWidgets('open the wishlist page from the card', (t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('wish-open')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('wishlist-page')), findsOneWidget);
    expect(find.byKey(const ValueKey('wish-d6')), findsOneWidget);
  });

  testWidgets('release day sends the game to Calendar', (t) async {
    final (s, _) = await pump(t);
    await t.tap(find.byKey(const ValueKey('release-day-2026-12-26')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('release-cal-r1')));
    await t.pumpAndSettle();
    final task = s.index.tasks
        .where((x) => x.title.contains('Starfall'))
        .single;
    expect(task.due, DateTime(2026, 12, 26));
  });

  testWidgets('add a game by pasting a store link', (t) async {
    final (s, id) = await pump(t);
    await t.tap(find.byKey(const ValueKey('wish-menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Add a game (link or name)'));
    await t.pumpAndSettle();
    await t.enterText(
      find.byKey(const ValueKey('wish-search')),
      'https://store.steampowered.com/app/1145350/Hades_II/',
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('wish-add-link')));
    // Prices are checked after adding (a spinner shows meanwhile).
    for (var k = 0; k < 10; k++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(
      WishlistStore.items(s, id).where((i) => i.steamAppId == '1145350'),
      hasLength(1),
    );
  });
}
