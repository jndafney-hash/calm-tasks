import 'dart:convert';

import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/clay_ai.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/hint_store.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/ai_key.dart';
import 'package:calm_tasks/ui/projects/clay_board.dart';
import 'package:calm_tasks/ui/projects/clay_drawing.dart';
import 'package:calm_tasks/ui/projects/clay_piece_parts.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _red = 'Sculpey|Premo|Cadmium Red Hue';
const _key = 'sk-ant-test-0123456789abcdef';

ClayStock _stock(String key, int color, int count) {
  final p = key.split('|');
  return ClayStock(
    brand: p[0],
    line: p[1],
    name: p[2],
    color: color,
    count: count,
  );
}

ClayData _data() => ClayData(
  library: [
    _stock(_red, 0xFFD8262C, 2),
    _stock('Sculpey|Premo|White', 0xFFF4F1EA, 3),
    _stock('Sculpey|Premo|Green', 0xFF2E8B3A, 1),
  ],
  pieces: [
    withTemplate(
      const ClayPiece(
        id: 'bob',
        name: 'Bob the tomato',
        emoji: '🍅',
        basedOn: 'Bob the tomato',
        steps: [
          ClayStep('Roll the head ball', done: true, photos: ['/p/1.jpg']),
          ClayStep('Bake'),
        ],
      ),
      PieceKind.head,
    ),
  ],
);

Map<String, Object?> _shape(String kind, String color, double x, double y) => {
  'kind': kind,
  'color': color,
  'x': x,
  'y': y,
  'w': 0.3,
  'h': 0.3,
  'rot': 0,
};

Map<String, Object?> _planJson() => {
  'name': 'Bob',
  'blurb': 'Start with a smooth red ball, then add the face.',
  'parts': [
    {
      'name': 'Head',
      'count': 1,
      'shape': 'ball',
      'size': '¾ in',
      'color': '#D9282E',
      'shapes': [_shape('ball', '#D9282E', 0.5, 0.5)],
    },
    {
      'name': 'Leaves',
      'count': 5,
      'shape': 'teardrop',
      'size': '¼ in',
      'color': '#2F8A3B',
      'shapes': [_shape('teardrop', '#2F8A3B', 0.3, 0.5)],
    },
  ],
  'steps': [
    {
      'text': 'Roll the head ball',
      'tip': 'Warm the clay first.',
      'roll': [0],
      'after': [_shape('ball', '#D9282E', 0.5, 0.55)],
    },
    {
      'text': 'Add the leaves',
      'tip': 'Press each leaf from the tip.',
      'roll': [1, 7],
      'after': [
        _shape('ball', '#D9282E', 0.5, 0.55),
        _shape('teardrop', '#2F8A3B', 0.5, 0.2),
        {'kind': 'star', 'color': '#2F8A3B', 'x': 9, 'y': -2},
      ],
    },
  ],
  'tools': [
    {'name': 'Ball stylus', 'use': 'eye sockets', 'nice': false},
  ],
  'techniques': [
    {'name': 'Skin texture', 'how': 'dab with a toothbrush'},
  ],
  'finished': [_shape('ball', '#D9282E', 0.5, 0.5)],
};

Map<String, Object?> _reply(String text) => {
  'stop_reason': 'end_turn',
  'content': [
    {'type': 'text', 'text': text},
  ],
};

void _fakeSeal() {
  AiKey.seal = (t) async => 'sealed:${base64Encode(utf8.encode(t))}';
  AiKey.unseal = (t) async => t.startsWith('sealed:')
      ? utf8.decode(base64Decode(t.substring(7)))
      : null;
}

Future<(TaskStore, int)> _setup(WidgetTester tester) async {
  final store = TaskStore(
    MemoryTaskRepository(),
    clock: () => DateTime(2026, 12, 25, 9),
  );
  await tester.runAsync(() => store.load(seed: false));
  final l = (await tester.runAsync(
    () => store.addList('Polymer clay', kind: ListKind.project),
  ))!;
  await tester.runAsync(() => saveClay(store, l.id, _data()));
  return (store, l.id);
}

Widget _app(TaskStore store, Widget child) => StoreScope(
  store: store,
  child: MaterialApp(home: child),
);

