import 'dart:convert';

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/library.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/companion_sync.dart';
import 'package:calm_tasks/data/library_store.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/ai_key.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/stores_screen.dart';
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

void _fakeSeal() {
  AiKey.seal = (t) async => 'sealed:${base64Encode(utf8.encode(t))}';
  AiKey.unseal = (t) async => t.startsWith('sealed:')
      ? utf8.decode(base64Decode(t.substring(7)))
      : null;
}

Map<String, Object?> _report() => {
  'protocol': 1,
  'name': 'Desk PC',
  'games': [
    {'source': 'steam', 'id': '367520', 'title': 'Hollow Knight'},
    {
      'source': 'gog',
      'id': '1207658924',
      'title': 'Hollow Knight',
      'installed': false,
    },
    {'source': 'epic', 'id': 'ns:a', 'title': 'Hades', 'installed': false},
    {
      'source': 'playstation',
      'id': 'CUSA1',
      'title': 'Bloodborne™',
      'installed': false,
    },
    {'source': 'gog', 'id': 'x', 'title': '  '},
  ],
};

void main() {
  test('library: parsing, merging stores, importing to the backlog', () {
    final steam = parseSteamOwned({
      'response': {
        'game_count': 2,
        'games': [
          {'appid': 367520, 'name': 'Hollow Knight'},
          {'appid': 1145360, 'name': 'Hades'},
        ],
      },
    });
    expect(steam.first.art, contains('367520/library_600x900.jpg'));
    final xbox = parseXboxTitles({
      'titles': [
        {
          'titleId': '1',
          'name': 'Halo Infinite',
          'type': 'Game',
          'displayImage': 'http://store-images.example/halo.png',
        },
        {'titleId': '2', 'name': 'Netflix', 'type': 'App'},
      ],
    });
    expect(xbox.single.title, 'Halo Infinite');
    expect(xbox.single.art, startsWith('https://'));
    final fromPc = ownedFromReport(_report(), 'pc');
    expect(fromPc.length, 4);

    var all = mergeLibrary(const [], 'steam', steam);
    all = mergeLibrary(all, 'xbox', xbox);
    all = mergeLibrary(all, 'device:pc', fromPc);
    // Sending again replaces, never doubles.
    all = mergeLibrary(all, 'steam', steam);
    expect(all.length, 2 + 1 + 4);
    final rows = libraryRows(all);
    expect(rows.map((r) => r.title), [
      'Bloodborne™',
      'Hades',
      'Halo Infinite',
      'Hollow Knight',
    ]);
    final hk = rows.last;
    expect({for (final o in hk.owned) o.source}, {'steam', 'gog'});
    expect(hk.steamId, '367520');
    expect(normTitle('DOOM™ (2016)'), normTitle('Doom 2016'));

    const had = GamingData(
      games: [Game(id: 'g1', title: 'Hades', system: 'Epic')],
    );
    final (d, added) = importLibrary(had, rows, DateTime(2026, 12, 24));
    expect(added, 3);
    final hades = d.game('g1')!;
    expect(hades.stores, containsAll(['steam:1145360', 'epic:ns:a']));
    expect(hades.steamId, '1145360');
    expect(hades.art, contains('1145360'));
    final knight = d.games.firstWhere((g) => g.title == 'Hollow Knight');
    expect(knight.status, GameStatus.backlog);
    expect(knight.system, 'Steam');
    expect(knight.stores, {'steam:367520', 'gog:1207658924'});
    // Art and stores survive saving.
    final back = GamingData.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(back.game(knight.id)!.art, knight.art);
    expect(back.game(knight.id)!.stores, knight.stores);
    // Importing again adds nothing.
    expect(importLibrary(d, rows, DateTime(2026, 12, 25)).$2, 0);
  });

  test('transfers finish once the game is installed on that device', () {
    final t = settleTransfers(
      const [
        Transfer('a', 'Hollow Knight', 'Desk PC'),
        Transfer('b', 'Hades', 'Desk PC'),
        Transfer('c', 'Hollow Knight', 'Deck'),
      ],
      'desk pc',
      ['Hollow Knight'],
    );
    expect(t.map((x) => x.done), [true, false, false]);
  });

  test(
    'Steam and Xbox sync: keys sealed, sent only to their own host',
    () async {
      _fakeSeal();
      final s = await _store();
      final l = await s.addList('Gaming', kind: ListKind.project);
      final calls = <Uri>[];
      final heads = <Map<String, String>>[];
      LibraryStore.http =
          (
            method,
            uri, {
            headers = const {},
            body,
            timeout = const Duration(seconds: 1),
          }) async {
            calls.add(uri);
            heads.add(headers);
            if (uri.host == 'api.steampowered.com') {
              return (
                200,
                {
                  'response': {
                    'games': [
                      {'appid': 10, 'name': 'Counter-Strike'},
                    ],
                  },
                },
              );
            }
            if (uri.host == 'xbl.io') {
              return (
                200,
                {
                  'titles': [
                    {'titleId': '9', 'name': 'Forza Horizon 5', 'type': 'Game'},
                  ],
                },
              );
            }
            return (404, null);
          };
      expect(await LibraryStore.syncSteam(s, l.id), isNotNull);
      expect(calls, isEmpty);
      expect(await SealedKey.steam.save(s, 'short'), isFalse);
      expect(await SealedKey.steam.save(s, 'ABCDEF0123456789'), isTrue);
      expect(s.pref('key.steam'), isNot(contains('ABCDEF0123456789')));
      await s.setPref('gaming.steamid', '76561198000000000');
      expect(await LibraryStore.syncSteam(s, l.id), isNull);
      expect(calls.single.queryParameters['key'], 'ABCDEF0123456789');
      await SealedKey.xbox.save(s, 'xbl-key-0123456789');
      expect(await LibraryStore.syncXbox(s, l.id), isNull);
      expect(calls.last.host, 'xbl.io');
      expect(heads.last['X-Authorization'], 'xbl-key-0123456789');
      expect(calls.last.query, isEmpty);
      final owned = LibraryStore.owned(s, l.id);
      expect(owned.map((o) => o.title), ['Counter-Strike', 'Forza Horizon 5']);
      expect(LibraryStore.syncedAt(s, l.id, 'xbox'), isNotNull);

      // Box art: Steam's own for Steam games; SteamGridDB only with a key.
      expect(
        await LibraryStore.findArt(
          s,
          const Game(id: 'a', title: 'CS', steamId: '10'),
        ),
        contains('/10/'),
      );
      expect(
        await LibraryStore.findArt(s, const Game(id: 'b', title: 'Halo')),
        '',
      );
      LibraryStore.http =
          (
            method,
            uri, {
            headers = const {},
            body,
            timeout = const Duration(seconds: 1),
          }) async {
            expect(headers['Authorization'], 'Bearer grid-key-0123456789');
            if (uri.path.contains('autocomplete')) {
              return (
                200,
                {
                  'data': [
                    {'id': 77},
                  ],
                },
              );
            }
            return (
              200,
              {
                'data': [
                  {'url': 'https://cdn2.steamgriddb.com/grid/halo.png'},
                ],
              },
            );
          };
      await SealedKey.art.save(s, 'grid-key-0123456789');
      expect(
        await LibraryStore.findArt(s, const Game(id: 'b', title: 'Halo')),
        'https://cdn2.steamgriddb.com/grid/halo.png',
      );
    },
  );

  test('companion report: library, transfers and quiet auto refresh', () async {
    final s = await _store();
    final l = await s.addList('Gaming', kind: ListKind.project);
    final link = CompanionLink('192.168.1.5', 47823, 'tok');
    await saveGaming(
      s,
      l.id,
      GamingData(
        devices: [Device(id: 'pc', name: 'Desk PC', companion: link)],
        transfers: const [Transfer('t', 'Hollow Knight', 'Desk PC')],
      ),
    );
    var asked = 0;
    fetchReport = (_) async {
      asked++;
      return _report();
    };
    Future<int> run() => autoRefreshCompanions(
      s,
      l.id,
      () => gamingOf(s, l.id),
      (d) => saveGaming(s, l.id, d),
    );
    expect(await run(), 1);
    final d = gamingOf(s, l.id);
    expect(d.transfers.single.done, isTrue);
    expect(d.device('pc')!.companion!.lastSeen, isNotNull);
    expect(LibraryStore.owned(s, l.id).length, 4);
    // Heard from just now: no second ask within 30 minutes.
    expect(await run(), 0);
    expect(asked, 1);
  });

  testWidgets('Stores screen: library list, add to backlog', (tester) async {
    final s = await _store();
    final l = await s.addList('Gaming', kind: ListKind.project);
    await LibraryStore.fromReport(s, l.id, 'pc', _report());
    await saveGaming(
      s,
      l.id,
      const GamingData(
        games: [Game(id: 'g1', title: 'Hades')],
      ),
    );
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(home: StoresScreen(listId: l.id)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('store-steam')), findsOneWidget);
    expect(find.byKey(const ValueKey('store-xbox')), findsOneWidget);
    expect(find.text('Your library · 3'), findsOneWidget);
    expect(find.text('Add 2 to backlog'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stores-import')));
    await tester.pumpAndSettle();
    expect(find.text('Added 2 to your backlog'), findsOneWidget);
    final games = gamingOf(s, l.id).games;
    expect(games.length, 3);
    expect(find.text('All in'), findsOneWidget);
  });
}
