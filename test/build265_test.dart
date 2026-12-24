import 'dart:convert';

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/hint_chat.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/wishlist.dart';
import 'package:calm_tasks/data/hint_store.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/data/wishlist_store.dart';
import 'package:calm_tasks/platform/ai_key.dart';
import 'package:calm_tasks/ui/projects/gaming_game_page.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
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

const _key = 'sk-ant-api03-test-key-0123456789abcdef';

void _fakeSeal() {
  // Stands in for the Android Keystore: reversible, but never the plain key.
  AiKey.seal = (t) async => 'sealed:${base64Encode(utf8.encode(t))}';
  AiKey.unseal = (t) async => t.startsWith('sealed:')
      ? utf8.decode(base64Decode(t.substring(7)))
      : null;
}

const _hollow = Game(
  id: 'hk',
  title: 'Hollow Knight',
  system: 'Steam',
  progress: 40,
  leftOff: 'City of Tears, before the Soul Master',
  tips: ['Dash through the orbs'],
);

Map<String, Object?> _answer(String text, {String stop = 'end_turn'}) => {
  'id': 'msg_1',
  'type': 'message',
  'role': 'assistant',
  'model': hintModel,
  'content': [
    {'type': 'thinking', 'thinking': '', 'signature': 'sig'},
    {'type': 'text', 'text': text},
  ],
  'stop_reason': stop,
};

