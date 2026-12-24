import 'package:calm_tasks/app.dart';
import 'package:calm_tasks/core/hobby_kit.dart';
import 'package:calm_tasks/platform/app_updater.dart';
import 'package:calm_tasks/platform/home_widget_bridge.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/projects/panel_home.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/core/page_theme.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/hobby_kit_ui.dart';
import 'package:calm_tasks/ui/projects/page_theme_ui.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:calm_tasks/ui/widgets/shortcut_dock.dart';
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

void main() {
  test('themes by name, kit data, reminders due', () {
    expect(themeForName('3D printing')!.motif, PageMotif.printer);
    expect(themeForName('Bambu A1')!.motif, PageMotif.printer);
    expect(themeForName('Plants')!.motif, PageMotif.terrarium);
    expect(themeForName('Moss jar')!.motif, PageMotif.terrarium);
    expect(themeForName('Vegetable garden')!.motif, PageMotif.leaves);
    final now = DateTime(2026, 12, 24, 9);
    final mist = KitItem(
      id: 'm',
      name: 'Mist',
      every: 3,
      lastDone: DateTime(2026, 12, 22, 20),
    );
    expect(mist.dueIn(now), 1);
    expect(const KitItem(id: 'x', name: 'New', every: 5).dueIn(now), 0);
    final d = const KitData()
        .upsert('care', mist)
        .upsert('care', const KitItem(id: 'a', name: 'Air out', every: 5));
    final back = KitData.fromJson(d.toJson());
    expect(back.of('care').length, 2);
    expect(back.dueNow(plantsKit, now).single.name, 'Air out');
    expect(back.remove('care', 'a').of('care').single.name, 'Mist');
  });

  test('dock: sites, names, old app shortcuts carry over', () async {
    expect(
      siteUri('reddit.com/r/espresso').toString(),
      'https://reddit.com/r/espresso',
    );
    expect(siteUri('not a site'), isNull);
    expect(siteName(siteUri('www.reddit.com/r/espresso')!), 'r/espresso');
    expect(siteName(siteUri('home-barista.com')!), 'home-barista');
    final store = await _store();
    await store.setPref(
      'proj.apps.5',
      '[{"pkg":"com.procreate","label":"Procreate"}]',
    );
    expect(dockOf(store, 5).single.label, 'Procreate');
    await saveDock(store, 5, [
      ...dockOf(store, 5),
      const DockItem.web('https://printables.com', 'printables'),
    ]);
    expect(dockOf(store, 5).map((i) => i.web), [false, true]);
  });

  testWidgets('3D printing: queue, filament, printer mode', (tester) async {
    final store = await _store();
    final l = await store.addList('3D printing', kind: ListKind.project);
    final kit = kitFor(store, l.id)!;
    expect(kit.id, 'printer');
    expect(pageThemeOf(store, l.id)!.id, 'printer');
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HobbyKitPanel(listId: l.id, kit: kit),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('gaming-add-kit-queue')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('gaming-ask')), 'Dragon');
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    final id = kitDataOf(store, l.id).of('queue').single.id;
    await tester.tap(find.byKey(ValueKey('kit-item-$id')));
    await tester.pumpAndSettle();
    expect(kitDataOf(store, l.id).of('queue').single.stage, 1);
    expect(find.text('Sliced'), findsWidgets);
    // A spool: name, color, grams; low at 150 g.
    await tester.tap(find.byKey(const ValueKey('gaming-add-kit-filament')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('gaming-ask')), 'Orange');
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gaming-choice-4')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('gaming-ask')), '90');
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    expect(kitDataOf(store, l.id).of('filament').single.amount, 90);
    expect(find.text('90 g'), findsOneWidget);
    // Printer mode: maintenance every 14 days; tap = done today.
    await tester.tap(find.text('🛠️ Printer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gaming-add-kit-maintenance')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('gaming-ask')),
      'Clean bed',
    );
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gaming-ask-ok')));
    await tester.pumpAndSettle();
    final m = kitDataOf(store, l.id).of('maintenance').single;
    expect(m.every, 14);
    expect(find.text('every 14 d · today'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('kit-item-${m.id}')));
    await tester.pumpAndSettle();
    expect(find.text('every 14 d · in 14 d'), findsOneWidget);
  });

  testWidgets('Plants: terrarium layers, houseplants mode', (tester) async {
    final store = await _store();
    final l = await store.addList('Plants', kind: ListKind.project);
    final kit = kitFor(store, l.id)!;
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: HobbyKitPanel(listId: l.id, kit: kit),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('gaming-add-kit-layers')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gaming-choice-0')));
    await tester.pumpAndSettle();
    expect(kitDataOf(store, l.id).of('layers').single.name, 'Moss');
    await tester.tap(find.text('🪴 Houseplants'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('gaming-card-kit-watering')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('gaming-card-kit-layers')), findsNothing);
  });

  testWidgets('dock: add a website, rename it', (tester) async {
    final store = await _store();
    final l = await store.addList('Coffee', kind: ListKind.project);
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Scaffold(
            body: ShortcutDock(store: store, listId: l.id),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(ValueKey('dock-add-${l.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dock-add-web')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('dock-url')),
      'reddit.com/r/espresso',
    );
    await tester.tap(find.byKey(const ValueKey('dock-save')));
    await tester.pumpAndSettle();
    final it = dockOf(store, l.id).single;
    expect(
      (it.web, it.label, it.target),
      (true, 'r/espresso', 'https://reddit.com/r/espresso'),
    );
    expect(find.text('r/'), findsOneWidget);
    await tester.longPress(find.byKey(const ValueKey('dock-item-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('dock-rename')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('dock-rename-field')),
      'Espresso',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(dockOf(store, l.id).single.label, 'Espresso');
  });

  testWidgets('Gaming hobby: one Today card, panel on the hobby page', (
    tester,
  ) async {
    final store = await _store();
    final hobby = await store.addList('Gaming', kind: ListKind.folder);
    final emu = await store.addList(
      'Emulation',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    await store.addList(
      'Coming soon',
      kind: ListKind.project,
      parentId: hobby.id,
    );
    expect(panelHome(store, emu.id), hobby.id);
    expect(panelHome(store, hobby.id), hobby.id);
    // Set up on the Emulation project before 261: the hobby uses it.
    await store.setPref(
      'gaming.${emu.id}',
      '{"d":[{"id":"x","n":"Trimui Brick"}],"g":[{"id":"g","t":"Okami",'
          '"st":"playing","em":true,"sy":"PS2"}]}',
    );
    expect(gamingOf(store, hobby.id).devices.single.name, 'Trimui Brick');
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
    final card = find.byKey(ValueKey('hobby-today-${hobby.id}'));
    await tester.scrollUntilVisible(card, 200, scrollable: main);
    expect(find.byKey(ValueKey('project-open-${emu.id}')), findsNothing);
    expect(find.byKey(ValueKey('folded-project-${emu.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('gaming-today-game-g')), findsOneWidget);
    // Tapping the hobby's name opens its page: devices and the modes.
    await tester.tap(find.byKey(ValueKey('hobby-open-${hobby.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('gaming-${hobby.id}')), findsOneWidget);
    expect(find.byKey(const ValueKey('device-x')), findsOneWidget);
  });
}
