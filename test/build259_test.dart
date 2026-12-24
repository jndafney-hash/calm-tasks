import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_ui.dart';
import 'package:calm_tasks/ui/projects/gaming_today.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('device catalog lookup, tiers and settings', () {
    expect(lookupDevice('rp5')!.name, 'Retroid Pocket 5');
    expect(lookupDevice('My Legion Go 2')!.name, 'Lenovo Legion Go 2');
    expect(lookupDevice('Trimui Brick')!.power, 8);
    expect(lookupDevice('toaster'), isNull);
    final brick = lookupDevice('brick')!.toDevice('b');
    final go = lookupDevice('legion go 2')!.toDevice('g');
    expect(brick.uses, {useEmulation});
    expect(go.modern, isTrue);
    const snes = Game(
      id: '1',
      title: 'Chrono Trigger',
      emulated: true,
      system: 'SNES',
    );
    const ps2 = Game(id: '2', title: 'Okami', emulated: true, system: 'PS2');
    expect(tierFor(snes, brick), Tier.s);
    expect(tierFor(ps2, brick), Tier.x);
    expect(tierFor(ps2, go), Tier.s);
    expect(suggestedSettings(ps2, brick, Tier.x), contains('sweet spot'));
    // Your own grade wins.
    expect(tierFor(ps2.copyWith(tiers: {'b': 'b'}), brick), Tier.b);
    const heavy = Game(id: '3', title: 'Elden Ring', demand: 2);
    expect(tierFor(heavy, go), Tier.a);
    expect(tierFor(heavy, brick), Tier.x);
  });

  test('gaming data round-trips; companion pairing and report', () {
    final d = GamingData(
      devices: [
        lookupDevice('deck')!
            .toDevice('d')
            .copyWith(
              vibe: 'Couch comfy',
              vibeEmoji: '🛋️',
              software: const [SoftwareItem('RetroArch', update: true)],
            ),
      ],
      games: const [
        Game(
          id: 'g',
          title: 'Hades II',
          status: GameStatus.playing,
          installedOn: {'d'},
          tips: ['Dash a lot'],
          buttons: {'d': 'L4 = cast'},
        ),
      ],
      transfers: const [Transfer('t', 'PS2 set', 'Steam Deck')],
    );
    final back = GamingData.fromJson(d.toJson());
    expect(back.devices.single.vibeLabel, '🛋️ Couch comfy');
    expect(back.devices.single.software.single.update, isTrue);
    expect(back.allPlaying.single.title, 'Hades II');
    expect(back.games.single.buttons['d'], 'L4 = cast');
    expect(back.withoutDevice('d').games.single.installedOn, isEmpty);

    final p = CompanionLink.parse(
      'calmcompanion://pair?v=1&h=192.168.1.20&p=47823&t=abc&n=Deck',
    )!;
    expect(p.$1.host, '192.168.1.20');
    expect(p.$2, 'Deck');
    expect(CompanionLink.parse('https://example.com'), isNull);
    final dev = back.devices.single.copyWith(companion: p.$1);
    final r = applyCompanionReport(dev, {
      'os': 'SteamOS',
      'osVersion': '3.7',
      'cpu': 'AMD Custom APU 0405',
      'ramMb': 15872,
      'storage': [
        {'totalMb': 512000, 'freeMb': 102400},
      ],
      'battery': {'healthPercent': 91},
      'apps': [
        {'name': 'RetroArch', 'version': '1.20'},
        {'name': 'Firefox'},
      ],
      'games': [
        {'title': 'Hades II', 'installed': true},
      ],
      'roms': [
        {'system': 'snes', 'count': 40},
      ],
    }, DateTime(2026, 12, 24));
    expect(r.os, 'SteamOS · 3.7');
    expect(r.ramGb, 16);
    expect(r.freeGb, 100);
    expect(r.batteryHealth, 91);
    expect(r.software.map((s) => s.name), ['RetroArch']);
    expect(r.software.single.update, isTrue);
    expect(r.reportedGames, ['Hades II']);
    expect(r.romCount, 40);
    expect(r.companion!.lastSeen, DateTime(2026, 12, 24));
  });

  testWidgets('Gaming panel: add a device, a game, play it, Today strip', (
    tester,
  ) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load();
    final l = await store.addList('Gaming', kind: ListKind.project);
    expect(showsGaming(store, l.id), isTrue);
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: GamingPanel(listId: l.id)),
          ),
        ),
      ),
    );
    // Add a device: specs come from the catalog.
    await tester.tap(find.byKey(const ValueKey('gaming-add-device')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('gaming-ask')),
      'Trimui Brick',
    );
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gaming-choice-1')));
    await tester.pumpAndSettle();
    final dev = gamingOf(store, l.id).devices.single;
    expect(dev.chip, 'Allwinner A133P');
    expect(dev.uses, {useEmulation});
    // Want to emulate: a game, moved a stage on.
    await tester.tap(find.byKey(const ValueKey('gaming-add-want')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('gaming-ask')),
      'Chrono Trigger',
    );
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('gaming-ask')), 'SNES');
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    final g = gamingOf(store, l.id).games.single;
    await tester.tap(find.byKey(ValueKey('stages-${g.id}')));
    await tester.pumpAndSettle();
    expect(gamingOf(store, l.id).games.single.emuStage, 1);
    // Open the game page: Best way to play grades the Brick.
    await tester.tap(find.byKey(ValueKey('want-${g.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('game-page-${g.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('best-${dev.id}')), findsOneWidget);
    expect(find.text('S'), findsWidgets);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('game-play')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const ValueKey('game-play')));
    await tester.pumpAndSettle();
    expect(gamingOf(store, l.id).allPlaying.single.title, 'Chrono Trigger');
    expect(showsGamingToday(store, l.id), isTrue);
    // Modern mode keeps the same devices strip.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('playing-${g.id}')), findsOneWidget);
    await tester.tap(find.text('🎮 Modern'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gaming-card-backlog')), findsOneWidget);
    expect(find.byKey(ValueKey('device-${dev.id}')), findsOneWidget);
    // Today strip.
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(body: GamingTodayStrip(listId: l.id)),
        ),
      ),
    );
    expect(find.byKey(ValueKey('today-game-${g.id}')), findsOneWidget);
    expect(find.byType(GameArt), findsOneWidget);
  });

  testWidgets('Today: a hobby folds to a row of project icons', (tester) async {
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await store.load(seed: false);
    final hobby = await store.addList('Home', kind: ListKind.folder);
    final p = await store.addList(
      'Kitchen',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    await store.setPref('today_mode', 'projects');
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
    final fold = find.byKey(ValueKey('hobby-fold-${hobby.id}'));
    await tester.scrollUntilVisible(fold, 200, scrollable: main);
    expect(find.byKey(ValueKey('project-open-${p.id}')), findsOneWidget);
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(store.pref('home.fold.${hobby.id}'), '1');
    expect(find.byKey(ValueKey('project-open-${p.id}')), findsNothing);
    expect(find.byKey(ValueKey('folded-project-${p.id}')), findsOneWidget);
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('project-open-${p.id}')), findsOneWidget);
  });
}