void main() {
  test('hint request: model, fallbacks, game context, pictures, replay', () {
    final turns = [
      const HintTurn(user: true, text: 'Where now?', images: ['/a.jpg']),
      HintTurn(
        user: false,
        text: 'Go left.',
        raw: (_answer('Go left.')['content'] as List).cast<Object?>(),
      ),
      const HintTurn(user: true, text: 'And then?'),
    ];
    final r = hintRequest(_hollow, turns, images: {'/a.jpg': 'QUJD'});
    expect(r['model'], 'claude-opus-5-6');
    expect(r['fallbacks'], 'default');
    expect(r['thinking'], {'type': 'adaptive'});
    expect(r.containsKey('temperature'), isFalse);
    final sys = r['system']! as String;
    expect(sys, contains('Hollow Knight'));
    expect(sys, contains('City of Tears'));
    expect(sys, contains('No spoilers'));
    expect(sys, contains('Dash through the orbs'));
    final m = r['messages']! as List;
    expect(m.length, 3);
    final first = (m[0] as Map)['content'] as List;
    expect((first[0] as Map)['type'], 'image');
    expect(((first[0] as Map)['source'] as Map)['data'], 'QUJD');
    // Claude's turn goes back exactly as it came, thinking block included.
    expect(((m[1] as Map)['content'] as List).first, {
      'type': 'thinking',
      'thinking': '',
      'signature': 'sig',
    });
    expect(hintSystem(_hollow, spoilers: true), contains('Spoilers are fine'));
    // A missing picture is left out, the question still goes.
    final r2 = hintRequest(_hollow, [turns.first]);
    expect(
      (((r2['messages']! as List).first as Map)['content'] as List).length,
      1,
    );
  });

  test('hint replies: answer, refusal, bad key, busy, out of credit', () {
    final now = DateTime(2026, 12, 24);
    final ok = parseHintReply(200, _answer('Try the left door.'), now);
    expect((ok as HintAnswer).turn.text, 'Try the left door.');
    expect(ok.turn.raw!.length, 2);
    expect(
      parseHintReply(200, _answer('x', stop: 'refusal'), now),
      isA<HintProblem>(),
    );
    expect((parseHintReply(401, null, now) as HintProblem).badKey, isTrue);
    expect(
      (parseHintReply(429, null, now) as HintProblem).message,
      contains('minute'),
    );
    expect(
      (parseHintReply(529, null, now) as HintProblem).message,
      contains('busy'),
    );
    expect(
      (parseHintReply(400, {
        'error': {'message': 'Your credit balance is too low'},
      }, now) as HintProblem).message,
      contains('credit'),
    );
    final long = [
      for (var i = 0; i < 40; i++) HintTurn(user: i.isEven, text: '$i'),
    ];
    final t = trimHints(long);
    expect(t.first.user, isTrue);
    expect(t.length, lessThanOrEqualTo(30));
  });

  test('API key: only saved encrypted; sent only to Anthropic', () async {
    _fakeSeal();
    final s = await _store();
    expect(await AiKey.save(s, 'not a key'), isFalse);
    expect(AiKey.has(s), isFalse);
    expect(await AiKey.save(s, _key), isTrue);
    expect(s.pref(AiKey.pref), isNot(contains(_key)));
    expect(await AiKey.read(s), _key);
    expect(AiKey.masked(_key), 'sk-ant-…cdef');
    // A phone that can't encrypt saves nothing.
    AiKey.seal = (_) async => null;
    final s2 = await _store();
    expect(await AiKey.save(s2, _key), isFalse);
    expect(AiKey.has(s2), isFalse);
    _fakeSeal();

    late Uri sentTo;
    late Map<String, String> sentHeaders;
    late Map<String, Object?> sentBody;
    HintStore.http =
        (
          method,
          uri, {
          headers = const {},
          body,
          timeout = const Duration(seconds: 1),
        }) async {
          sentTo = uri;
          sentHeaders = headers;
          sentBody = jsonDecode(body!) as Map<String, Object?>;
          return (200, _answer('Look up.'));
        };
    final r = await HintStore.ask(s, _hollow, const [
      HintTurn(user: true, text: 'Help'),
    ]);
    expect((r as HintAnswer).turn.text, 'Look up.');
    expect(sentTo.host, 'api.anthropic.com');
    expect(sentHeaders['x-api-key'], _key);
    expect(sentHeaders['anthropic-version'], '2026-10-21');
    expect(sentHeaders['anthropic-beta'], 'server-side-fallback-2026-07-01');
    expect(sentBody['model'], hintModel);
    // No key: nothing is sent.
    await AiKey.clear(s);
    var called = false;
    HintStore.http =
        (
          method,
          uri, {
          headers = const {},
          body,
          timeout = const Duration(seconds: 1),
        }) async {
          called = true;
          return (200, null);
        };
    final none = await HintStore.ask(s, _hollow, const [
      HintTurn(user: true, text: 'Help'),
    ]);
    expect((none as HintProblem).badKey, isTrue);
    expect(called, isFalse);
  });

  testWidgets('game page ✨: key setup, quick ask, answer, save as tip', (
    tester,
  ) async {
    _fakeSeal();
    final s = await _store();
    final l = await s.addList('Gaming', kind: ListKind.project);
    await saveGaming(s, l.id, const GamingData(games: [_hollow]));
    var asks = 0;
    HintStore.http =
        (
          method,
          uri, {
          headers = const {},
          body,
          timeout = const Duration(seconds: 1),
        }) async {
          asks++;
          return (200, _answer('Hit the Soul Master after he teleports.'));
        };
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          home: GamePage(listId: l.id, gameId: 'hk'),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('game-ask')), findsOneWidget);
    // Quick ask without a key: the key setup shows, nothing is sent.
    await tester.tap(find.byKey(const ValueKey('game-ask-Boss strategy')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hint-key-field')), findsOneWidget);
    expect(asks, 0);
    await tester.enterText(find.byKey(const ValueKey('hint-key-field')), _key);
    await tester.tap(find.byKey(const ValueKey('hint-key-save')));
    await tester.pumpAndSettle();
    expect(AiKey.has(s), isTrue);
    // Now ask.
    await tester.tap(find.byKey(const ValueKey('hint-quick-Small hint')));
    await tester.pumpAndSettle();
    expect(asks, 1);
    expect(
      find.text('Hit the Soul Master after he teleports.'),
      findsOneWidget,
    );
    expect(HintStore.turns(s, l.id, 'hk').length, 2);
    // Save the answer as a tip.
    await tester.tap(find.byIcon(Icons.bookmark_add_outlined));
    await tester.pumpAndSettle();
    expect(
      gamingOf(s, l.id).game('hk')!.tips,
      contains('Hit the Soul Master after he teleports.'),
    );
    // Clear the chat from settings.
    await tester.tap(find.byKey(const ValueKey('hint-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('hint-clear')));
    await tester.pumpAndSettle();
    expect(HintStore.turns(s, l.id, 'hk'), isEmpty);
  });

  test(
    'wishlist: CheapShark parsing, best deal, alerts, Steam import',
    () async {
      final stores = parseStores([
        {'storeID': '1', 'storeName': 'Steam', 'isActive': 1},
        {'storeID': '7', 'storeName': 'GOG', 'isActive': 1},
        {'storeID': '99', 'storeName': 'Gone', 'isActive': 0},
      ]);
      expect(stores, {'1': 'Steam', '7': 'GOG'});
      final found = parseGameSearch([
        {
          'gameID': '612',
          'steamAppID': '367520',
          'cheapest': '7.49',
          'external': 'Hollow Knight',
        },
      ]);
      expect(found.single.title, 'Hollow Knight');
      expect(found.single.cheapest, 7.49);
      final deals = parseGameDeals({
        'info': {'title': 'Hollow Knight', 'steamAppID': '367520'},
        'cheapestPriceEver': {'price': '5.99', 'date': 1700000000},
        'deals': [
          {
            'storeID': '1',
            'dealID': 'a',
            'price': '14.99',
            'retailPrice': '14.99',
          },
          {
            'storeID': '7',
            'dealID': 'b',
            'price': '7.49',
            'retailPrice': '14.99',
          },
          {
            'storeID': '7',
            'dealID': 'c',
            'price': '9.99',
            'retailPrice': '14.99',
          },
        ],
      }, stores);
      expect(deals.deals.map((d) => d.store), ['GOG', 'Steam']);
      expect(deals.deals.first.price, 7.49);
      expect(deals.deals.first.savings, 50);
      expect(deals.deals.first.link, contains('dealID=b'));
      expect(deals.lowest, 5.99);
      expect(
        parseSteamWishlist({
          'response': {
            'items': [
              {'appid': 20, 'priority': 2},
              {'appid': 10, 'priority': 1},
            ],
          },
        }),
        ['10', '20'],
      );
      expect(
        steamId64('https://steamcommunity.com/profiles/76561198000000001/'),
        '76561198000000001',
      );
      expect(steamId64('steamcommunity.com/id/someone'), isNull);
      // Alerts: on sale with no price set; under your price; once per drop.
      var w = WishItem(id: '1', title: 'HK', deals: deals.deals);
      expect(w.alert, isTrue);
      expect(w.copyWith(notified: 7.49).alert, isFalse);
      expect(w.copyWith(notified: 9.99).alert, isTrue);
      w = w.copyWith(target: 5);
      expect(w.alert, isFalse);
      expect(WishItem.fromJson(w.toJson())!.deals.length, 2);

      // Refresh + Steam import against a fake network.
      final s = await _store();
      WishlistStore.http =
          (
            method,
            uri, {
            headers = const {},
            body,
            timeout = const Duration(seconds: 1),
          }) async {
            if (uri.host == 'api.steampowered.com') {
              return (
                200,
                {
                  'response': {
                    'items': [
                      {'appid': 367520, 'priority': 1},
                    ],
                  },
                },
              );
            }
            if (uri.path.endsWith('/stores')) {
              return (
                200,
                [
                  {'storeID': '1', 'storeName': 'Steam', 'isActive': 1},
                ],
              );
            }
            final q = uri.queryParameters;
            if (q['steamAppID'] == '367520') {
              return (
                200,
                [
                  {
                    'gameID': '612',
                    'steamAppID': '367520',
                    'cheapest': '7.49',
                    'external': 'Hollow Knight',
                  },
                ],
              );
            }
            if (q['id'] == '612') {
              return (
                200,
                {
                  'info': {'title': 'Hollow Knight', 'steamAppID': '367520'},
                  'cheapestPriceEver': {'price': '5.99'},
                  'deals': [
                    {
                      'storeID': '1',
                      'dealID': 'a',
                      'price': '7.49',
                      'retailPrice': '14.99',
                    },
                  ],
                },
              );
            }
            return (404, null);
          };
      expect(await WishlistStore.importSteam(s, 3, '76561198000000001'), 1);
      expect(await WishlistStore.importSteam(s, 3, '76561198000000001'), 0);
      final drops = await WishlistStore.refresh(s, 3);
      expect(drops, 1);
      final i = WishlistStore.items(s, 3).single;
      expect(i.title, 'Hollow Knight');
      expect(i.best!.price, 7.49);
      expect(i.notified, 7.49);
      // Checked a moment ago: not again until 6 hours pass.
      expect(await WishlistStore.refresh(s, 3), 0);
      // Forced, same price: no second notification.
      expect(await WishlistStore.refresh(s, 3, force: true), 0);
    },
  );

  testWidgets('wishlist card: rows, the deal sheet, bought it → backlog', (
    tester,
  ) async {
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
      WishItem(
        id: 'w1',
        title: 'Hades II',
        dealsId: '5',
        target: 20,
        lowest: 18,
        checked: DateTime(2026, 12, 24, 8),
        deals: const [
          Deal(store: 'GOG', price: 19.99, retail: 29.99, dealId: 'x'),
          Deal(store: 'Steam', price: 29.99, retail: 29.99),
        ],
      ),
    ]);
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          home: Scaffold(body: WishlistCard(listId: l.id)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('wish-w1')), findsOneWidget);
    expect(find.text('\$19.99'), findsOneWidget);
    expect(find.text('-33%'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wish-w1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('wish-deal-GOG')), findsOneWidget);
    expect(find.byKey(const ValueKey('wish-deal-Steam')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wish-bought')));
    await tester.pumpAndSettle();
    expect(WishlistStore.items(s, l.id), isEmpty);
    final g = gamingOf(s, l.id).games.single;
    expect(g.title, 'Hades II');
    expect(g.status, GameStatus.backlog);
    expect(g.system, 'GOG');
  });
}
