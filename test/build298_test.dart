import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/shelf_page.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Strip opens the whole Game shelf; Now Playing and back', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        const GamingData(
          devices: [
            Device(id: 'go', name: 'Legion Go', reportedGames: ['Hades']),
            Device(id: 'pc', name: 'PC', reportedGames: ['Celeste']),
          ],
          games: [
            Game(
              id: 'c',
              title: 'Chrono Trigger',
              emulated: true,
              system: 'SNES',
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: ShelfStrip(listId: l!.id)),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('3 games ›  '), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shelf-strip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('shelf-page')), findsOneWidget);
    // Both devices' games and the ROM are all on it.
    for (final t in ['Hades', 'Celeste']) {
      expect(find.byKey(ValueKey('library-card-$t')), findsOneWidget);
    }
    // Build 302: ROMs are behind the side switch.
    await tester.tap(find.byKey(const ValueKey('shelf-kind-roms')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('library-card-Chrono Trigger')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('shelf-kind-games')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('library-card-Hades')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final play = find.byKey(const ValueKey('game-play'));
    await tester.scrollUntilVisible(
      play,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(play);
    await tester.pump(const Duration(milliseconds: 300));
    final hades = gamingOf(
      store,
      l.id,
    ).games.firstWhere((g) => g.title == 'Hades');
    expect(hades.status, GameStatus.playing);
    expect(find.text('Back on shelf'), findsOneWidget);
    await tester.tap(play);
    await tester.pump(const Duration(milliseconds: 300));
    expect(gamingOf(store, l.id).game(hades.id)!.status, GameStatus.backlog);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