void main() {
  test('shapes: json, plan shapes kept inside the square, hex colors', () {
    const s = ClayShape('teardrop', color: 0xFF2F8A3B, x: 0.25, rot: 30);
    final back = ClayShape.fromJson(s.toJson())!;
    expect(back.kind, 'teardrop');
    expect(back.x, 0.25);
    expect(back.rot, 30);
    final odd = ClayShape.fromPlan({
      'kind': 'star',
      'color': '#2F8A3B',
      'x': 9,
      'y': -2,
    })!;
    expect(odd.kind, 'ball');
    expect((odd.x, odd.y), (1.0, 0.0));
    expect(ClayShape.fromPlan({'kind': 'ball', 'color': 'red'}), isNull);
    expect(hexColor('#d8262c'), 0xFFD8262C);
    expect(hexOf(0xFFD8262C), '#D8262C');
    expect(looseShapes('thick oval', 0xFF000000, 2).map((x) => x.kind), [
      'oval',
      'oval',
    ]);
  });

  test('a plan: parsed, matched to your stash, photos and ticks kept', () {
    final plan = parseClayPlan(_reply(jsonEncode(_planJson())))!;
    expect(plan.parts.map((p) => p.name), ['Head', 'Leaves']);
    // Part 7 doesn't exist: dropped from the roll list.
    expect(plan.steps[1].roll, [1]);
    expect(plan.steps[1].after.length, 3);
    final d = _data();
    final p = applyPlan(d.pieces.single, plan, d, DateTime(2026, 12, 25));
    expect(p.planned, isTrue);
    expect(p.blurb, startsWith('Start with'));
    // The near red is your Premo red; the drawing uses its color.
    expect(p.parts.first.color, _red);
    expect(p.parts.first.drawing.single.color, 0xFFD8262C);
    expect(p.parts[1].color, 'Sculpey|Premo|Green');
    expect(p.steps.first.done, isTrue);
    expect(p.steps.first.photos, ['/p/1.jpg']);
    expect(p.steps.first.tip, 'Warm the clay first.');
    expect(p.techniques.single.name, 'Skin texture');
    expect(p.colors, contains(_red));
    expect(p.log.last.text, '✨ Planned with Claude');
    // Round trip.
    final back = ClayPiece.fromJson(p.toJson())!;
    expect(back.steps[1].roll, [1]);
    expect(back.steps[1].after.length, 3);
    expect(back.parts.first.drawing.length, 1);
    expect(back.finishedLook.length, 1);
    expect(back.techniques.single.how, 'dab with a toothbrush');
    // Cut off or not JSON: nothing.
    expect(parseClayPlan({'stop_reason': 'max_tokens'}), isNull);
    expect(parseClayPlan(_reply('hi')), isNull);
  });

  test('requests: what is sent, and found links are https only', () {
    final p = _data().pieces.single;
    final r = clayPlanRequest(
      p,
      images: const [('image/jpeg', 'AAAA')],
      stash: const ['Cadmium Red Hue #D8262C'],
    );
    expect(r['model'], clayModel);
    expect(r['fallbacks'], 'default');
    final content = (r['messages'] as List).single['content'] as List;
    expect(content.first['type'], 'image');
    expect(content.last['text'], contains('Based on: Bob the tomato'));
    expect(content.last['text'], contains('Cadmium Red Hue'));
    final f = clayFindRequest(p, const ['front', 'side']);
    expect((f['tools'] as List).single['type'], 'web_search_20260318');
    expect(jsonEncode(f), isNot(contains('/p/1.jpg')));
    final found = parseClayFind(
      _reply(
        'Here: {"angles":[{"angle":"front","links":['
        '{"title":"Bob","url":"https://example.org/bob"},'
        '{"title":"x","url":"http://example.org/plain"},'
        '{"title":"y","url":"javascript:alert(1)"}]},'
        '{"angle":"moon","links":[{"title":"z","url":"https://a.b/c"}]}]}',
      ),
      const ['front', 'side'],
    );
    expect(found.keys, ['front']);
    expect(found['front']!.single.url, 'https://example.org/bob');
    expect(safeLink('', 'https://user:pw@a.b/'), isNull);
  });

  testWidgets('parts tab: basics, + step, drawings on each part', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      _app(store, ClayPiecePage(listId: id, pieceId: 'bob', tab: 2)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(const ValueKey('clay-plan-card')), findsOneWidget);
    expect(find.text('✨ Plan it with Claude'), findsOneWidget);
    expect(find.text('// HEAD PIECE BASICS'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('clay-part-drawing-Head')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('clay-tech-step-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('clay-tech-step-0')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final steps = clayOf(store, id).pieces.single.steps.map((s) => s.text);
    expect(steps, contains('Eye sockets'));
    // Before the bake.
    expect(
      steps.toList().indexOf('Eye sockets'),
      lessThan(steps.toList().indexOf('Bake')),
    );
    expect(find.byKey(const ValueKey('clay-tech-added-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('✨ plan it: sent with your key, then steps show the shapes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldHttp = HintStore.http, oldSeal = AiKey.seal;
    final oldUnseal = AiKey.unseal, oldShrink = HintStore.shrink;
    addTearDown(() {
      HintStore.http = oldHttp;
      AiKey.seal = oldSeal;
      AiKey.unseal = oldUnseal;
      HintStore.shrink = oldShrink;
    });
    _fakeSeal();
    HintStore.shrink = (_) async => null;
    final (store, id) = await _setup(tester);
    await tester.runAsync(() => AiKey.save(store, _key));
    late Map<String, String> sentHeaders;
    late Uri sentTo;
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
          return (200, _reply(jsonEncode(_planJson())));
        };
    await tester.pumpWidget(
      _app(store, ClayPiecePage(listId: id, pieceId: 'bob', tab: 2)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byKey(const ValueKey('clay-plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-plan-ok')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(sentTo.host, 'api.anthropic.com');
    expect(sentHeaders['x-api-key'], _key);
    final bob = clayOf(store, id).pieces.single;
    expect(bob.planned, isTrue);
    expect(find.text('↻ Plan again'), findsOneWidget);
    expect(find.text('// ✨ TECHNIQUES TO TRY'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-plan-finished')), findsOneWidget);
    // Steps tab: the current step (the leaves) with roll, before → after
    // and the tip; the build-up strip.
    await tester.tap(find.byKey(const ValueKey('clay-tab-steps')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Add the leaves'), findsWidgets);
    expect(find.byKey(const ValueKey('clay-step-roll')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-step-after')), findsOneWidget);
    expect(find.text('// ✨ BEFORE → AFTER'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-step-tip')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-buildup')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('✨ find pictures: links per angle; a piece from a picture', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final oldHttp = HintStore.http, oldSeal = AiKey.seal;
    final oldUnseal = AiKey.unseal, oldPick = ClayPhotos.pick;
    addTearDown(() {
      HintStore.http = oldHttp;
      AiKey.seal = oldSeal;
      AiKey.unseal = oldUnseal;
      ClayPhotos.pick = oldPick;
    });
    _fakeSeal();
    final (store, id) = await _setup(tester);
    await tester.runAsync(() => AiKey.save(store, _key));
    late Map<String, Object?> sent;
    HintStore.http =
        (
          method,
          uri, {
          headers = const {},
          body,
          timeout = const Duration(seconds: 1),
        }) async {
          sent = jsonDecode(body!) as Map<String, Object?>;
          return (
            200,
            _reply(
              '{"angles":[{"angle":"side","links":[{"title":"Bob side",'
              '"url":"https://example.org/side"}]}]}',
            ),
          );
        };
    await tester.pumpWidget(
      _app(store, ClayPiecePage(listId: id, pieceId: 'bob', tab: 1)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.ensureVisible(find.byKey(const ValueKey('clay-inspo-find')));
    await tester.tap(find.byKey(const ValueKey('clay-inspo-find')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent['tools'], isNotEmpty);
    expect(
      clayOf(store, id).pieces.single.found['side']!.single.title,
      'Bob side',
    );
    expect(find.byKey(const ValueKey('clay-found-side-0')), findsOneWidget);
    expect(find.text('// ✨ FOUND PICTURES'), findsOneWidget);

    // A new piece from a picture: front inspo, opens on its parts tab.
    await AiKey.clear(store);
    ClayPhotos.pick = (_, {paste = false}) async => '/nope/frog.jpg';
    await tester.pumpWidget(
      _app(
        store,
        Scaffold(
          body: SingleChildScrollView(child: ClayPanel(listId: id)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byKey(const ValueKey('clay-add-pic')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('clay-ask')), 'Frog');
    await tester.tap(find.byKey(const ValueKey('clay-ask-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-kind-full')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    final frog = clayOf(store, id).pieces.last;
    expect(frog.name, 'Frog');
    expect(frog.kind, PieceKind.full);
    expect(frog.inspo['front'], '/nope/frog.jpg');
    expect(frog.basedOn, 'Frog');
    expect(find.byKey(const ValueKey('clay-plan-card')), findsOneWidget);
    // No key: it didn't start planning.
    expect(find.byKey(const ValueKey('clay-plan-busy')), findsNothing);
  });

  testWidgets('speed: 20 drawings of 14 shapes', (tester) async {
    final shapes = [
      for (var i = 0; i < 14; i++)
        ClayShape(
          clayShapeKinds[i % clayShapeKinds.length],
          color: 0xFF000000 | (i * 0x111111),
          x: (i % 4) / 4 + 0.1,
          y: (i ~/ 4) / 4 + 0.1,
          rot: i * 10.0,
        ),
    ];
    final sw = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        home: Wrap(
          children: [
            for (var i = 0; i < 20; i++) ClayDrawing(shapes: shapes, size: 84),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    sw.stop();
    // ignore: avoid_print
    print('clay drawings x20: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(3000));
    expect(tester.takeException(), isNull);
  });
}
