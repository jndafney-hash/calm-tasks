import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/clay.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/renders.dart';
import 'package:calm_tasks/core/wishlist.dart';
import 'package:calm_tasks/data/wishlist_store.dart';
import 'package:calm_tasks/ui/projects/wishlist_page.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/home/clay_today.dart';
import 'package:calm_tasks/ui/projects/clay_buddy.dart';
import 'package:calm_tasks/ui/projects/clay_library.dart';
import 'package:calm_tasks/ui/projects/clay_ui.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Clay Craft mat card: buddy, stash balls, one card for both', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 25, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = (await tester.runAsync(
      () => store.addList('Clay', kind: ListKind.project),
    ))!;
    var d = const ClayData(
      pieces: [
        ClayPiece(id: 'p1', name: 'Frog'),
        ClayPiece(id: 'p2', name: 'Mug', pottery: true),
      ],
    );
    d = putStock(
      d,
      clayColor(d, clayKey('Sculpey', 'Premo', 'White'))!.copyWith(count: 3),
    );
    d = putStock(
      d,
      clayColor(
        d,
        clayKey('Sculpey', 'Premo', 'Turquoise'),
      )!.copyWith(count: 1, low: true),
    );
    await tester.runAsync(() => saveClay(store, l.id, d));
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: RepaintBoundary(
                key: const ValueKey('shot'),
                child: ClayTodayCard(area: store.index.list(l.id)!),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ClayBuddyStage), findsOneWidget);
    expect(find.byType(ClayBall), findsNWidgets(2));
    expect(find.byKey(const ValueKey('hobby-piece-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('hobby-piece-p2')), findsNothing);
    expect(find.text('4 blocks · 1 low'), findsOneWidget);
    final out = Platform.environment['SHOT'];
    if (out != null) {
      await tester.runAsync(() async {
        final b = tester.renderObject(
          find.byKey(const ValueKey('shot')),
        ) as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    // The other mode is one tap away on the same card.
    await tester.tap(find.byKey(const ValueKey('clay-today-mode-pottery')));
    await tester.pump(const Duration(seconds: 1));
    expect(potteryMode(store, l.id), isTrue);
    expect(find.byKey(const ValueKey('hobby-piece-p2')), findsOneWidget);
    expect(find.byKey(const ValueKey('hobby-piece-p1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('clay-today-mode-molding')));
    await tester.pump(const Duration(seconds: 1));
    // The stash row opens the Clay Stash.
    await tester.tap(find.byKey(const ValueKey('clay-today-stash')));
    await tester.pumpAndSettle();
    expect(find.text('Clay Stash'), findsOneWidget);
  });

  testWidgets('Release calendar: week rows and ＋ to my calendar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 1, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = (await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    ))!;
    await tester.runAsync(
      () => WishlistStore.save(store, l.id, [
        WishItem(
          id: 'a',
          title: 'Ember Knights 2',
          releaseDay: DateTime(2026, 12, 3),
        ),
        WishItem(
          id: 'b',
          title: 'Moss Harbor',
          releaseDay: DateTime(2026, 12, 3),
        ),
        WishItem(
          id: 'c',
          title: 'Pocket Kart',
          releaseDay: DateTime(2026, 12, 17),
        ),
      ]),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(home: ReleaseCalendarPage(listId: l.id)),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('release-day-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('release-day-17')), findsOneWidget);
    expect(find.text('2 games'), findsOneWidget);
    expect(find.text('No releases'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('release-week-cal-c')));
    await tester.pump(const Duration(seconds: 1));
    final c = WishlistStore.items(store, l.id).firstWhere((x) => x.id == 'c');
    expect(c.calendarTask, isNotNull);
    expect(store.index.task(c.calendarTask!), isNotNull);
  });

  test('Republish: an answered render goes back under Waiting and stays', () {
    final answered = VibeRender(
      id: 'r1',
      title: 'Bug batches',
      image: '.calm/renders/r1.webp',
      options: const ['A', 'B'],
      pick: 0,
      notes: 'nice',
      answered: DateTime(2026, 12, 25),
    );
    expect(answered.waiting, isFalse);
    final back = answered.reopen();
    expect(back.waiting, isTrue);
    expect(back.pick, 0);
    expect(back.notes, 'nice');
    final again = VibeRender.parse(back.toJson())!;
    expect(again.reopened, isTrue);
    expect(again.waiting, isTrue);
    // Claude took it off the status note: still waiting.
    final (all, _) = mergeRenders([again], const []);
    expect(all.single.waiting, isTrue);
    // Without Republish it would close.
    final (closed, _) = mergeRenders([
      answered.copyWith(answered: null),
    ], const []);
    expect(closed.single.closed, isTrue);
  });
}
