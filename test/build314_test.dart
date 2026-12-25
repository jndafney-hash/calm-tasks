import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/wishlist.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_game_page.dart';
import 'package:calm_tasks/ui/projects/gaming_look.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/wishlist_page.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a game\'s Retro | Modern switch turns its whole page', (
    t,
  ) async {
    final store = TaskStore(MemoryTaskRepository());
    await t.runAsync(() => store.load(seed: false));
    final l = await t.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await t.runAsync(
      () => saveGaming(
        store,
        l!.id,
        GamingData(
          games: [Game(id: 'h', title: 'Hades', addedAt: DateTime(2026))],
        ),
      ),
    );
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: GamePage(listId: l!.id, gameId: 'h'),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    bool retro() => t.widget<GamingLook>(find.byType(GamingLook).first).retro;
    expect(find.byKey(const ValueKey('game-era')), findsOneWidget);
    expect(retro(), isFalse);
    await t.tap(find.byKey(const ValueKey('game-era-retro')));
    await t.pump(const Duration(milliseconds: 400));
    expect(gamingOf(store, l.id).game('h')!.emulated, isTrue);
    expect(retro(), isTrue);
    await t.tap(find.byKey(const ValueKey('game-era-modern')));
    await t.pump(const Duration(milliseconds: 400));
    expect(gamingOf(store, l.id).game('h')!.emulated, isFalse);
    expect(retro(), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  test('Gaming sheets and dialogs are dark, with light words', () {
    final look = GamingLook(
      retro: false,
      hud: hudPalettes.first,
      child: const SizedBox(),
    );
    final base = ThemeData(
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFFEEF3F7),
      ),
    );
    final th = look.theme(base);
    final bg = th.bottomSheetTheme.backgroundColor!;
    expect(bg.computeLuminance(), lessThan(0.15));
    expect(th.listTileTheme.textColor, Colors.white);
    expect(th.dialogTheme.backgroundColor!.computeLuminance(), lessThan(0.15));
    final retro = GamingLook(
      retro: true,
      hud: retroPalettes.first,
      child: const SizedBox(),
    ).theme(base);
    expect(
      retro.bottomSheetTheme.backgroundColor!.computeLuminance(),
      lessThan(0.15),
    );
  });

  test('Wishlist keeps Steam\'s own picture address (DLC art)', () {
    final j = {
      '5481700': {
        'success': true,
        'data': {
          'name': 'Hello Kitty Island Adventure - Crystal Court',
          'header_image': 'https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/5481700/abc/header.jpg?t=1',
          'release_date': {'coming_soon': false, 'date': 'Dec 3, 2026'},
        },
      },
    };
    final d = parseSteamDetails(j, '5481700');
    expect(d.art, contains('/5481700/abc/header.jpg'));
    expect(steamPicture('https://evil.example.com/x.jpg'), '');
    expect(steamPicture('http://cdn.steamstatic.com/x.jpg'), '');
    final w = WishItem(id: 'w', title: 'x', steamAppId: '5481700', art: d.art);
    final back = WishItem.fromJson(w.toJson())!;
    expect(back.art, d.art);
    expect(wishArt(WishItem(id: 'n', title: 'y', art: d.art)), d.art);
  });
}
