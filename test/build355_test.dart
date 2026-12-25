import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/shopping_list.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/clay_board.dart';
import 'package:calm_tasks/ui/projects/clay_piece_parts.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _umber = 'Sculpey|Premo|Burnt Umber';
const _ultra = 'Sculpey|Premo|Ultramarine Blue Hue';
const _black = 'Sculpey|Premo|Black';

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
    _stock(_umber, 0xFF5C3A25, 3),
    _stock(_ultra, 0xFF283C9A, 1),
    _stock('Sculpey|Premo|Cadmium Red Hue', 0xFFD8262C, 2),
    _stock('Fimo|Fimo Soft|Sunflower', 0xFFF5C518, 2),
  ],
  pieces: [
    ClayPiece(
      id: 'bob',
      name: 'Bob the tomato',
      emoji: '🍅',
      kind: PieceKind.head,
      basedOn: 'Bob the tomato',
      steps: const [ClayStep('Roll the head ball'), ClayStep('Add the eyes')],
      parts: const [
        ClayPart('Head', shape: 'ball', color: 'Sculpey|Premo|Cadmium Red Hue'),
        ClayPart('Pupils', count: 2, shape: 'ball', color: _black),
      ],
      tools: const [
        ClayTool('Ball stylus', use: 'eye sockets'),
        ClayTool('Needle tool', use: 'fine lines'),
        ClayTool('Gloss glaze', nice: true),
      ],
    ),
  ],
  tools: const {'Ball stylus'},
);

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
  test('kinds, templates, step photos and the piece picture', () {
    final p = withTemplate(
      const ClayPiece(id: 'a', name: 'Bob'),
      PieceKind.head,
    );
    expect(p.kind, PieceKind.head);
    expect(p.steps.first.text, 'Condition the clay');
    expect(p.parts.map((x) => x.name), contains('Eyes'));
    expect(p.tools.map((x) => x.name), contains('Ball stylus'));
    // No photos yet: the inspo front, else nothing.
    expect(p.picture, isNull);
    final withInspo = p.copyWith(inspo: {'side': '/s.jpg', 'front': '/f.jpg'});
    expect(withInspo.picture, '/f.jpg');
    // The newest step photo wins.
    var d = ClayData(pieces: [withInspo]);
    d = addStepPhoto(d, 'a', 0, '/1.jpg', DateTime(2026, 12, 25), next: true);
    d = addStepPhoto(d, 'a', 1, '/2.jpg', DateTime(2026, 12, 25));
    final q = d.pieces.single;
    expect(q.picture, '/2.jpg');
    expect(q.steps.first.done, isTrue);
    expect(q.currentStep, 1);
    expect(q.log.last.photo, '/2.jpg');
    // Round trip keeps it all; old pieces read fine.
    final back = ClayPiece.fromJson(q.toJson())!;
    expect(back.kind, PieceKind.head);
    expect(back.steps[1].photos, ['/2.jpg']);
    expect(back.inspo['front'], '/f.jpg');
    expect(back.parts.length, q.parts.length);
    expect(back.tools.first.name, 'Ball stylus');
    expect(ClayPiece.fromJson({'id': 'x', 'n': 'Old'})!.kind, PieceKind.other);
    final dd = ClayData.fromJson(_data().toJson());
    expect(dd.tools, {'Ball stylus'});
  });

  test('mixing: a near black from Burnt Umber + Ultramarine', () {
    final d = _data();
    final m = suggestMix(d, 0xFF1B1B1B, except: _black)!;
    expect(m.parts.map((x) => x.$1).toSet(), {_umber, _ultra});
    expect(m.match, greaterThanOrEqualTo(55));
    expect(m.describe(d), contains('Burnt Umber'));
    expect(partsToMix(d, d.pieces.single).single.name, 'Pupils');
    expect(missingTools(d, d.pieces.single).single.name, 'Needle tool');
    expect(storeName(clayColor(d, _black)!), 'Sculpey Premo · Black');
    // Nothing owned: no mix.
    expect(suggestMix(const ClayData(), 0xFF1B1B1B), isNull);
  });

  testWidgets('parts: exact shade, mix it, buy it; tools to Shopping', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      _app(store, ClayPiecePage(listId: id, pieceId: 'bob', tab: 2)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Sculpey Premo · Black'), findsOneWidget);
    expect(find.text('mix or buy'), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-mix-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-mix-use-1')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    var bob = clayOf(store, id).pieces.single;
    expect(bob.parts[1].mix, contains('Burnt Umber'));
    expect(bob.log.last.text, startsWith('Mix for Pupils'));
    expect(find.text('mixing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-mix-buy-1')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(
      ShoppingList.of(store).items.map((i) => i.name).join(' '),
      contains('Black'),
    );
    // Tools: tap one you have now; the rest go to Shopping.
    expect(find.text('needed'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-tools-shop')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(
      ShoppingList.of(store).items.map((i) => i.name),
      contains('Needle tool'),
    );
    await tester.tap(find.byKey(const ValueKey('clay-tool-1')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(clayOf(store, id).tools, contains('Needle tool'));
    expect(find.byKey(const ValueKey('clay-tools-shop')), findsNothing);
    bob = clayOf(store, id).pieces.single;
    expect(missingTools(clayOf(store, id), bob), isEmpty);
  });

  testWidgets('steps: Photo + next; inspo slots; kind on a new piece', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final old = ClayPhotos.pick;
    addTearDown(() => ClayPhotos.pick = old);
    var n = 0;
    ClayPhotos.pick = (_, {paste = false}) async => '/nope/${++n}.jpg';
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      _app(store, ClayPiecePage(listId: id, pieceId: 'bob')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('STEP 1 OF 2'), findsOneWidget);
    expect(find.text('// head piece · day 1'), findsNothing);
    expect(find.text('// based on Bob the tomato'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-photo-next')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 700));
    var bob = clayOf(store, id).pieces.single;
    expect(bob.steps.first.done, isTrue);
    expect(bob.picture, '/nope/1.jpg');
    expect(find.text('STEP 2 OF 2'), findsOneWidget);
    // A missing photo file shows the emoji instead.
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('clay-tab-inspo')));
    await tester.pump();
    expect(find.byKey(const ValueKey('clay-inspo-¾ view')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-inspo-front')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    bob = clayOf(store, id).pieces.single;
    expect(bob.inspo['front'], '/nope/2.jpg');
    // Still the step photo: it's newer work than the inspo picture.
    expect(bob.picture, '/nope/1.jpg');

    // A new piece asks what kind it is and fills in its starters.
    await tester.pumpWidget(
      _app(
        store,
        Scaffold(
          body: SingleChildScrollView(child: ClayPanel(listId: id)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('clay-needs-mix-bob')), findsOneWidget);
    expect(find.byKey(const ValueKey('clay-needs-tool-bob')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-add-piece')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('clay-ask')), 'Frog');
    await tester.tap(find.byKey(const ValueKey('clay-ask-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('clay-kind-worryStone')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    final frog = clayOf(store, id).pieces.last;
    expect(frog.name, 'Frog');
    expect(frog.kind, PieceKind.worryStone);
    expect(frog.steps.map((s) => s.text), contains('Press the thumb dip'));
  });

  testWidgets('Clay Stash card: brand tabs show one brand', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    await tester.pumpWidget(
      _app(
        store,
        Scaffold(
          body: SingleChildScrollView(child: ClayPanel(listId: id)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final card = find.byKey(const ValueKey('clay-library-card'));
    expect(
      find.descendant(of: card, matching: find.text('Sunflower')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('clay-stash-brand-all')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clay-stash-brand-Fimo')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.text('Burnt Umber')),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('Sunflower')),
      findsOneWidget,
    );
  });

  testWidgets('Today: projects scroll sideways; Arrange orders them', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    late TaskList hobby, a, b;
    await tester.runAsync(() async {
      await store.load(seed: false);
      hobby = await store.addList('Home', kind: ListKind.folder);
      a = await store.addList(
        'Kitchen',
        kind: ListKind.project,
        parentId: hobby.id,
      );
      b = await store.addList(
        'Garden',
        kind: ListKind.project,
        parentId: hobby.id,
      );
      await store.setPref('today_mode', 'projects');
    });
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
    final main = find
        .descendant(
          of: find.byType(CustomScrollView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    final row = find.byKey(ValueKey('projects-scroll-${hobby.id}'));
    await tester.scrollUntilVisible(row, 200, scrollable: main);
    expect(row, findsOneWidget);
    // Both cards sit side by side in one row.
    final ya = tester.getTopLeft(find.byKey(ValueKey('project-row-${a.id}')));
    final yb = tester.getTopLeft(find.byKey(ValueKey('project-row-${b.id}')));
    expect(ya.dy, yb.dy);
    expect(ya.dx == yb.dx, isFalse);
    await tester.drag(row, const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('projects-arrange-${hobby.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('projects-arrange-list')), findsOneWidget);
  });

  testWidgets('speed: a piece page with 40 steps and parts builds fast', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final (store, id) = await _setup(tester);
    final d = clayOf(store, id);
    await tester.runAsync(
      () => saveClay(
        store,
        id,
        updatePiece(
          d,
          'bob',
          (p) => p.copyWith(
            steps: [for (var i = 0; i < 40; i++) ClayStep('Step $i')],
            parts: [
              for (var i = 0; i < 40; i++) ClayPart('Part $i', color: _black),
            ],
          ),
        ),
      ),
    );
    final sw = Stopwatch()..start();
    for (var i = 0; i < 3; i++) {
      await tester.pumpWidget(
        _app(store, ClayPiecePage(listId: id, pieceId: 'bob', tab: i * 2)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    sw.stop();
    // ignore: avoid_print
    print('piece page x3 (40 steps / 40 parts): ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(5000));
  });
}
